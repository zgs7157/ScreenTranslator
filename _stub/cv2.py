# -*- coding: utf-8 -*-
"""cv2 占位模块（打包用）。

windows_capture 在 __init__ 里硬 import cv2，但只在自己的 Frame.save_as_image()
里用 cv2.imwrite。本项目从不调用那个函数，所以打包时用这个占位模块替换真正的
OpenCV，可以把 145 MB（cv2 + numpy.libs 等）压掉。真调用到会明确报错。
"""

__version__ = "0.0-stub"
version = __version__


def _off(*args, **kwargs):
    raise RuntimeError("这是打包版里的 cv2 占位模块，未内置 OpenCV。")


imwrite = _off
imread = _off
imencode = _off
imshow = _off
resize = _off
cvtColor = _off


class Mat:
    pass


class VideoCapture:
    def __init__(self, *args, **kwargs):
        _off()
