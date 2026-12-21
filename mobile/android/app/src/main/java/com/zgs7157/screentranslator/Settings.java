package com.zgs7157.screentranslator;

import android.content.Context;
import android.content.SharedPreferences;

/** 全部配置项（SharedPreferences 持久化）。密钥只保存在本机，不随安装包分发。 */
public final class Settings {
    private static final String P = "st_prefs";

    public static final String[] LANG_CODES = {"zh-Hans", "en", "ja", "ko", "fr", "de", "es", "ru"};
    public static final String[] LANG_LABELS = {"中文简体", "English", "日本語", "한국어", "Français", "Deutsch", "Español", "Русский"};
    public static final String[] ENGINE_CODES = {"bing", "baidu", "llm"};
    public static final String[] MODE_CODES = {"subtitle", "inplace"};

    private Settings() {}

    private static SharedPreferences sp(Context c) {
        return c.getSharedPreferences(P, Context.MODE_PRIVATE);
    }

    public static String dstLang(Context c) { return sp(c).getString("dst_lang", "zh-Hans"); }
    public static void setDstLang(Context c, String v) { sp(c).edit().putString("dst_lang", v).apply(); }

    public static String engine(Context c) { return sp(c).getString("engine", "bing"); }
    public static void setEngine(Context c, String v) { sp(c).edit().putString("engine", v).apply(); }

    public static String mode(Context c) { return sp(c).getString("mode", "subtitle"); }
    public static void setMode(Context c, String v) { sp(c).edit().putString("mode", v).apply(); }

    public static int intervalMs(Context c) { return clamp(sp(c).getInt("interval", 700), 300, 2000); }
    public static void setIntervalMs(Context c, int v) { sp(c).edit().putInt("interval", clamp(v, 300, 2000)).apply(); }

    /** 0.60 ~ 1.80 */
    public static float fontScale(Context c) { return clampF(sp(c).getInt("font_scale", 100) / 100f, 0.60f, 1.80f); }
    public static void setFontScale(Context c, float v) { sp(c).edit().putInt("font_scale", Math.round(clampF(v, 0.60f, 1.80f) * 100)).apply(); }

    /** 0.40 ~ 1.00 */
    public static float opacity(Context c) { return clampF(sp(c).getInt("opacity", 88) / 100f, 0.40f, 1.00f); }

    public static String uiLang(Context c) { return sp(c).getString("ui_lang", "auto"); }
    public static void setUiLang(Context c, String v) { sp(c).edit().putString("ui_lang", v).apply(); }

    public static String baiduAppId(Context c) { return sp(c).getString("baidu_appid", "").trim(); }
    public static String baiduKey(Context c) { return sp(c).getString("baidu_key", "").trim(); }
    public static void setBaidu(Context c, String appid, String key) {
        sp(c).edit().putString("baidu_appid", appid.trim()).putString("baidu_key", key.trim()).apply();
    }

    public static String llmUrl(Context c) { return sp(c).getString("llm_url", "").trim(); }
    public static String llmKey(Context c) { return sp(c).getString("llm_key", "").trim(); }
    public static String llmModel(Context c) { return sp(c).getString("llm_model", "glm-4-flash").trim(); }
    public static void setLlm(Context c, String url, String key, String model) {
        sp(c).edit().putString("llm_url", url.trim()).putString("llm_key", key.trim())
                .putString("llm_model", model.trim()).apply();
    }

    private static int clamp(int v, int lo, int hi) { return Math.max(lo, Math.min(hi, v)); }
    private static float clampF(float v, float lo, float hi) { return Math.max(lo, Math.min(hi, v)); }
}