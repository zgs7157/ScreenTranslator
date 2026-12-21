package com.zgs7157.screentranslator;

import android.content.Context;
import android.util.TypedValue;

import java.util.Locale;

/** 极简界面双语与尺寸工具：与桌面版 v1.0.3 一致，中文 / English 即时切换。 */
public final class Ui {
    private Ui() {}

    public static boolean isEn(Context c) {
        String v = Settings.uiLang(c);
        if ("zh".equals(v)) return false;
        if ("en".equals(v)) return true;
        return !Locale.getDefault().getLanguage().startsWith("zh");
    }

    public static String t(Context c, String zh, String en) {
        return isEn(c) ? en : zh;
    }

    public static int dp(Context c, float v) {
        return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, c.getResources().getDisplayMetrics()));
    }

    public static float sp(Context c, float v) {
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, v, c.getResources().getDisplayMetrics());
    }
}