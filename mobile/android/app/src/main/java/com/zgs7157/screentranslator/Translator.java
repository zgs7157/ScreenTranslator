package com.zgs7157.screentranslator;

import android.content.Context;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.CookieHandler;
import java.net.CookieManager;
import java.net.CookiePolicy;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * 翻译引擎（与桌面版同一批接口，纯 HttpURLConnection 实现，不依赖第三方 SDK）：
 *  - bing  : 必应网页翻译，免费免 Key，国内可直连
 *  - baidu : 百度翻译开放平台通用文本翻译（用户自备 AppID / Key）
 *  - llm   : OpenAI 兼容大模型接口（用户自备地址 / Key / 模型名）
 */
public final class Translator {
    private static final String UA =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";

    static {
        try {
            CookieHandler.setDefault(new CookieManager(null, CookiePolicy.ACCEPT_ALL));
        } catch (Throwable ignored) {
        }
    }

    public interface Engine {
        List<String> translate(List<String> texts, String dst) throws Exception;
    }

    private Translator() {}

    public static Engine create(Context c) {
        String eng = Settings.engine(c);
        if ("baidu".equals(eng)) {
            String id = Settings.baiduAppId(c), key = Settings.baiduKey(c);
            if (id.isEmpty() || key.isEmpty()) {
                throw new IllegalArgumentException(Ui.t(c,
                        "请先在「引擎设置」填写百度翻译 AppID 和 Key",
                        "Please fill in Baidu AppID and Key in Engine settings first"));
            }
            return new BaiduEngine(id, key);
        }
        if ("llm".equals(eng)) {
            String url = Settings.llmUrl(c);
            if (url.isEmpty()) {
                throw new IllegalArgumentException(Ui.t(c,
                        "请先在「引擎设置」填写大模型接口地址",
                        "Please fill in the LLM API base URL in Engine settings first"));
            }
            return new LlmEngine(url, Settings.llmKey(c), Settings.llmModel(c));
        }
        return new BingEngine();
    }

    // ------------------------------------------------------------------ 语言工具

    public static final class Lang {
        private Lang() {}

        public static boolean hasContent(String s) {
            if (s == null) return false;
            for (int i = 0; i < s.length(); ) {
                int cp = s.codePointAt(i);
                if (Character.isLetterOrDigit(cp)) return true;
                i += Character.charCount(cp);
            }
            return false;
        }

        private static int countCjk(String s) {
            int n = 0;
            for (int i = 0; i < s.length(); i++) {
                char ch = s.charAt(i);
                if ((ch >= 0x4E00 && ch <= 0x9FFF) || (ch >= 0x3400 && ch <= 0x4DBF)) n++;
            }
            return n;
        }

        private static int countKana(String s) {
            int n = 0;
            for (int i = 0; i < s.length(); i++) {
                char ch = s.charAt(i);
                if (ch >= 0x3040 && ch <= 0x30FF) n++;
            }
            return n;
        }

        private static int countHangul(String s) {
            int n = 0;
            for (int i = 0; i < s.length(); i++) {
                char ch = s.charAt(i);
                if ((ch >= 0xAC00 && ch <= 0xD7AF) || (ch >= 0x1100 && ch <= 0x11FF)) n++;
            }
            return n;
        }

        private static int countLatin(String s) {
            int n = 0;
            for (int i = 0; i < s.length(); i++) {
                char ch = s.charAt(i);
                if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') || (ch >= 0x00C0 && ch <= 0x024F)) n++;
            }
            return n;
        }

        /** 一行文字是否已经是目标语言（是则不再送去翻译，避免把中文界面翻成中文）。 */
        public static boolean looksLikeTarget(String text, String dst) {
            if (text == null || text.isEmpty()) return false;
            if ("zh-Hans".equals(dst)) {
                int cjk = countCjk(text), latin = countLatin(text);
                return cjk > 0 && cjk * 2 >= latin;
            }
            if ("ja".equals(dst)) return countKana(text) > 0;
            if ("ko".equals(dst)) return countHangul(text) > 0;
            return false;
        }

        public static String faqLangName(String code) {
            switch (code) {
                case "zh-Hans": return "中文";
                case "en": return "English";
                case "ja": return "日本語";
                case "ko": return "한국어";
                case "fr": return "Français";
                case "de": return "Deutsch";
                case "es": return "Español";
                case "ru": return "Русский";
                default: return code;
            }
        }
    }

    // ------------------------------------------------------------------ 公共 HTTP 工具

    private static HttpURLConnection open(String url, String method, int connectMs, int readMs) throws Exception {
        HttpURLConnection con = (HttpURLConnection) new URL(url).openConnection();
        con.setRequestMethod(method);
        con.setConnectTimeout(connectMs);
        con.setReadTimeout(readMs);
        con.setRequestProperty("User-Agent", UA);
        con.setRequestProperty("Accept-Language", "zh-CN,zh;q=0.9,en;q=0.8");
        con.setInstanceFollowRedirects(true);
        return con;
    }

    private static String readStream(InputStream in) throws Exception {
        if (in == null) return "";
        StringBuilder sb = new StringBuilder();
        try (BufferedReader br = new BufferedReader(new InputStreamReader(in, StandardCharsets.UTF_8))) {
            char[] buf = new char[4096];
            int n;
            while ((n = br.read(buf)) > 0) sb.append(buf, 0, n);
        }
        return sb.toString();
    }

    private static String readBody(HttpURLConnection con) throws Exception {
        int code = con.getResponseCode();
        InputStream in = code >= 200 && code < 400 ? con.getInputStream() : con.getErrorStream();
        String body = readStream(in);
        if (code < 200 || code >= 400) {
            throw new RuntimeException("HTTP " + code + " " + (body.length() > 120 ? body.substring(0, 120) : body));
        }
        return body;
    }

    private static String enc(String s) {
        try {
            return URLEncoder.encode(s, "UTF-8");
        } catch (Exception e) {
            return s;
        }
    }

    private static String md5(String s) {
        try {
            MessageDigest md = MessageDigest.getInstance("MD5");
            byte[] d = md.digest(s.getBytes(StandardCharsets.UTF_8));
            StringBuilder sb = new StringBuilder();
            for (byte b : d) sb.append(String.format("%02x", b & 0xff));
            return sb.toString();
        } catch (Exception e) {
            throw new RuntimeException(e);
        }
    }

    // ------------------------------------------------------------------ 必应（免费）

    public static final class BingEngine implements Engine {
        private static final Pattern P_IG = Pattern.compile("IG:\"([0-9A-F]+)\"");
        private static final Pattern P_IID = Pattern.compile("data-iid=\"([^\"]+)\"");
        private static final Pattern P_HELPER = Pattern.compile(
                "params_AbusePreventionHelper\\s*=\\s*\\[\\s*(\\d+)\\s*,\\s*\"([^\"]+)\"\\s*,\\s*(\\d+)\\s*\\]");

        private String host = "https://cn.bing.com";
        private String ig, iid, key, token;
        private long ts = 0;

        private synchronized void ensureToken() throws Exception {
            if (token != null && System.currentTimeMillis() - ts < 600_000L) return;
            Exception last = null;
            for (String h : new String[]{"https://cn.bing.com", "https://www.bing.com"}) {
                try {
                    HttpURLConnection con = open(h + "/translator", "GET", 8000, 12000);
                    con.setRequestProperty("Referer", "https://cn.bing.com/translator");
                    String html = readBody(con);
                    Matcher m1 = P_IG.matcher(html), m2 = P_IID.matcher(html), m3 = P_HELPER.matcher(html);
                    if (m1.find() && m2.find() && m3.find()) {
                        host = h;
                        ig = m1.group(1);
                        iid = m2.group(1);
                        key = m3.group(1);
                        token = m3.group(2);
                        ts = System.currentTimeMillis();
                        return;
                    }
                    last = new RuntimeException("解析必应页面失败");
                } catch (Exception e) {
                    last = e;
                }
            }
            throw new RuntimeException("必应翻译初始化失败: " + (last == null ? "unknown" : last.getMessage()));
        }

        private String one(String text, String dst) throws Exception {
            if (text.length() > 1200) text = text.substring(0, 1200);
            Exception last = null;
            for (int attempt = 0; attempt < 2; attempt++) {
                try {
                    ensureToken();
                    String url = host + "/ttranslatev3?isVertical=1&&IG=" + ig + "&IID=" + iid;
                    String form = "fromLang=auto-detect&to=" + enc(dst) + "&text=" + enc(text)
                            + "&token=" + enc(token) + "&key=" + enc(key);
                    HttpURLConnection con = open(url, "POST", 8000, 15000);
                    con.setDoOutput(true);
                    con.setRequestProperty("Content-Type", "application/x-www-form-urlencoded");
                    con.setRequestProperty("Referer", host + "/translator");
                    try (OutputStream os = con.getOutputStream()) {
                        os.write(form.getBytes(StandardCharsets.UTF_8));
                    }
                    String body = readBody(con).trim();
                    if (body.startsWith("[")) {
                        JSONArray arr = new JSONArray(body);
                        JSONObject tr = arr.getJSONObject(0).getJSONArray("translations").getJSONObject(0);
                        String out = tr.getString("text");
                        if (out != null && !out.isEmpty()) return out;
                    }
                    synchronized (this) { token = null; }
                } catch (Exception e) {
                    last = e;
                    synchronized (this) { token = null; }
                    Thread.sleep(250);
                }
            }
            throw new RuntimeException("必应翻译失败: " + (last == null ? "空响应" : last.getMessage()));
        }

        @Override
        public List<String> translate(List<String> texts, String dst) throws Exception {
            if (texts.isEmpty()) return new ArrayList<>();
            int n = texts.size();
            ExecutorService pool = Executors.newFixedThreadPool(Math.min(4, n));
            try {
                List<Future<String>> fs = new ArrayList<>();
                for (String t : texts) fs.add(pool.submit((Callable<String>) () -> one(t, dst)));
                List<String> out = new ArrayList<>(n);
                Exception firstErr = null;
                for (Future<String> f : fs) {
                    try {
                        out.add(f.get(25, TimeUnit.SECONDS));
                    } catch (Exception e) {
                        if (firstErr == null) firstErr = e;
                        out.add("");
                    }
                }
                if (firstErr != null && out.stream().allMatch(s -> s.isEmpty())) throw firstErr;
                return out;
            } finally {
                pool.shutdownNow();
            }
        }
    }

    // ------------------------------------------------------------------ 百度通用文本翻译

    public static final class BaiduEngine implements Engine {
        private final String appid, key;

        public BaiduEngine(String appid, String key) {
            this.appid = appid;
            this.key = key;
        }

        private static String mapLang(String code) {
            switch (code) {
                case "zh-Hans": return "zh";
                case "ja": return "jp";
                case "ko": return "kor";
                case "fr": return "fra";
                case "es": return "spa";
                default: return code;
            }
        }

        private List<String> chunk(List<String> texts, String dst) throws Exception {
            String q = String.join("\n", texts);
            long salt = System.currentTimeMillis() % 1_000_000_000L + 1000;
            String sign = md5(appid + q + salt + key);
            String form = "q=" + enc(q) + "&from=auto&to=" + enc(mapLang(dst))
                    + "&appid=" + enc(appid) + "&salt=" + salt + "&sign=" + sign;
            HttpURLConnection con = open("https://fanyi-api.baidu.com/api/trans/vip/translate", "POST", 8000, 15000);
            con.setDoOutput(true);
            con.setRequestProperty("Content-Type", "application/x-www-form-urlencoded");
            try (OutputStream os = con.getOutputStream()) {
                os.write(form.getBytes(StandardCharsets.UTF_8));
            }
            JSONObject js = new JSONObject(readBody(con));
            if (js.has("error_code")) {
                throw new RuntimeException("百度翻译错误 " + js.optString("error_code") + ": " + js.optString("error_msg"));
            }
            JSONArray res = js.getJSONArray("trans_result");
            List<String> out = new ArrayList<>();
            for (int i = 0; i < res.length(); i++) out.add(res.getJSONObject(i).optString("dst", ""));
            if (out.size() != texts.size()) {
                if (out.size() == 1) {
                    List<String> one = new ArrayList<>();
                    one.add(out.get(0));
                    return one;
                }
                throw new RuntimeException("百度返回行数不一致 (" + out.size() + "/" + texts.size() + ")");
            }
            return out;
        }

        @Override
        public List<String> translate(List<String> texts, String dst) throws Exception {
            List<String> out = new ArrayList<>();
            List<String> cur = new ArrayList<>();
            int chars = 0;
            for (String t : texts) {
                if (!cur.isEmpty() && (cur.size() >= 30 || chars + t.length() > 1600)) {
                    out.addAll(chunk(cur, dst));
                    cur.clear();
                    chars = 0;
                }
                cur.add(t);
                chars += t.length() + 1;
            }
            if (!cur.isEmpty()) out.addAll(chunk(cur, dst));
            return out;
        }
    }

    // ------------------------------------------------------------------ OpenAI 兼容大模型

    public static final class LlmEngine implements Engine {
        private final String baseUrl, apiKey, model;

        public LlmEngine(String baseUrl, String apiKey, String model) {
            String u = baseUrl.trim();
            while (u.endsWith("/")) u = u.substring(0, u.length() - 1);
            this.baseUrl = u;
            this.apiKey = apiKey == null ? "" : apiKey.trim();
            this.model = (model == null || model.trim().isEmpty()) ? "glm-4-flash" : model.trim();
        }

        private String endpoint() {
            return baseUrl.endsWith("/chat/completions") ? baseUrl : baseUrl + "/chat/completions";
        }

        private List<String> chunk(List<String> texts, String dst) throws Exception {
            String joined = String.join(" ||| ", texts);
            String prompt = "你是专业的屏幕翻译。把下面用 ||| 分隔的每一段翻译成" + Lang.faqLangName(dst)
                    + "。只输出译文，保持同样的 ||| 分隔和顺序，不要解释、不要编号。\n\n" + joined;
            JSONObject body = new JSONObject();
            body.put("model", model);
            body.put("temperature", 0.2);
            body.put("stream", false);
            JSONArray msgs = new JSONArray();
            JSONObject sys = new JSONObject();
            sys.put("role", "system");
            sys.put("content", "你是精准的机器翻译引擎，只输出译文。");
            JSONObject usr = new JSONObject();
            usr.put("role", "user");
            usr.put("content", prompt);
            msgs.put(sys);
            msgs.put(usr);
            body.put("messages", msgs);

            HttpURLConnection con = open(endpoint(), "POST", 8000, 40000);
            con.setDoOutput(true);
            con.setRequestProperty("Content-Type", "application/json");
            if (!apiKey.isEmpty()) con.setRequestProperty("Authorization", "Bearer " + apiKey);
            try (OutputStream os = con.getOutputStream()) {
                os.write(body.toString().getBytes(StandardCharsets.UTF_8));
            }
            JSONObject js = new JSONObject(readBody(con));
            String content = js.getJSONArray("choices").getJSONObject(0).getJSONObject("message")
                    .optString("content", "").trim();
            String[] parts = content.split("\\|\\|\\|");
            List<String> out = new ArrayList<>();
            for (String p : parts) out.add(p.trim());
            if (out.size() != texts.size()) {
                if (texts.size() == 1 && !content.isEmpty()) {
                    out.clear();
                    out.add(content);
                } else {
                    throw new RuntimeException("大模型返回行数与输入不一致 (" + out.size() + "/" + texts.size() + ")");
                }
            }
            return out;
        }

        @Override
        public List<String> translate(List<String> texts, String dst) throws Exception {
            List<String> out = new ArrayList<>();
            List<String> cur = new ArrayList<>();
            int chars = 0;
            for (String t : texts) {
                if (!cur.isEmpty() && (cur.size() >= 16 || chars + t.length() > 1000)) {
                    out.addAll(chunk(cur, dst));
                    cur.clear();
                    chars = 0;
                }
                cur.add(t);
                chars += t.length() + 1;
            }
            if (!cur.isEmpty()) out.addAll(chunk(cur, dst));
            return out;
        }
    }
}