# -*- coding: utf-8 -*-
"""翻译引擎：必应网页版（免费直连）、MyMemory（免费备用）、OpenAI 兼容大模型。"""
import hashlib
import json
import random
import re
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import requests

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36")

LANG_ALIAS = {
    "zh-Hans": "zh-Hans", "zh-CN": "zh-Hans", "zh": "zh-Hans",
    "en": "en", "en-US": "en",
    "ja": "ja", "ko": "ko", "fr": "fr", "de": "de", "ru": "ru", "es": "es",
}

MYMEMORY_PAIR = {"zh-Hans": "zh-CN", "en": "en", "ja": "ja", "ko": "ko",
                 "fr": "fr", "de": "de", "ru": "ru", "es": "es"}

SEP = " ||| "


class BaseEngine:
    name = "base"

    def translate_batch(self, texts, src, dst):
        raise NotImplementedError


class BingEngine(BaseEngine):
    """必应翻译网页接口，无需 Key，国内可直连。"""
    name = "bing"

    def __init__(self):
        self._sess = requests.Session()
        self._sess.headers.update({"User-Agent": UA, "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
                                   "Referer": "https://cn.bing.com/translator"})
        self._token = None
        self._lock = threading.Lock()
        self._host = "https://cn.bing.com"

    def _refresh(self):
        last = None
        for host in ("https://cn.bing.com", "https://www.bing.com"):
            try:
                r = self._sess.get(host + "/translator", timeout=12)
                html = r.text
                ig = re.search(r'IG:"([0-9A-F]+)"', html)
                iid = re.search(r'data-iid="([^"]+)"', html)
                helper = re.search(
                    r'params_AbusePreventionHelper\s*=\s*\[\s*(\d+)\s*,\s*"([^"]+)"\s*,\s*(\d+)\s*\]', html)
                if not (ig and iid and helper):
                    last = "parse failed"
                    continue
                self._host = host
                self._token = {"ig": ig.group(1), "iid": iid.group(1),
                               "key": helper.group(1), "token": helper.group(2), "ts": time.time()}
                return True
            except Exception as e:  # noqa: BLE001
                last = repr(e)
        raise RuntimeError(f"必应翻译初始化失败: {last}")

    def _one(self, text, src, dst):
        for attempt in range(2):
            tok = self._token
            if tok is None or time.time() - tok["ts"] > 600:
                with self._lock:
                    if self._token is None or time.time() - self._token["ts"] > 600:
                        self._refresh()
                tok = self._token
            url = f"{self._host}/ttranslatev3?isVertical=1&&IG={tok['ig']}&IID={tok['iid']}"
            data = {"fromLang": "auto-detect" if src in (None, "auto") else src,
                    "to": dst, "text": text, "token": tok["token"], "key": tok["key"]}
            try:
                r = self._sess.post(url, data=data, timeout=15)
                if r.status_code == 200 and r.text.strip().startswith("["):
                    js = r.json()
                    if js and js[0].get("translations"):
                        return js[0]["translations"][0]["text"]
                with self._lock:
                    self._token = None
            except Exception:
                with self._lock:
                    self._token = None
                time.sleep(0.3)
        raise RuntimeError("bing failed")


class MyMemoryEngine(BaseEngine):
    name = "mymemory"

    def __init__(self):
        self._sess = requests.Session()
        self._sess.headers.update({"User-Agent": UA})

    def _one(self, text, src, dst):
        sl = MYMEMORY_PAIR.get(src, "en")
        tl = MYMEMORY_PAIR.get(dst, "zh-CN")
        r = self._sess.get("https://api.mymemory.translated.net/get",
                           params={"q": text, "langpair": f"{sl}|{tl}"}, timeout=15)
        js = r.json()
        t = (js.get("responseData") or {}).get("translatedText")
        if not t:
            raise RuntimeError("mymemory empty")
        return t


class LlmEngine(BaseEngine):
    """OpenAI 兼容接口（智谱 / DeepSeek / OpenAI / 本地 llama.cpp、Ollama 等）。"""
    name = "llm"
    supports_native_batch = True

    def __init__(self, base_url, api_key, model, timeout=40):
        self.base_url = (base_url or "").rstrip("/")
        self.api_key = api_key or ""
        self.model = model or "glm-4-flash"
        self.timeout = timeout
        self._sess = requests.Session()

    def translate_batch(self, texts, src, dst):
        if not texts:
            return []
        prompt = ("你是专业的屏幕翻译。把下面用 ||| 分隔的每一段翻译成" + _lang_name(dst) +
                  "。只输出译文，保持同样的 ||| 分隔和顺序，不要解释、不要编号。\n\n")
        joined = " ||| ".join(texts)
        body = {"model": self.model, "temperature": 0.2, "stream": False,
                "messages": [{"role": "system", "content": "你是精准的机器翻译引擎，只输出译文。"},
                             {"role": "user", "content": prompt + joined}]}
        headers = {"Content-Type": "application/json"}
        if self.api_key:
            headers["Authorization"] = "Bearer " + self.api_key
        r = self._sess.post(self.base_url + "/chat/completions", json=body, headers=headers,
                            timeout=self.timeout)
        r.raise_for_status()
        content = r.json()["choices"][0]["message"]["content"].strip()
        parts = [p.strip() for p in content.split("|||")]
        if len(parts) != len(texts):
            parts = [content] if len(texts) == 1 else parts
        if len(parts) != len(texts):
            raise RuntimeError("大模型返回行数与输入不一致")
        return parts


class BaiduEngine(BaseEngine):
    """百度翻译开放平台通用文本翻译。标准版 5 万字符/月，个人认证后高级版 100 万字符/月。"""
    name = "baidu"
    supports_native_batch = True
    ENDPOINT = "https://fanyi-api.baidu.com/api/trans/vip/translate"
    LANG = {"zh-Hans": "zh", "zh-CN": "zh", "zh": "zh", "en": "en",
            "ja": "jp", "ko": "kor", "fr": "fra", "de": "de", "ru": "ru", "es": "spa"}

    def __init__(self, appid="", key=""):
        self.appid = (appid or "").strip()
        self.key = (key or "").strip()
        self._sess = requests.Session()

    @property
    def ready(self):
        return bool(self.appid and self.key)

    def preconnect(self):
        try:
            self._sess.get("https://fanyi-api.baidu.com/", timeout=8)
        except Exception:
            pass

    def translate_batch(self, texts, src, dst):
        if not self.ready:
            raise RuntimeError("没有填百度的 AppID / 密钥（点“设置…”填写）")
        for attempt in range(2):
            try:
                return self._one_try(texts, src, dst)
            except RuntimeError as e:
                if "54003" in str(e) and attempt == 0:
                    time.sleep(1.0)       # 标准版 QPS=1，等一秒再来
                    continue
                raise

    def _one_try(self, texts, src, dst):
        import hashlib
        import random

        params = [("from", "auto" if src in (None, "", "auto") else self.LANG.get(src, src)),
                  ("to", self.LANG.get(dst, dst)),
                  ("appid", self.appid),
                  ("salt", str(random.randint(32768, 65536)))]
        for t in texts:
            params.append(("q", t))
        salt = params[3][1]
        sign_src = self.appid + "".join(texts) + salt + self.key
        params.append(("sign", hashlib.md5(sign_src.encode("utf-8")).hexdigest()))

        r = self._sess.post(self.ENDPOINT, params=params, timeout=25)
        js = r.json()
        if "error_code" in js:
            code = str(js.get("error_code"))
            hint = {"52001": "请求超时，重试即可", "52003": "AppID 或密钥不对",
                    "54001": "签名错误，检查密钥", "54003": "调用太频繁（QPS 超限）",
                    "54004": "账户余额/免费额度不足", "58002": "服务已关闭，去控制台开启"}.get(code, js.get("error_msg", ""))
            raise RuntimeError(f"百度翻译错误 {code}：{hint}")
        items = js.get("trans_result") or []
        out, idx = [], 0
        for t in texts:
            got = ""
            while idx < len(items) and items[idx].get("src") == t:
                got += items[idx].get("dst", "")
                idx += 1
            if not got and idx < len(items):
                got = items[idx].get("dst", "")
                idx += 1
            out.append(got)
        return out


class BaiduLlmEngine(BaseEngine):
    """百度「大模型文本翻译」API —— fanyi-api.baidu.com 控制台「API Keys 管理」里的 Key。

    请求体：appid / apiKey / from / to / q / salt(整数) / sign。
    官方没给公开文档，签名规则靠探测：依次试几种组合，第一次试通就记住。
    """
    name = "baidu_llm"
    supports_native_batch = True
    URL = "https://fanyi-api.baidu.com/ait/api/aiTextTranslate"

    ERR = {"54000": "没填 appid", "52003": "这个大模型翻译服务没开通 / AppID 不对",
           "54001": "签名不对（密钥没填或不对）", "54003": "调用太频繁（QPS 超限）",
           "54004": "免费额度用完了", "58002": "服务被关闭，去控制台打开"}

    def __init__(self, appid="", api_key="", secret=""):
        self.appid = (appid or "").strip()
        self.api_key = (api_key or "").strip()
        self.secret = (secret or "").strip()
        self._sess = requests.Session()
        self._sess.headers.update({
            "Content-Type": "application/json;charset=utf-8",
            "Origin": "https://fanyi-api.baidu.com",
            "Referer": "https://fanyi-api.baidu.com/",
            "User-Agent": UA,
        })
        self._scheme = None
        self._lock = threading.Lock()

    @property
    def ready(self):
        return bool(self.appid and self.api_key)

    def preconnect(self):
        try:
            self._sess.get("https://fanyi-api.baidu.com/", timeout=8)
        except Exception:  # noqa: BLE001
            pass

    def _variants(self, q, salt):
        base = "{}{}{}".format(self.appid, q, salt)
        out = [base, base + self.api_key]
        if self.secret:
            out.append(base + self.secret)
        return out

    # 这套接口用的是百度自己的语言码（日语 jp、韩语 kor、法语 fra、西语 spa），
    # 传 ja/ko 会直接 58001「语言方向不支持」。标准码和百度码都收下。
    LANG = {"zh-Hans": "zh", "zh-CN": "zh", "zh": "zh", "cht": "cht",
            "en-US": "en", "en": "en",
            "ja": "jp", "jp": "jp", "ko": "kor", "kor": "kor",
            "fr": "fra", "fra": "fra", "es": "spa", "spa": "spa",
            "de": "de", "ru": "ru", "it": "it", "pt": "pt",
            "th": "th", "vi": "vie", "ar": "ara", "nl": "nl", "pl": "pl"}

    def _request(self, q, src, dst):
        dst = self.LANG.get(dst, dst)
        if src not in (None, "", "auto"):
            src = self.LANG.get(src, src)
        salt = int(time.time() * 1000) + random.randint(0, 999)
        schemes = range(len(self._variants(q, salt)))
        order = ([self._scheme] if self._scheme is not None else []) + \
                [i for i in schemes if i != self._scheme]
        last = None
        for i in order:
            sign = hashlib.md5(self._variants(q, salt)[i].encode("utf-8")).hexdigest()
            body = {"appid": self.appid, "apiKey": self.api_key,
                    "from": "auto" if src in (None, "", "auto") else src,
                    "to": dst, "q": q, "salt": salt, "sign": sign}
            try:
                r = self._sess.post(self.URL, json=body, timeout=25)
                js = r.json()
            except Exception as e:  # noqa: BLE001
                last = "网络错误：{}".format(e)
                continue
            code = str(js.get("error_code", "0"))
            if code == "0":
                with self._lock:
                    self._scheme = i
                return self._text(js)
            if code == "54001":  # 签名不对，换下一种试
                last = "54001"
                continue
            raise RuntimeError("百度大模型翻译错误 {}：{}".format(
                code, self.ERR.get(code, js.get("error_msg", ""))))
        raise RuntimeError("百度大模型翻译签名失败（54001）：AppID 和 API Key 不是一对，"
                           "或在“设置…”的第三个框填上控制台里的“密钥”再试")

    @staticmethod
    def _text(js):
        d = js.get("data")
        if isinstance(d, str):
            return d
        if not isinstance(d, dict):
            d = js  # 结果直接平铺在顶层的情况
        if isinstance(d, dict):
            for k in ("trans", "result", "dst", "text", "trans_result"):
                v = d.get(k)
                if isinstance(v, str):
                    return v
                if isinstance(v, list):
                    parts = []
                    for it in v:
                        if isinstance(it, str):
                            parts.append(it)
                        elif isinstance(it, dict):
                            for kk in ("dst", "trans", "text", "result"):
                                if isinstance(it.get(kk), str):
                                    parts.append(it[kk])
                                    break
                    if parts:
                        return "\n".join(parts)
        raise RuntimeError("百度大模型翻译返回了没见过的结构：{}".format(str(js)[:200]))

    def _one(self, text, src, dst):
        return self._request(text, src, dst)

    def translate_batch(self, texts, src, dst):
        if not self.ready:
            raise RuntimeError("没填百度大模型的 AppID / API Key（点“设置…”填）")
        texts = list(texts)
        if not texts:
            return []
        got = self._request("\n".join(texts), src, dst)
        parts = got.split("\n")
        if len(parts) == len(texts):
            return [x.strip() for x in parts]
        if len(texts) == 1:
            return [got.strip()]
        with ThreadPoolExecutor(max_workers=4) as ex:
            return list(ex.map(lambda t: self._one(t, src, dst), texts))


class AzureEngine(BaseEngine):
    """微软 Azure Translator（F0 免费层）。一次请求可批量送 100 条，延迟通常 100~300 ms。"""
    name = "azure"
    supports_native_batch = True
    ENDPOINT = "https://api.cognitive.microsofttranslator.com/translate"

    def __init__(self, key="", region=""):
        self.key = (key or "").strip()
        self.region = (region or "").strip()
        self._sess = requests.Session()

    @property
    def ready(self):
        return bool(self.key)

    def preconnect(self):
        try:
            self._sess.get("https://api.cognitive.microsofttranslator.com/", timeout=8)
        except Exception:
            pass

    def translate_batch(self, texts, src, dst):
        if not self.key:
            raise RuntimeError("没有填 Azure Key（设置… 里填 Key 和区域）")
        params = {"api-version": "3.0", "to": dst}
        if src not in (None, "", "auto"):
            params["from"] = src
        headers = {"Ocp-Apim-Subscription-Key": self.key,
                   "Content-Type": "application/json; charset=UTF-8"}
        if self.region:
            headers["Ocp-Apim-Subscription-Region"] = self.region
        body = [{"Text": t} for t in texts]
        r = self._sess.post(self.ENDPOINT, params=params, json=body, headers=headers, timeout=25)
        if r.status_code == 401:
            raise RuntimeError("Azure 拒绝了 Key（401）：Key 或区域不对")
        if r.status_code == 403:
            raise RuntimeError("Azure 403：额度用尽或区域与该 Key 不匹配")
        if r.status_code == 429:
            raise RuntimeError("Azure 429：请求太频繁，稍后再试")
        r.raise_for_status()
        data = r.json()
        return [d["translations"][0]["text"] for d in data]


def _split_chunks(items, max_chars, max_items):
    """按字符数和条数切块，保持原下标。"""
    out, cur, size = [], [], 0
    for i, t in enumerate(items):
        if cur and (len(cur) >= max_items or size + len(t) > max_chars):
            out.append({"idx": [x[0] for x in cur], "items": [x[1] for x in cur]})
            cur, size = [], 0
        cur.append((i, t))
        size += len(t)
    if cur:
        out.append({"idx": [x[0] for x in cur], "items": [x[1] for x in cur]})
    return out


def _lang_name(tag):
    return {"zh-Hans": "简体中文", "en": "英语", "ja": "日语", "ko": "韩语",
            "fr": "法语", "de": "德语", "ru": "俄语", "es": "西班牙语"}.get(tag, tag)


class Translator:
    """带缓存、并发、失败降级的翻译调度器。"""

    def __init__(self, engine="bing", llm_conf=None, max_workers=6):
        self._pool = ThreadPoolExecutor(max_workers=max_workers)
        self._cache = {}
        self._lock = threading.Lock()
        self.engine_name = engine
        self.engine = self._build(engine, llm_conf or {})
        self.last_error = ""
        self._pending_indices = []

    def _build(self, name, conf):
        conf = conf or {}
        if name == "llm":
            llm = conf.get("llm", conf)
            return LlmEngine(llm.get("base_url", ""), llm.get("api_key", ""), llm.get("model", ""))
        if name == "local":
            lc = conf.get("local", {}) if "local" in conf else conf
            return LlmEngine(lc.get("base_url", "http://127.0.0.1:18080/v1"), "",
                             lc.get("model", "local"), timeout=180)
        if name == "baidu_llm":
            bl = conf.get("baidu_llm", conf)
            return BaiduLlmEngine(bl.get("appid", ""), bl.get("api_key", ""), bl.get("secret", ""))
        if name == "baidu":
            bd = conf.get("baidu", conf)
            return BaiduEngine(bd.get("appid", ""), bd.get("key", ""))
        if name == "azure":
            az = conf.get("azure", conf)
            return AzureEngine(az.get("key", ""), az.get("region", ""))
        if name == "mymemory":
            return MyMemoryEngine()
        return BingEngine()

    def reconfigure(self, name, llm_conf):
        self.engine_name = name
        self.engine = self._build(name, llm_conf or {})
        with self._lock:
            self._cache.clear()

    def translate_batch(self, texts, src, dst, limit=None):
        """返回与 texts 等长的译文列表；失败位置为 None。

        注意：不按条数丢行。行数多时由各引擎按字符数分块发多个请求，
        保证整屏每一行都会翻到。limit 仅用于调试时主动截断。
        """
        texts = list(texts)
        if limit:
            texts = texts[:limit]
        results = [None] * len(texts)
        todo = []
        for i, t in enumerate(texts):
            key = (src, dst, t)
            with self._lock:
                hit = self._cache.get(key)
            if hit is not None:
                results[i] = hit
            else:
                todo.append(i)

        if not todo:
            return results

        try:
            if isinstance(self.engine, (AzureEngine, BaiduEngine, BaiduLlmEngine)):
                self._batch_engine(results, todo, texts, src, dst)
            elif isinstance(self.engine, LlmEngine):
                for chunk in _split_chunks([texts[i] for i in todo], 1200, 18):
                    outs = self.engine.translate_batch(chunk["items"], src, dst)
                    if len(outs) != len(chunk["items"]):
                        raise RuntimeError("大模型返回条数与请求不一致")
                    for i, out in zip(chunk["idx"], outs):
                        self._store(results, i, texts[i], src, dst, out)
            else:
                # 多个短句用 “ ||| ” 拼成一条请求，必应会原样保留分隔符，一次拿回多行译文
                self._pending_indices = todo
                for chunk in self._chunks([texts[i] for i in todo], 1500, 30):
                    outs = self._translate_joined(chunk, src, dst)
                    for j, i in enumerate(self._chunk_indices):
                        self._store(results, i, texts[i], src, dst, outs[j])
        except Exception as e:  # noqa: BLE001
            self.last_error = repr(e)
            if isinstance(self.engine, BingEngine):
                try:
                    self.engine = MyMemoryEngine()
                    self.engine_name = "mymemory"
                except Exception:
                    pass

        with self._lock:
            if len(self._cache) > 4000:
                for k in list(self._cache)[:2000]:
                    self._cache.pop(k, None)
        return results

    def _batch_engine(self, results, todo, texts, src, dst):
        for chunk in _split_chunks([texts[i] for i in todo], 4000, 40):
            outs = self.engine.translate_batch(chunk["items"], src, dst)
            if len(outs) != len(chunk["items"]):
                raise RuntimeError("接口返回条数与请求不一致")
            for i, out in zip(chunk["idx"], outs):
                self._store(results, i, texts[i], src, dst, out)

    def _store(self, results, idx, src_text, src, dst, out):
        if out:
            results[idx] = out
            with self._lock:
                self._cache[(src, dst, src_text)] = out

    _chunk_indices = []

    def _chunks(self, items, max_chars, max_items):
        """按字符数与条数切块，同时记下每块对应的原始下标。"""
        idxs = self._pending_indices
        start = 0
        while start < len(items):
            end, size = start, 0
            while end < len(items) and (end - start) < max_items:
                size += len(items[end]) + 5
                if size > max_chars and end > start:
                    break
                end += 1
            self._chunk_indices = idxs[start:end]
            yield items[start:end]
            start = end

    def _translate_joined(self, chunk, src, dst):
        if len(chunk) == 1 or any(SEP.strip() in t for t in chunk):
            return [self._safe_one(t, src, dst) for t in chunk]
        joined = SEP.join(chunk)
        try:
            out = self.engine._one(joined, src, dst)
            parts = [p.strip() for p in out.split(SEP.strip())]
            if len(parts) == len(chunk):
                return parts
        except Exception as e:  # noqa: BLE001
            self.last_error = repr(e)
        return [self._safe_one(t, src, dst) for t in chunk]

    def _safe_one(self, text, src, dst):
        for _ in range(2):
            try:
                return self.engine._one(text, src, dst)
            except Exception as e:  # noqa: BLE001
                self.last_error = repr(e)
        return None

    def warmup(self):
        """提前取一次必应 token，避免首帧多等 1s。"""
        def _go():
            try:
                eng = self.engine
                if isinstance(eng, BingEngine):
                    eng._refresh()
                elif hasattr(eng, "preconnect"):
                    eng.preconnect()
            except Exception:
                pass
        threading.Thread(target=_go, daemon=True).start()

    def close(self):
        self._pool.shutdown(wait=False)
