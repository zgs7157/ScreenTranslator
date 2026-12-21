package com.zgs7157.screentranslator;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.media.projection.MediaProjectionManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.view.WindowManager;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.EditText;
import android.widget.SeekBar;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import java.util.Collections;
import java.util.List;

/** ScreenTranslator 手机版主界面（与桌面版一致的深色科技风 + 中英双语）。 */
public class MainActivity extends Activity {
    private static final int REQ_CAPTURE = 1001;
    private static final int REQ_NOTIF = 1002;

    private TextView subtitle, statusDot, statusText, statsText, errorText, tipText;
    private TextView labelTarget, labelMode, labelFont, intervalVal, fontVal, settingsTitle, labelBaidu, labelLlm, testTitle, testResult, footer;
    private Button langBtn, startBtn, saveBtn, testBtn;
    private Spinner engineSpinner, langSpinner, modeSpinner;
    private SeekBar intervalSeek, fontSeek;
    private EditText baiduAppid, baiduKey, llmUrl, llmKey, llmModel, testInput;

    private boolean pendingOverlay = false;
    private boolean lastRunning = false;
    private String lastState = "", lastStats = "", lastErr = "";

    private final StatusBus.Listener statusListener = (running, state, stats, err) -> {
        lastRunning = running;
        lastState = state;
        lastStats = stats;
        lastErr = err;
        if (!isFinishing() && !isDestroyed()) renderStatus();
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE);
        setContentView(R.layout.activity_main);
        applyEdgeInsets();
        bindViews();
        loadUiFromSettings();
        setupListeners();
        applyLang();

        statusListener.onStatus(StatusBus.isRunning(), lastState, lastStats, lastErr);
    }

    /** Android 15+ 强制全面屏（edge-to-edge）：给根布局补上状态栏/刘海/输入法 Insets，避免内容被遮挡。 */
    private void applyEdgeInsets() {
        final View root = findViewById(R.id.root_scroll);
        if (root == null) return;
        root.setOnApplyWindowInsetsListener((v, insets) -> {
            int l, t, r, b;
            if (Build.VERSION.SDK_INT >= 30) {
                android.graphics.Insets in = insets.getInsets(
                        android.view.WindowInsets.Type.systemBars()
                                | android.view.WindowInsets.Type.displayCutout()
                                | android.view.WindowInsets.Type.ime());
                l = in.left; t = in.top; r = in.right; b = in.bottom;
            } else {
                l = insets.getSystemWindowInsetLeft();
                t = insets.getSystemWindowInsetTop();
                r = insets.getSystemWindowInsetRight();
                b = insets.getSystemWindowInsetBottom();
            }
            v.setPadding(l, t, r, b);
            return insets;
        });
        root.requestApplyInsets();
    }
    private void bindViews() {
        subtitle = findViewById(R.id.subtitle);
        statusDot = findViewById(R.id.status_dot);
        statusText = findViewById(R.id.status_text);
        statsText = findViewById(R.id.stats_text);
        errorText = findViewById(R.id.error_text);
        startBtn = findViewById(R.id.start_btn);
        tipText = findViewById(R.id.tip_text);
        engineSpinner = findViewById(R.id.engine_spinner);
        labelTarget = findViewById(R.id.label_target);
        langSpinner = findViewById(R.id.lang_spinner);
        labelMode = findViewById(R.id.label_mode);
        modeSpinner = findViewById(R.id.mode_spinner);
        labelFont = findViewById(R.id.label_font);
        intervalVal = findViewById(R.id.interval_val);
        intervalSeek = findViewById(R.id.interval_seek);
        fontVal = findViewById(R.id.font_val);
        fontSeek = findViewById(R.id.font_seek);
        settingsTitle = findViewById(R.id.settings_title);
        labelBaidu = findViewById(R.id.label_baidu);
        baiduAppid = findViewById(R.id.baidu_appid);
        baiduKey = findViewById(R.id.baidu_key);
        labelLlm = findViewById(R.id.label_llm);
        llmUrl = findViewById(R.id.llm_url);
        llmKey = findViewById(R.id.llm_key);
        llmModel = findViewById(R.id.llm_model);
        saveBtn = findViewById(R.id.save_btn);
        testTitle = findViewById(R.id.test_title);
        testInput = findViewById(R.id.test_input);
        testBtn = findViewById(R.id.test_btn);
        testResult = findViewById(R.id.test_result);
        footer = findViewById(R.id.footer);
        langBtn = findViewById(R.id.lang_btn);
    }

    private static int indexOf(String[] arr, String v) {
        for (int i = 0; i < arr.length; i++) if (arr[i].equals(v)) return i;
        return 0;
    }

    private void loadUiFromSettings() {
        engineSpinner.setSelection(indexOf(Settings.ENGINE_CODES, Settings.engine(this)));
        langSpinner.setSelection(indexOf(Settings.LANG_CODES, Settings.dstLang(this)));
        modeSpinner.setSelection(indexOf(Settings.MODE_CODES, Settings.mode(this)));

        int ms = Settings.intervalMs(this);
        intervalSeek.setProgress(Math.max(0, Math.min(1700, ms - 300)));
        intervalVal.setText(ms + " ms");

        int pct = Math.round(Settings.fontScale(this) * 100);
        fontSeek.setProgress(Math.max(0, Math.min(120, pct - 60)));
        fontVal.setText(pct + "%");

        baiduAppid.setText(Settings.baiduAppId(this));
        baiduKey.setText(Settings.baiduKey(this));
        llmUrl.setText(Settings.llmUrl(this));
        llmKey.setText(Settings.llmKey(this));
        llmModel.setText(Settings.llmModel(this));
    }

    private void setupListeners() {
        langBtn.setOnClickListener(v -> {
            boolean en = Ui.isEn(this);
            Settings.setUiLang(this, en ? "zh" : "en");
            applyLang();
            renderStatus();
        });

        intervalSeek.setOnSeekBarChangeListener(new SimpleSeek() {
            @Override
            public void onProgressChanged(SeekBar seekBar, int progress, boolean fromUser) {
                intervalVal.setText((300 + progress) + " ms");
            }
        });
        fontSeek.setOnSeekBarChangeListener(new SimpleSeek() {
            @Override
            public void onProgressChanged(SeekBar seekBar, int progress, boolean fromUser) {
                fontVal.setText((60 + progress) + "%");
            }
        });

        startBtn.setOnClickListener(v -> onStartStopClicked());
        saveBtn.setOnClickListener(v -> {
            saveSettings();
            Toast.makeText(this, Ui.t(this, "设置已保存", "Settings saved"), Toast.LENGTH_SHORT).show();
        });
        testBtn.setOnClickListener(v -> runTestTranslate());
    }

    private abstract static class SimpleSeek implements SeekBar.OnSeekBarChangeListener {
        @Override
        public void onStartTrackingTouch(SeekBar seekBar) {}

        @Override
        public void onStopTrackingTouch(SeekBar seekBar) {}
    }

    private void applyLang() {
        boolean en = Ui.isEn(this);
        subtitle.setText(Ui.t(this, "画面实时翻译 · 手机版 v1.0.0", "Live screen translation · Mobile v1.0.0"));
        tipText.setText(Ui.t(this,
                "首次使用需授予悬浮窗权限；开始后切到任意应用即可看到译文浮层，停止请点通知栏的「停止」。",
                "Overlay permission is required on first use. After starting, switch to any app to see translations; tap Stop in the notification to finish."));
        labelTarget.setText(Ui.t(this, "目标语言", "Target language"));
        labelMode.setText(Ui.t(this, "显示模式", "Display mode"));
        labelFont.setText(Ui.t(this, "译文大小", "Text size"));
        settingsTitle.setText(Ui.t(this, "引擎设置", "Engine settings"));
        labelBaidu.setText(Ui.t(this, "百度翻译（通用版）", "Baidu Translate (standard)"));
        labelLlm.setText(Ui.t(this, "大模型（OpenAI 兼容接口）", "LLM (OpenAI-compatible API)"));
        baiduAppid.setHint(Ui.t(this, "AppID", "AppID"));
        baiduKey.setHint(Ui.t(this, "Key（密钥）", "Key (secret)"));
        llmUrl.setHint(Ui.t(this, "接口地址，如 https://open.bigmodel.cn/api/paas/v4", "Base URL, e.g. https://api.openai.com/v1"));
        llmModel.setHint(Ui.t(this, "模型名，如 glm-4-flash", "Model, e.g. glm-4-flash"));
        saveBtn.setText(Ui.t(this, "保存设置", "Save settings"));
        testTitle.setText(Ui.t(this, "试译一句", "Quick test"));
        testInput.setHint(Ui.t(this, "输入要翻译的文字", "Text to translate"));
        testBtn.setText(Ui.t(this, "测试翻译", "Translate"));
        footer.setText(Ui.t(this,
                "ScreenTranslator 手机版 v1.0.0 · MIT License\n官网 screentranslator-481.pages.dev",
                "ScreenTranslator Mobile v1.0.0 · MIT License\nWebsite: screentranslator-481.pages.dev"));
        langBtn.setText(en ? "中文" : "EN");

        String[] engineLabels = en
                ? new String[]{"Bing · Free, no key", "Baidu · AppID / Key required", "LLM · OpenAI-compatible"}
                : new String[]{"必应 · 免费免 Key", "百度翻译 · 需 AppID / Key", "大模型 · OpenAI 兼容"};
        String[] modeLabels = en
                ? new String[]{"Subtitle bar (draggable)", "In-place overlay"}
                : new String[]{"字幕条（可拖动）", "就地覆盖（原位）"};

        setSpinner(engineSpinner, engineLabels);
        setSpinner(langSpinner, Settings.LANG_LABELS.clone());
        setSpinner(modeSpinner, modeLabels);
        renderStatus();
    }

    private static void setSpinner(Spinner sp, String[] labels) {
        int sel = sp.getSelectedItemPosition();
        if (sel < 0) sel = 0;
        ArrayAdapter<String> ad = new ArrayAdapter<>(sp.getContext(), R.layout.spinner_item, labels);
        ad.setDropDownViewResource(R.layout.spinner_dropdown);
        sp.setAdapter(ad);
        sp.setSelection(Math.min(sel, labels.length - 1));
    }

    private void renderStatus() {
        boolean running = lastRunning || StatusBus.isRunning();
        statusDot.setTextColor(running ? 0xFF3DDC97 : 0xFF8FA8C8);
        statusText.setText(running ? Ui.t(this, "运行中", "Running") : Ui.t(this, "未运行", "Idle"));
        statsText.setText(lastStats == null || lastStats.isEmpty()
                ? Ui.t(this, "识别 0 行 · 翻译 0 行", "0 lines · 0 translated")
                : lastStats);
        if (lastErr != null && !lastErr.isEmpty()) {
            errorText.setVisibility(View.VISIBLE);
            errorText.setText(lastErr);
        } else {
            errorText.setVisibility(View.GONE);
        }
        startBtn.setText(running ? Ui.t(this, "停止翻译", "Stop") : Ui.t(this, "开始悬浮翻译", "Start floating translation"));
        startBtn.setBackgroundResource(running ? R.drawable.bg_danger : R.drawable.bg_primary);
    }

    private void saveSettings() {
        Settings.setEngine(this, Settings.ENGINE_CODES[Math.max(0, engineSpinner.getSelectedItemPosition())]);
        Settings.setDstLang(this, Settings.LANG_CODES[Math.max(0, langSpinner.getSelectedItemPosition())]);
        Settings.setMode(this, Settings.MODE_CODES[Math.max(0, modeSpinner.getSelectedItemPosition())]);
        Settings.setIntervalMs(this, 300 + intervalSeek.getProgress());
        Settings.setFontScale(this, (60 + fontSeek.getProgress()) / 100f);
        Settings.setBaidu(this, baiduAppid.getText().toString(), baiduKey.getText().toString());
        Settings.setLlm(this, llmUrl.getText().toString(), llmKey.getText().toString(), llmModel.getText().toString());
        if (StatusBus.isRunning()) {
            Intent r = new Intent(this, TranslateService.class).setAction(TranslateService.ACTION_RELOAD);
            startService(r);
        }
    }

    private void onStartStopClicked() {
        if (StatusBus.isRunning()) {
            startService(new Intent(this, TranslateService.class).setAction(TranslateService.ACTION_STOP));
            return;
        }
        saveSettings();
        if (!android.provider.Settings.canDrawOverlays(this)) {
            pendingOverlay = true;
            Toast.makeText(this,
                    Ui.t(this, "请先允许「显示在其他应用上层」，返回后会自动继续",
                            "Please allow \"Display over other apps\"; it will continue automatically when you return"),
                    Toast.LENGTH_LONG).show();
            startActivity(new Intent(android.provider.Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:" + getPackageName())));
            return;
        }
        continueStart();
    }

    private void continueStart() {
        if (Build.VERSION.SDK_INT >= 33
                && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, REQ_NOTIF);
            return;
        }
        requestCapture();
    }

    private void requestCapture() {
        MediaProjectionManager mpm = (MediaProjectionManager) getSystemService(Context.MEDIA_PROJECTION_SERVICE);
        if (mpm == null) {
            Toast.makeText(this, Ui.t(this, "此设备不支持屏幕捕获", "Screen capture is not supported on this device"), Toast.LENGTH_LONG).show();
            return;
        }
        startActivityForResult(mpm.createScreenCaptureIntent(), REQ_CAPTURE);
    }

    @Override
    protected void onResume() {
        super.onResume();
        StatusBus.bind(statusListener);
        if (pendingOverlay) {
            pendingOverlay = false;
            if (android.provider.Settings.canDrawOverlays(this)) continueStart();
            else Toast.makeText(this, Ui.t(this, "尚未授予悬浮窗权限", "Overlay permission not granted"), Toast.LENGTH_SHORT).show();
        }
    }

    @Override
    protected void onPause() {
        StatusBus.unbind(statusListener);
        super.onPause();
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == REQ_NOTIF) requestCapture();
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != REQ_CAPTURE) return;
        if (resultCode == RESULT_OK && data != null) {
            Intent svc = new Intent(this, TranslateService.class)
                    .setAction(TranslateService.ACTION_START)
                    .putExtra(TranslateService.EXTRA_RESULT_CODE, resultCode)
                    .putExtra(TranslateService.EXTRA_DATA, data);
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(svc);
            else startService(svc);
            Toast.makeText(this,
                    Ui.t(this, "已开始：切到要翻译的界面即可看到译文浮层",
                            "Started: switch to the content you want to translate"),
                    Toast.LENGTH_SHORT).show();
            moveTaskToBack(true);
        } else {
            Toast.makeText(this, Ui.t(this, "已取消屏幕捕获授权", "Screen capture permission cancelled"), Toast.LENGTH_SHORT).show();
        }
    }

    private void runTestTranslate() {
        String input = testInput.getText().toString().trim();
        if (input.isEmpty()) return;
        saveSettings();
        testResult.setVisibility(View.VISIBLE);
        testResult.setText(Ui.t(this, "翻译中…", "Translating…"));
        final String dst = Settings.dstLang(this);
        final Context app = getApplicationContext();
        new Thread(() -> {
            try {
                Translator.Engine eng = Translator.create(app);
                List<String> r = eng.translate(Collections.singletonList(input), dst);
                String out = r.isEmpty() ? "" : r.get(0);
                runOnUiThread(() -> testResult.setText(out.isEmpty() ? "(empty)" : out));
            } catch (Throwable t) {
                runOnUiThread(() -> testResult.setText(
                        Ui.t(app, "失败: ", "Failed: ") + (t.getMessage() == null ? t.toString() : t.getMessage())));
            }
        }, "st-test-translate").start();
    }
}