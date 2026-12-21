package com.zgs7157.screentranslator;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.view.MotionEvent;
import android.view.View;

import java.util.ArrayList;
import java.util.List;

/** 底部悬浮字幕条：黑色半透明圆角面板 + 青色强调条，可上下拖动。 */
public class SubtitleOverlayView extends View {
    private final List<String> lines = new ArrayList<>();
    private final List<Float> fitted = new ArrayList<>();
    private float scale = 1f;
    private float opacity = 0.88f;

    private final Paint bgPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint borderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF rect = new RectF();
    private final int pad, barW, barLeft, gap;

    public SubtitleOverlayView(Context c) {
        super(c);
        pad = Ui.dp(c, 12);
        barW = Ui.dp(c, 4);
        barLeft = Ui.dp(c, 12);
        gap = Ui.dp(c, 9);
        borderPaint.setStyle(Paint.Style.STROKE);
        borderPaint.setStrokeWidth(Ui.dp(c, 1));
        borderPaint.setColor(0x805AD1FF);
        barPaint.setColor(0xFF5AD1FF);
        textPaint.setColor(0xFFF2F8FF);
        textPaint.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        textPaint.setShadowLayer(Ui.dp(c, 2), 0, 1, 0xCC000000);
        setLayerType(LAYER_TYPE_SOFTWARE, null); // 让阴影在低版本硬件加速下也生效
        setClickable(true);
    }

    public void setContent(List<String> newLines, float scale, float opacity) {
        lines.clear();
        if (newLines != null) lines.addAll(newLines);
        this.scale = Math.max(0.5f, scale);
        this.opacity = Math.max(0.3f, Math.min(1f, opacity));
        requestLayout();
        invalidate();
    }

    private float baseSize() {
        return Ui.sp(getContext(), 15f) * scale;
    }

    @Override
    protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
        int w = MeasureSpec.getSize(widthMeasureSpec);
        if (MeasureSpec.getMode(widthMeasureSpec) != MeasureSpec.EXACTLY) w = Ui.dp(getContext(), 360);
        fitted.clear();
        float avail = Math.max(10, w - pad * 2 - barW - gap);
        float total = pad * 2;
        for (String s : lines) {
            float size = baseSize();
            textPaint.setTextSize(size);
            float tw = textPaint.measureText(s);
            if (tw > avail && tw > 0) size = Math.max(Ui.sp(getContext(), 9f), size * avail / tw);
            fitted.add(size);
            total += size * 1.32f + Ui.dp(getContext(), 2);
        }
        int h = lines.isEmpty() ? 0 : Math.round(total);
        setMeasuredDimension(w, h);
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        if (lines.isEmpty()) return;
        int w = getWidth(), h = getHeight();
        if (w <= 0 || h <= 0) return;

        bgPaint.setColor(Color.argb(Math.round(opacity * 255), 8, 15, 30));
        float r = Ui.dp(getContext(), 14);
        rect.set(0, 0, w, h);
        canvas.drawRoundRect(rect, r, r, bgPaint);
        canvas.drawRoundRect(rect, r, r, borderPaint);
        canvas.drawRoundRect(new RectF(barLeft, pad, barLeft + barW, h - pad), barW / 2f, barW / 2f, barPaint);

        float y = pad;
        float tx = pad + barW + gap;
        for (int i = 0; i < lines.size(); i++) {
            float size = i < fitted.size() ? fitted.get(i) : baseSize();
            textPaint.setTextSize(size);
            float lh = size * 1.32f + Ui.dp(getContext(), 2);
            float baseline = y + lh / 2f - (textPaint.descent() + textPaint.ascent()) / 2f;
            canvas.drawText(lines.get(i), tx, baseline, textPaint);
            y += lh;
        }
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        // 触摸只用于拖动，由 OverlayController 的 OnTouchListener 实际处理布局参数
        return super.onTouchEvent(event);
    }
}