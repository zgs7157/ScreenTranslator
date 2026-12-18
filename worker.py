# -*- coding: utf-8 -*-
"""采集 → OCR → 翻译 → 输出，跑在独立线程。

两段式上屏：已经翻过的句子立刻盖上去（≈250 ms），新句子在联网翻译回来后再补上，
这样滚动/切屏时不会整屏干等网络。
"""
import re
import threading
import time

from PySide6.QtCore import QObject, Signal

import capture as cap_mod

CJK_RE = re.compile(r"[\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff\uac00-\ud7af]")
LATIN_RE = re.compile(r"[A-Za-z]")


def _has_cjk(s):
    return bool(CJK_RE.search(s))


def _alnum_count(s):
    return sum(ch.isalnum() for ch in s)


class Pipeline(QObject):
    frame_ready = Signal(object)   # {"bounds","items","subtitle","stats"}
    notice = Signal(str)

    def __init__(self, cfg, translator):
        super().__init__()
        self.cfg = cfg
        self.translator = translator
        self._stop = threading.Event()
        self._thread = None
        self._grabber = None
        self._mem = {}
        self._last_sig = None
        self._lang_mode = "both"   # both / en / zh
        self._probe_left = 0
        self._epoch = 0

    # ---------- 生命周期 ----------
    def start(self, hwnd):
        self._epoch += 1
        self._stop.clear()
        self._mem.clear()
        self._last_sig = None
        self._lang_mode = "both"
        self._probe_left = 0
        self._thread = threading.Thread(target=self._run, args=(int(hwnd), self._epoch),
                                        name="st-pipeline", daemon=True)
        self._thread.start()

    def stop(self):
        self._epoch += 1      # 让在飞的老线程失效，防止停止后又把浮层画回来
        self._stop.set()
        if self._grabber:
            self._grabber.stop()
        if self._thread:
            self._thread.join(timeout=1.0)
        self._thread = None

    @property
    def running(self):
        return bool(self._thread and self._thread.is_alive() and not self._stop.is_set())

    # ---------- 主循环 ----------
    def _run(self, hwnd, my_epoch):
        from ocr import OcrService

        cfg = self.cfg
        ocr = OcrService()
        grabber = cap_mod.WindowGrabber()
        self._grabber = grabber
        try:
            grabber.start(hwnd)
        except Exception as e:  # noqa: BLE001
            self.notice.emit(f"启动采集失败：{e}")
            return

        want_langs = OcrService.LANGS.get(cfg.get("src_lang", "auto"), ("en-US",))
        self.translator.warmup()
        self.notice.emit("已开始：正在识别画面")
        last_ok = time.time()

        while not self._stale(my_epoch):
            t0 = time.time()
            if grabber.closed.is_set():
                self.notice.emit("目标窗口已关闭，已停止")
                break
            got = grabber.grab(timeout=1.5)
            if got is None:
                if time.time() - last_ok > 6:
                    self.notice.emit("没有拿到画面（窗口可能已最小化或已关闭）")
                    last_ok = time.time()
                continue
            last_ok = time.time()
            buf, w, h = got

            bounds = cap_mod.frame_bounds(hwnd)
            if abs(bounds[2] - w) > 2 or abs(bounds[3] - h) > 2:
                # 窗口正在缩放/移动，这一帧坐标对不上，丢掉重抓，避免浮层错位
                continue

            langs = self._pick_langs(want_langs)
            try:
                res = ocr.recognize_many(buf.tobytes(), w, h, langs)
            except Exception as e:  # noqa: BLE001
                self.notice.emit(f"识别失败：{e}")
                time.sleep(0.4)
                continue
            if self._stale(my_epoch):
                break

            lines = self._merge(res, langs)
            self._maybe_update_lang_mode(lines, want_langs)

            dst = cfg.get("dst_lang", "zh-Hans")
            if cfg.get("edge_trim", True):
                top, bottom = int(h * 0.075), int(h * 0.95)
            else:
                top, bottom = 0, h
            picked = [ln for ln in lines if top <= ln[2] <= bottom and self._keep(ln[0], dst)]
            picked.sort(key=lambda ln: (ln[2], ln[1]))
            texts = []
            seen = set()
            for ln in picked:
                if ln[0] not in seen:
                    seen.add(ln[0])
                    texts.append(ln[0])

            # 阶段 A：已经翻过的句子先上屏
            if any(t in self._mem for t in texts):
                self._emit(bounds, picked, w, h, len(lines), my_epoch)

            need = [t for t in texts if t not in self._mem]
            src_key = cfg.get("src_lang_key", "auto")
            # 分批递进上屏：批量引擎每 12 行一批，必应这类先翻顶部 3 行
            # 行数不再设硬上限，整屏每一行都会被翻到
            if getattr(self.translator.engine, "supports_native_batch", False):
                groups = [need[i:i + 12] for i in range(0, len(need), 12)]
            else:
                groups = [need[:3]] + [need[i:i + 12] for i in range(3, len(need), 12)]
            for group in groups:
                if not group or self._stale(my_epoch):
                    break
                for t, o in zip(group, self.translator.translate_batch(group, src_key, dst)):
                    if o:
                        self._mem[t] = o
                if not self._stale(my_epoch):
                    self._emit(bounds, picked, w, h, len(lines), my_epoch)
            if self._stale(my_epoch):
                break
            self._emit(bounds, picked, w, h, len(lines), my_epoch)
            if len(self._mem) > 3000:
                self._mem.clear()

            cost = (time.time() - t0) * 1000
            self._stop.wait(max(0.05, (cfg.get("interval_ms", 700) - cost) / 1000.0))

        try:
            grabber.stop()
        except Exception:
            pass
        ocr.close()
        if not self._stale(my_epoch):
            self.notice.emit("已停止")

    # ---------- OCR 语言选择 ----------
    def _pick_langs(self, want):
        if len(want) < 2:
            return want
        if self._lang_mode == "en":
            return ("en-US",)
        if self._lang_mode == "zh":
            return ("zh-Hans-CN",)
        return want

    def _maybe_update_lang_mode(self, lines, want):
        if len(want) < 2 or self._probe_left > 0:
            if self._probe_left > 0:
                self._probe_left -= 1
            return
        total = len(lines) or 1
        cjk = sum(1 for ln in lines if _has_cjk(ln[0]))
        share = cjk / total
        new_mode = "zh" if share > 0.6 else ("en" if share < 0.15 else "both")
        if new_mode != self._lang_mode:
            self._lang_mode = new_mode
        self._probe_left = 15 if new_mode != "both" else 8

    def _merge(self, res, langs):
        out = []
        if len(langs) > 1:
            for lang in langs:
                for ln in res.get(lang, []):
                    if lang.startswith("zh"):
                        if _has_cjk(ln[0]):
                            out.append(ln)
                    elif not _has_cjk(ln[0]):
                        out.append(ln)
        else:
            out = list(res.get(langs[0], []))
        return out

    def _keep(self, text, dst):
        t = text.strip()
        if len(t) < 2 or _alnum_count(t) < 2:
            return False
        if not (_has_cjk(t) or LATIN_RE.search(t)):
            return False
        has_cjk, has_latin = _has_cjk(t), bool(LATIN_RE.search(t))
        if dst.startswith("zh") and has_cjk and not has_latin:
            return False
        if dst == "en" and has_latin and not has_cjk:
            return False
        return True

    def _build_items(self, picked):
        items, subtitle = [], []
        for text, x, y, lw, lh in picked:
            tr = self._mem.get(text)
            if not tr or tr.strip().lower() == text.strip().lower():
                continue
            items.append({"text": tr, "x": x, "y": y, "w": lw, "h": lh})
            subtitle.append(tr)
        return items, subtitle[-3:]

    def _stale(self, my_epoch):
        return self._stop.is_set() or self._epoch != my_epoch

    def _emit(self, bounds, picked, w, h, ocr_lines, my_epoch):
        if self._stale(my_epoch):
            return
        items, subtitle = self._build_items(picked)
        err = getattr(self.translator, "last_error", "") or ""
        sig = (bounds, tuple((i["text"], i["x"], i["y"]) for i in items), err if not items else "")
        if sig == self._last_sig:
            return
        self._last_sig = sig
        self.frame_ready.emit({"bounds": bounds, "items": items, "subtitle": subtitle,
                               "stats": {"ocr_lines": ocr_lines, "items": len(items), "err": err}})
