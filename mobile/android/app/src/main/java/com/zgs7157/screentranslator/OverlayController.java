package com.zgs7157.screentranslator;

import android.content.Context;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/** 管理译文浮层窗口：字幕条（可拖动）与就地覆盖（全屏不拦截触摸）。 */
public class OverlayController {
    public static class Line {
        public final String src;
        public String dst;
        public Rect box;

        public Line(String src, Rect box) {
            this.src = src;
            this.box = box;
        }
    }

    private final Context ctx;
    private final WindowManager wm;
    private final int screenW, screenH;

    private SubtitleOverlayView subtitleView;
    private WindowManager.LayoutParams subtitleLp;
    private InplaceOverlayView inplaceView;
    private WindowManager.LayoutParams inplaceLp;

    private String mode = "subtitle";
    private float fontScale = 1f;
    private float opacity = 0.88f;
    private int srcW = 1, srcH = 1;

    public OverlayController(Context ctx) {
        this.ctx = ctx.getApplicationContext();
        this.wm = (WindowManager) this.ctx.getSystemService(Context.WINDOW_SERVICE);
        DisplayMetrics dm = this.ctx.getResources().getDisplayMetrics();
        screenW = dm.widthPixels;
        screenH = dm.heightPixels;
    }

    public static boolean sameText(String a, String b) {
        if (a == null || b == null) return false;
        String x = a.replaceAll("\\s+", "").toLowerCase(Locale.ROOT);
        String y = b.replaceAll("\\s+", "").toLowerCase(Locale.ROOT);
        return !x.isEmpty() && x.equals(y);
    }

    public void configure(String mode, float fontScale, float opacity, int srcW, int srcH) {
        this.mode = "inplace".equals(mode) ? "inplace" : "subtitle";
        this.fontScale = fontScale;
        this.opacity = opacity;
        this.srcW = Math.max(1, srcW);
        this.srcH = Math.max(1, srcH);
        if ("inplace".equals(this.mode)) {
            removeSubtitle();
            ensureInplace();
        } else {
            removeInplace();
            ensureSubtitle();
        }
    }

    public void update(List<Line> lines) {
        if ("inplace".equals(mode)) {
            if (inplaceView != null) inplaceView.setContent(lines, srcW, srcH, fontScale, opacity);
        } else if (subtitleView != null) {
            List<String> texts = new ArrayList<>();
            if (lines != null) {
                for (Line l : lines) {
                    if (l.dst == null) continue;
                    String t = l.dst.trim();
                    if (t.isEmpty() || sameText(l.src, t)) continue;
                    if (texts.isEmpty() || !texts.get(texts.size() - 1).equals(t)) texts.add(t);
                    if (texts.size() >= 4) break;
                }
            }
            subtitleView.setContent(texts, fontScale, opacity);
        }
    }

    public void clear() {
        update(new ArrayList<>());
    }

    public void removeAll() {
        removeSubtitle();
        removeInplace();
    }

    // ------------------------------------------------------------------ 字幕条

    @SuppressWarnings("ClickableViewAccessibility")
    private void ensureSubtitle() {
        if (subtitleView != null) return;
        try {
            subtitleView = new SubtitleOverlayView(ctx);
            subtitleLp = new WindowManager.LayoutParams(
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.WRAP_CONTENT,
                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                    WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                            | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                            | WindowManager.LayoutParams.FLAG_SECURE
                            | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                    PixelFormat.TRANSLUCENT);
            subtitleLp.gravity = Gravity.BOTTOM | Gravity.START;
            subtitleLp.x = 0;
            subtitleLp.y = Ui.dp(ctx, 76);
            subtitleView.setOnTouchListener(new View.OnTouchListener() {
                int downRawY, startY;

                @Override
                public boolean onTouch(View v, MotionEvent ev) {
                    switch (ev.getActionMasked()) {
                        case MotionEvent.ACTION_DOWN:
                            downRawY = (int) ev.getRawY();
                            startY = subtitleLp.y;
                            return true;
                        case MotionEvent.ACTION_MOVE:
                            int ny = startY - (int) (ev.getRawY() - downRawY);
                            int maxY = Math.max(0, screenH - Ui.dp(ctx, 150));
                            int minY = -Ui.dp(ctx, 100);
                            subtitleLp.y = Math.max(minY, Math.min(maxY, ny));
                            try {
                                wm.updateViewLayout(subtitleView, subtitleLp);
                            } catch (Throwable ignored) {
                            }
                            return true;
                        default:
                            return true;
                    }
                }
            });
            wm.addView(subtitleView, subtitleLp);
        } catch (Throwable t) {
            subtitleView = null;
            subtitleLp = null;
        }
    }

    private void removeSubtitle() {
        if (subtitleView == null) return;
        try {
            wm.removeView(subtitleView);
        } catch (Throwable ignored) {
        }
        subtitleView = null;
        subtitleLp = null;
    }

    // ------------------------------------------------------------------ 就地覆盖

    private void ensureInplace() {
        if (inplaceView != null) return;
        try {
            inplaceView = new InplaceOverlayView(ctx);
            inplaceLp = new WindowManager.LayoutParams(
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                    WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                            | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
                            | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                            | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                            | WindowManager.LayoutParams.FLAG_SECURE,
                    PixelFormat.TRANSLUCENT);
            inplaceLp.gravity = Gravity.TOP | Gravity.START;
            inplaceLp.x = 0;
            inplaceLp.y = 0;
            wm.addView(inplaceView, inplaceLp);
        } catch (Throwable t) {
            inplaceView = null;
            inplaceLp = null;
        }
    }

    private void removeInplace() {
        if (inplaceView == null) return;
        try {
            wm.removeView(inplaceView);
        } catch (Throwable ignored) {
        }
        inplaceView = null;
        inplaceLp = null;
    }
}