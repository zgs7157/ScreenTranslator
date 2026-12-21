package com.zgs7157.screentranslator;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.text.TextPaint;
import android.text.TextUtils;
import android.view.View;

import java.util.ArrayList;
import java.util.List;

/** 全屏「就地覆盖」浮层：按 OCR 行框位置把译文盖回原来的位置。 */
public class InplaceOverlayView extends View {
    private final List<OverlayController.Line> lines = new ArrayList<>();
    private int srcW = 1, srcH = 1;
    private float scale = 1f;
    private float opacity = 0.88f;

    private final Paint bgPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint borderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final TextPaint textPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
    private final RectF r = new RectF();

    public InplaceOverlayView(Context c) {
        super(c);
        borderPaint.setStyle(Paint.Style.STROKE);
        borderPaint.setStrokeWidth(Ui.dp(c, 1));
        borderPaint.setColor(0x665AD1FF);
        textPaint.setColor(0xFFF2F8FF);
        textPaint.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        setBackgroundColor(Color.TRANSPARENT);
    }

    public void setContent(List<OverlayController.Line> list, int srcW, int srcH, float scale, float opacity) {
        lines.clear();
        if (list != null) lines.addAll(list);
        this.srcW = Math.max(1, srcW);
        this.srcH = Math.max(1, srcH);
        this.scale = Math.max(0.5f, scale);
        this.opacity = Math.max(0.3f, Math.min(1f, opacity));
        invalidate();
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        int vw = getWidth(), vh = getHeight();
        if (vw <= 0 || vh <= 0 || lines.isEmpty()) return;
        float sx = vw * 1f / srcW, sy = vh * 1f / srcH;
        Context c = getContext();
        float margin = Ui.dp(c, 2);
        float pad = Ui.dp(c, 4);
        float radius = Ui.dp(c, 4);
        float minSize = Ui.sp(c, 7.5f);
        float maxSize = Ui.sp(c, 22f) * scale;

        for (OverlayController.Line line : lines) {
            if (line.box == null) continue;
            String t = line.dst == null ? "" : line.dst.trim();
            if (t.isEmpty() || OverlayController.sameText(line.src, t)) continue;

            r.set(line.box.left * sx - margin, line.box.top * sy - margin,
                    line.box.right * sx + margin, line.box.bottom * sy + margin);
            r.left = Math.max(0, r.left);
            r.top = Math.max(0, r.top);
            r.right = Math.min(vw, r.right);
            r.bottom = Math.min(vh, r.bottom);
            if (r.width() < Ui.dp(c, 14) || r.height() < Ui.dp(c, 10)) continue;

            bgPaint.setColor(Color.argb(Math.round(opacity * 255), 9, 20, 38));
            canvas.drawRoundRect(r, radius, radius, bgPaint);
            canvas.drawRoundRect(r, radius, radius, borderPaint);

            float avail = r.width() - pad * 2;
            if (avail <= 4) continue;
            float size = Math.max(minSize, Math.min(maxSize, r.height() * 0.60f));
            textPaint.setTextSize(size);
            float tw = textPaint.measureText(t);
            if (tw > avail && tw > 0) {
                size = size * avail / tw;
                if (size < minSize) {
                    size = minSize;
                    CharSequence cut = TextUtils.ellipsize(t, textPaint, avail, TextUtils.TruncateAt.END);
                    t = cut.toString();
                }
                textPaint.setTextSize(size);
                tw = textPaint.measureText(t);
            }
            float baseline = r.centerY() - (textPaint.descent() + textPaint.ascent()) / 2f;
            canvas.drawText(t, r.left + pad, baseline, textPaint);
        }
    }
}