# -*- coding: utf-8 -*-
"""Windows 自带离线 OCR（Windows.Media.Ocr），在独立线程的事件循环里跑。"""
import asyncio
import threading

_ENGINE_CACHE = {}


class OcrService:
    LANGS = {"auto": ("en-US", "zh-Hans-CN"), "en": ("en-US",), "zh": ("zh-Hans-CN",),
             "ja": ("ja",), "ko": ("ko",)}

    def __init__(self):
        self._loop = asyncio.new_event_loop()
        self._thread = threading.Thread(target=self._run, name="ocr-loop", daemon=True)
        self._thread.start()

    def _run(self):
        asyncio.set_event_loop(self._loop)
        self._loop.run_forever()

    def close(self):
        try:
            self._loop.call_soon_threadsafe(self._loop.stop)
        except Exception:
            pass

    # ---------- 对外 ----------
    def available_languages(self):
        return [l.language_tag for l in _import()[0].available_recognizer_languages]

    def recognize(self, raw_bgra, width, height, lang_tag, timeout=15):
        fut = asyncio.run_coroutine_threadsafe(
            _recognize(raw_bgra, width, height, lang_tag), self._loop)
        return fut.result(timeout)

    def recognize_many(self, raw_bgra, width, height, lang_tags):
        """一次送图，多语言识别，返回 {lang: [line...]}。"""
        out = {}
        for tag in lang_tags:
            try:
                out[tag] = self.recognize(raw_bgra, width, height, tag)
            except Exception as e:  # noqa: BLE001
                out[tag] = []
                out.setdefault("_errors", {})[tag] = repr(e)
        return out


def _import():
    from winrt.windows.media.ocr import OcrEngine
    return (OcrEngine,)


def _engine(lang_tag):
    from winrt.windows.globalization import Language
    from winrt.windows.media.ocr import OcrEngine

    if lang_tag in _ENGINE_CACHE:
        return _ENGINE_CACHE[lang_tag]
    eng = None
    try:
        eng = OcrEngine.try_create_from_language(Language(lang_tag))
    except Exception:
        eng = None
    if eng is None:
        eng = OcrEngine.try_create_from_user_profile_languages()
    _ENGINE_CACHE[lang_tag] = eng
    return eng


async def _recognize(raw_bgra, width, height, lang_tag):
    from winrt.windows.graphics.imaging import BitmapAlphaMode, BitmapPixelFormat, SoftwareBitmap
    from winrt.windows.storage.streams import DataWriter

    writer = DataWriter()
    writer.write_bytes(raw_bgra)
    buf = writer.detach_buffer()
    bmp = SoftwareBitmap.create_copy_from_buffer(buf, BitmapPixelFormat.BGRA8, int(width), int(height))
    bmp = SoftwareBitmap.convert(bmp, BitmapPixelFormat.BGRA8, BitmapAlphaMode.IGNORE)

    eng = _engine(lang_tag)
    result = await eng.recognize_async(bmp)
    lines = []
    for ln in result.lines:
        words = ln.words
        if not words:
            continue
        x0 = min(w.bounding_rect.x for w in words)
        y0 = min(w.bounding_rect.y for w in words)
        x1 = max(w.bounding_rect.x + w.bounding_rect.width for w in words)
        y1 = max(w.bounding_rect.y + w.bounding_rect.height for w in words)
        text = ln.text.strip()
        if text:
            lines.append((text, int(x0), int(y0), int(x1 - x0), int(y1 - y0)))
    return lines
