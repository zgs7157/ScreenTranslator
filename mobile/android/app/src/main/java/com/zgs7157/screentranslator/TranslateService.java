package com.zgs7157.screentranslator;

import android.app.Activity;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.graphics.Bitmap;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.hardware.display.DisplayManager;
import android.hardware.display.VirtualDisplay;
import android.media.Image;
import android.media.ImageReader;
import android.media.projection.MediaProjection;
import android.media.projection.MediaProjectionManager;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.IBinder;
import android.os.Looper;
import android.os.SystemClock;
import android.util.DisplayMetrics;

import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.Text;
import com.google.mlkit.vision.text.TextRecognition;
import com.google.mlkit.vision.text.TextRecognizer;
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions;

import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * 前台服务：MediaProjection 抓屏 → ML Kit 离线中文/拉丁 OCR → 在线翻译 → 浮层显示。
 * 与桌面版同一思路：画面不变就不重复翻译，只翻译新增/变化行。
 */
public class TranslateService extends Service {
    public static final String ACTION_START = "com.zgs7157.screentranslator.action.START";
    public static final String ACTION_STOP = "com.zgs7157.screentranslator.action.STOP";
    public static final String ACTION_RELOAD = "com.zgs7157.screentranslator.action.RELOAD";
    public static final String EXTRA_RESULT_CODE = "result_code";
    public static final String EXTRA_DATA = "result_data";

    private static final String CHANNEL = "st_running";
    private static final int NOTIF_ID = 1001;
    private static final int MAX_LINES = 48;
    private static final int MAX_READER_SIDE = 1280;

    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private HandlerThread captureThread;
    private Handler captureHandler;
    private ExecutorService transPool;

    private MediaProjection projection;
    private VirtualDisplay virtualDisplay;
    private ImageReader imageReader;
    private int readerW = 2, readerH = 2;
    private int screenW = 1080, screenH = 1920;

    private TextRecognizer recognizer;
    private OverlayController overlay;
    private Translator.Engine translator;
    private String engineSig = "";
    private String configError = "";

    private volatile boolean running = false;
    private boolean shuttingDown = false;
    private final AtomicBoolean busy = new AtomicBoolean(false);

    private volatile String dstCode = "zh-Hans";
    private volatile String engineCode = "bing";
    private volatile String mode = "subtitle";
    private volatile int interval = 700;
    private volatile float fontScale = 1f;
    private volatile float opacity = 0.88f;
    private volatile String stateRunning = "运行中";

    private String lastKey = "";
    private List<OverlayController.Line> lastLines = new ArrayList<>();
    private int lastTranslated = 0;
    private final Map<String, String> memo = new LinkedHashMap<String, String>(64, 0.75f, true) {
        @Override
        protected boolean removeEldestEntry(Map.Entry<String, String> eldest) {
            return size() > 600;
        }
    };

    private final Runnable loop = new Runnable() {
        @Override
        public void run() {
            if (!running) return;
            try {
                grabOnce();
            } catch (Throwable t) {
                StatusBus.post(true, stateRunning, "", "抓帧异常: " + t.getMessage());
            }
            if (running) captureHandler.postDelayed(this, Math.max(300, interval));
        }
    };

    @Override
    public void onCreate() {
        super.onCreate();
        overlay = new OverlayController(this);
        recognizer = TextRecognition.getClient(new ChineseTextRecognizerOptions.Builder().build());
        transPool = Executors.newSingleThreadExecutor();
        captureThread = new HandlerThread("st-capture");
        captureThread.start();
        captureHandler = new Handler(captureThread.getLooper());

        DisplayMetrics dm = getResources().getDisplayMetrics();
        screenW = dm.widthPixels;
        screenH = dm.heightPixels;

        NotificationManager nm = getSystemService(NotificationManager.class);
        NotificationChannel ch = new NotificationChannel(CHANNEL, "ScreenTranslator", NotificationManager.IMPORTANCE_LOW);
        ch.setDescription(getString(R.string.app_name));
        ch.setShowBadge(false);
        nm.createNotificationChannel(ch);

        loadSettings();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null) return START_NOT_STICKY;
        String action = intent.getAction();
        if (ACTION_STOP.equals(action)) {
            shutdown();
            return START_NOT_STICKY;
        }
        if (ACTION_RELOAD.equals(action)) {
            reloadConfig();
            return START_NOT_STICKY;
        }
        if (ACTION_START.equals(action)) {
            if (running) {
                reloadConfig();
                return START_NOT_STICKY;
            }
            int resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, Activity.RESULT_CANCELED);
            Intent data = getParcelableExtraCompat(intent);
            if (resultCode != Activity.RESULT_OK || data == null) {
                stopSelf();
                return START_NOT_STICKY;
            }
            shuttingDown = false;
            try {
                // Android 14+ 要求：先以 mediaProjection 类型进入前台，再取 MediaProjection
                startForegroundCompat();
                startCapture(resultCode, data);
            } catch (Throwable t) {
                StatusBus.post(false, Ui.t(this, "启动失败", "Start failed"), "", String.valueOf(t.getMessage()));
                shutdown();
            }
            return START_NOT_STICKY;
        }
        return START_NOT_STICKY;
    }

    @SuppressWarnings("deprecation")
    private Intent getParcelableExtraCompat(Intent intent) {
        try {
            return intent.getParcelableExtra(EXTRA_DATA);
        } catch (Throwable t) {
            return null;
        }
    }

    private void startForegroundCompat() {
        Notification n = buildNotification();
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION);
        } else {
            startForeground(NOTIF_ID, n);
        }
    }

    private Notification buildNotification() {
        Intent open = new Intent(this, MainActivity.class);
        open.setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        PendingIntent pi = PendingIntent.getActivity(this, 0, open,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Intent stop = new Intent(this, TranslateService.class).setAction(ACTION_STOP);
        PendingIntent spi = PendingIntent.getService(this, 1, stop,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Notification.Builder b = new Notification.Builder(this, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat)
                .setContentTitle("ScreenTranslator")
                .setContentText(Ui.t(this, "正在实时翻译屏幕，点按返回应用", "Translating your screen — tap to open app"))
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(pi);
        b.addAction(0, Ui.t(this, "停止翻译", "Stop"), spi);
        return b.build();
    }

    private void loadSettings() {
        dstCode = Settings.dstLang(this);
        engineCode = Settings.engine(this);
        mode = Settings.mode(this);
        interval = Settings.intervalMs(this);
        fontScale = Settings.fontScale(this);
        opacity = Settings.opacity(this);
        stateRunning = Ui.t(this, "运行中", "Running");

        String sig = engineCode + "|" + Settings.baiduAppId(this) + "|" + Settings.baiduKey(this) + "|"
                + Settings.llmUrl(this) + "|" + Settings.llmKey(this) + "|" + Settings.llmModel(this);
        if (!sig.equals(engineSig) || translator == null) {
            engineSig = sig;
            configError = "";
            try {
                translator = Translator.create(this);
            } catch (Throwable t) {
                translator = null;
                configError = t.getMessage();
            }
            synchronized (memo) {
                memo.clear();
            }
            lastKey = "";
        }
    }

    private void reloadConfig() {
        loadSettings();
        if (running) {
            overlay.configure(mode, fontScale, opacity, readerW, readerH);
            overlay.clear();
            lastKey = "";
            synchronized (memo) {
                memo.clear();
            }
            try {
                NotificationManager nm = getSystemService(NotificationManager.class);
                nm.notify(NOTIF_ID, buildNotification());
            } catch (Throwable ignored) {
            }
        }
    }

    private void startCapture(int resultCode, Intent data) {
        MediaProjectionManager mpm = (MediaProjectionManager) getSystemService(Context.MEDIA_PROJECTION_SERVICE);
        projection = mpm.getMediaProjection(resultCode, data);
        if (projection == null) throw new IllegalStateException("无法获取屏幕捕获会话");

        projection.registerCallback(new MediaProjection.Callback() {
            @Override
            public void onStop() {
                mainHandler.post(() -> {
                    if (running) shutdown();
                });
            }
        }, mainHandler);

        float sc = Math.min(1f, MAX_READER_SIDE / (float) Math.max(screenW, screenH));
        readerW = Math.max(2, Math.round(screenW * sc)) & ~1;
        readerH = Math.max(2, Math.round(screenH * sc)) & ~1;

        imageReader = ImageReader.newInstance(readerW, readerH, PixelFormat.RGBA_8888, 2);
        virtualDisplay = projection.createVirtualDisplay("ScreenTranslator", readerW, readerH,
                getResources().getDisplayMetrics().densityDpi,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
                imageReader.getSurface(), null, captureHandler);
        if (virtualDisplay == null) throw new IllegalStateException("无法创建虚拟屏幕");

        synchronized (memo) {
            memo.clear();
        }
        lastKey = "";
        lastLines = new ArrayList<>();
        running = true;
        busy.set(false);
        overlay.configure(mode, fontScale, opacity, readerW, readerH);
        StatusBus.post(true, stateRunning, Ui.t(this, "等待首帧…", "Waiting for first frame…"), "");
        captureHandler.post(loop);
    }

    private void grabOnce() {
        if (!running || busy.get() || imageReader == null) return;
        Image img;
        try {
            img = imageReader.acquireLatestImage();
        } catch (Throwable t) {
            return;
        }
        if (img == null) return;

        Bitmap bmp = null;
        try {
            bmp = imageToBitmap(img);
        } catch (Throwable t) {
            // 某些机型行对齐异常时跳过这一帧
        } finally {
            try {
                img.close();
            } catch (Throwable ignored) {
            }
        }
        if (bmp == null) return;

        busy.set(true);
        final Bitmap fb = bmp;
        final long t0 = SystemClock.elapsedRealtime();
        try {
            recognizer.process(InputImage.fromBitmap(fb, 0))
                    .addOnSuccessListener(transPool, text -> {
                        try {
                            handleOcr(text, fb.getWidth(), fb.getHeight(), t0);
                        } catch (Throwable t) {
                            StatusBus.post(true, stateRunning, "", "处理异常: " + t.getMessage());
                        } finally {
                            fb.recycle();
                            busy.set(false);
                        }
                    })
                    .addOnFailureListener(transPool, e -> {
                        fb.recycle();
                        busy.set(false);
                        StatusBus.post(true, stateRunning, "", Ui.t(this, "OCR 失败: ", "OCR failed: ") + e.getMessage());
                    });
        } catch (Throwable t) {
            fb.recycle();
            busy.set(false);
        }
    }

    private static Bitmap imageToBitmap(Image image) {
        Image.Plane plane = image.getPlanes()[0];
        ByteBuffer buffer = plane.getBuffer();
        int pixelStride = plane.getPixelStride();
        int rowStride = plane.getRowStride();
        int w = image.getWidth(), h = image.getHeight();
        int rowPadding = rowStride - pixelStride * w;
        if (rowPadding <= 0 || pixelStride <= 0) {
            Bitmap bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
            bmp.copyPixelsFromBuffer(buffer);
            return bmp;
        }
        int paddedWidth = w + rowPadding / pixelStride;
        Bitmap padded = Bitmap.createBitmap(paddedWidth, h, Bitmap.Config.ARGB_8888);
        padded.copyPixelsFromBuffer(buffer);
        Bitmap bmp = Bitmap.createBitmap(padded, 0, 0, w, h);
        if (bmp != padded) padded.recycle();
        return bmp;
    }

    private void handleOcr(Text text, int bw, int bh, long t0) {
        if (!running) return;
        final String dst = dstCode;

        if (translator == null) {
            mainHandler.post(() -> overlay.clear());
            StatusBus.post(true, stateRunning, Ui.t(this, "识别 0 行 · 翻译 0 行", "0 lines · 0 translated"), configError);
            return;
        }

        List<OverlayController.Line> lines = new ArrayList<>();
        for (Text.TextBlock block : text.getTextBlocks()) {
            for (Text.Line ln : block.getLines()) {
                String s = ln.getText() == null ? "" : ln.getText().trim();
                if (s.isEmpty() || !Translator.Lang.hasContent(s)) continue;
                if (Translator.Lang.looksLikeTarget(s, dst)) continue;
                Rect r = ln.getBoundingBox();
                if (r == null || r.width() < 8 || r.height() < 6) continue;
                boolean dup = false;
                for (OverlayController.Line e : lines) {
                    if (e.src.equals(s)) {
                        dup = true;
                        break;
                    }
                }
                if (dup) continue;
                lines.add(new OverlayController.Line(s, new Rect(r)));
                if (lines.size() >= MAX_LINES) break;
            }
            if (lines.size() >= MAX_LINES) break;
        }

        if (lines.isEmpty()) {
            lastKey = "";
            lastLines = new ArrayList<>();
            mainHandler.post(() -> overlay.clear());
            StatusBus.post(true, stateRunning, Ui.t(this, "未检测到可翻译文字", "No translatable text detected"), "");
            return;
        }

        StringBuilder kb = new StringBuilder(dst).append('|').append(engineCode).append('|');
        for (OverlayController.Line l : lines) kb.append(l.src).append('\n');
        String key = kb.toString();

        // 画面文字没变：直接复用上一次译文，只更新位置
        if (key.equals(lastKey) && lastLines.size() == lines.size()) {
            List<OverlayController.Line> merged = new ArrayList<>();
            for (int i = 0; i < lines.size(); i++) {
                OverlayController.Line old = lastLines.get(i);
                OverlayController.Line n = new OverlayController.Line(lines.get(i).src, lines.get(i).box);
                n.dst = old.src.equals(lines.get(i).src) ? old.dst : null;
                merged.add(n);
            }
            lastLines = merged;
            final List<OverlayController.Line> snap = merged;
            mainHandler.post(() -> overlay.update(snap));
            long ms = SystemClock.elapsedRealtime() - t0;
            StatusBus.post(true, stateRunning,
                    String.format(Locale.ROOT, Ui.t(this, "识别 %d 行 · 相同画面 · %d ms", "%d lines · same view · %d ms"),
                            lines.size(), ms), "");
            return;
        }

        List<String> misses = new ArrayList<>();
        int i = 0;
        synchronized (memo) {
            for (OverlayController.Line l : lines) {
                String hit = memo.get(dst + "\u0001" + l.src);
                if (hit != null) {
                    l.dst = hit;
                } else {
                    misses.add(l.src);
                }
                i++;
            }
        }

        int translatedNow = 0;
        if (!misses.isEmpty()) {
            try {
                List<String> res = translator.translate(misses, dst);
                for (int j = 0; j < misses.size(); j++) {
                    String src = misses.get(j);
                    String out = j < res.size() ? res.get(j) : "";
                    if (out == null || out.trim().isEmpty()) continue;
                    String tr = out.trim();
                    synchronized (memo) {
                        memo.put(dst + "\u0001" + src, tr);
                    }
                    for (OverlayController.Line l : lines) {
                        if (l.src.equals(src) && l.dst == null) l.dst = tr;
                    }
                    translatedNow++;
                }
            } catch (Throwable t) {
                long ms = SystemClock.elapsedRealtime() - t0;
                StatusBus.post(true, stateRunning,
                        String.format(Locale.ROOT, Ui.t(this, "识别 %d 行 · 翻译失败 · %d ms", "%d lines · translate failed · %d ms"),
                                lines.size(), ms),
                        Ui.t(this, "翻译失败: ", "Translation failed: ") + t.getMessage());
            }
        }

        lastKey = key;
        lastLines = lines;
        lastTranslated = translatedNow;
        final List<OverlayController.Line> snap = new ArrayList<>(lines);
        mainHandler.post(() -> overlay.update(snap));
        long ms = SystemClock.elapsedRealtime() - t0;
        StatusBus.post(true, stateRunning,
                String.format(Locale.ROOT, Ui.t(this, "识别 %d 行 · 翻译 %d 行 · %d ms", "%d lines · %d translated · %d ms"),
                        lines.size(), translatedNow, ms), "");
    }

    private void releaseCapture() {
        if (virtualDisplay != null) {
            try {
                virtualDisplay.release();
            } catch (Throwable ignored) {
            }
            virtualDisplay = null;
        }
        if (imageReader != null) {
            try {
                imageReader.close();
            } catch (Throwable ignored) {
            }
            imageReader = null;
        }
        if (projection != null) {
            try {
                projection.stop();
            } catch (Throwable ignored) {
            }
            projection = null;
        }
    }

    private void shutdown() {
        if (shuttingDown) return;
        shuttingDown = true;
        running = false;
        if (captureHandler != null) captureHandler.removeCallbacksAndMessages(null);
        releaseCapture();
        if (overlay != null) overlay.removeAll();
        try {
            stopForeground(STOP_FOREGROUND_REMOVE);
        } catch (Throwable ignored) {
        }
        stopSelf();
    }

    @Override
    public void onDestroy() {
        running = false;
        shuttingDown = true;
        if (captureHandler != null) captureHandler.removeCallbacksAndMessages(null);
        releaseCapture();
        if (overlay != null) overlay.removeAll();
        try {
            if (recognizer != null) recognizer.close();
        } catch (Throwable ignored) {
        }
        if (transPool != null) transPool.shutdownNow();
        if (captureThread != null) captureThread.quitSafely();
        StatusBus.post(false, Ui.t(this, "未运行", "Idle"), "", "");
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}