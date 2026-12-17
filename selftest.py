# -*- coding: utf-8 -*-
"""诊断：不开界面，跑一遍 抓帧 -> 离线OCR -> 翻译，看每一步是否正常。"""
import time

import capture as cap_mod

cap_mod.enable_dpi_awareness()


def main():
    wins = cap_mod.list_windows()
    if not wins:
        print("没有可抓取的窗口")
        return
    print("可见窗口：")
    for i, w in enumerate(wins):
        print(f"  {i:2d} {w.label}  {w.rect}")
    w = wins[0]
    print(f"\n拿第一个窗口做测试：{w.label}")

    g = cap_mod.WindowGrabber()
    g.start(w.hwnd)
    got = g.grab(timeout=3)
    if not got:
        print("抓帧失败（窗口可能最小化）")
        return
    buf, fw, fh = got
    print("抓帧成功：", fw, "x", fh)

    from ocr import OcrService

    svc = OcrService()
    print("可用 OCR 语言：", svc.available_languages())
    t0 = time.time()
    res = svc.recognize_many(buf.tobytes(), fw, fh, ("en-US", "zh-Hans-CN"))
    print(f"OCR 耗时 {round((time.time() - t0) * 1000)} ms")
    lines = [ln for arr in res.values() if isinstance(arr, list) for ln in arr]
    lines.sort(key=lambda x: (x[2], x[1]))
    for ln in lines[:8]:
        print("   ", ln)

    from translate import Translator

    tr = Translator("bing")
    texts = [ln[0] for ln in lines if len(ln[0]) > 6][:4]
    if texts:
        t0 = time.time()
        outs = tr.translate_batch(texts, "auto", "zh-Hans")
        print(f"翻译耗时 {round((time.time() - t0) * 1000)} ms")
        for a, b in zip(texts, outs):
            print("   ", a[:40], "=>", b)
    g.stop()
    svc.close()
    print("\n如果三步都正常，说明管线可用。")


if __name__ == "__main__":
    main()
