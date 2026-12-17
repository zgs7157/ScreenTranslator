# -*- coding: utf-8 -*-
"""窗口枚举与窗口画面采集（Windows Graphics Capture）。"""
import ctypes
import os
import threading
from ctypes import wintypes

user32 = ctypes.windll.user32
dwmapi = ctypes.windll.dwmapi
kernel32 = ctypes.windll.kernel32

DWMWA_EXTENDED_FRAME_BOUNDS = 9
PROCESS_QUERY_LIMITED_INFORMATION = 0x1000

_EnumWindowsProc = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)


def enable_dpi_awareness():
    try:
        user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))  # PER_MONITOR_AWARE_V2
    except Exception:
        try:
            ctypes.windll.shcore.SetProcessDpiAwareness(2)
        except Exception:
            pass


def frame_bounds(hwnd):
    """窗口在屏幕上的可见矩形（不含 Win10 的 8px 不可见边框）。"""
    r = wintypes.RECT()
    hr = dwmapi.DwmGetWindowAttribute(wintypes.HWND(hwnd), DWMWA_EXTENDED_FRAME_BOUNDS,
                                      ctypes.byref(r), ctypes.sizeof(r))
    if hr != 0:
        r = wintypes.RECT()
        user32.GetWindowRect(hwnd, ctypes.byref(r))
    return int(r.left), int(r.top), int(r.right - r.left), int(r.bottom - r.top)


def window_title(hwnd):
    n = user32.GetWindowTextLengthW(hwnd)
    if n <= 0:
        return ""
    buf = ctypes.create_unicode_buffer(n + 1)
    user32.GetWindowTextW(hwnd, buf, n + 1)
    return buf.value


def window_exe(hwnd):
    pid = wintypes.DWORD()
    user32.GetWindowThreadProcessId(wintypes.HWND(hwnd), ctypes.byref(pid))
    if not pid.value:
        return ""
    h = kernel32.OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, pid.value)
    if not h:
        return ""
    try:
        size = wintypes.DWORD(1024)
        buf = ctypes.create_unicode_buffer(size.value)
        if kernel32.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(size)):
            return os.path.basename(buf.value)
    finally:
        kernel32.CloseHandle(h)
    return ""


class WinInfo:
    __slots__ = ("title", "hwnd", "exe", "rect")

    def __init__(self, title, hwnd, exe, rect):
        self.title, self.hwnd, self.exe, self.rect = title, hwnd, exe, rect

    @property
    def label(self):
        t = self.title if len(self.title) <= 46 else self.title[:44] + "…"
        return f"{t}  [{self.exe}]" if self.exe else t

    def same_window(self):
        return self.hwnd and user32.IsWindow(self.hwnd) and window_title(self.hwnd) == self.title


def list_windows(exclude_pids=(), min_size=(80, 60)):
    out, own = [], os.getpid()

    def cb(hwnd, _):
        if not user32.IsWindowVisible(hwnd):
            return True
        if user32.GetWindow(hwnd, 4) and user32.GetWindow(hwnd, 4) != 0:  # GW_OWNER
            return True
        title = window_title(hwnd)
        if not title:
            return True
        pid = wintypes.DWORD()
        user32.GetWindowThreadProcessId(wintypes.HWND(hwnd), ctypes.byref(pid))
        if pid.value == own:
            return True
        x, y, w, h = frame_bounds(hwnd)
        if w < min_size[0] or h < min_size[1]:
            return True
        out.append(WinInfo(title, int(hwnd), window_exe(hwnd), (x, y, w, h)))
        return True

    user32.EnumWindows(_EnumWindowsProc(cb), 0)
    out.sort(key=lambda w: (w.exe.lower(), w.title.lower()))
    return out


class WindowGrabber:
    """持续接收目标窗口帧，按需取出最新一帧（不堆积）。"""

    def __init__(self):
        self._lock = threading.Lock()
        self._latest = None
        self._want = False
        self._has = threading.Event()
        self._ctrl = None
        self.closed = threading.Event()
        self.error = ""

    def start(self, hwnd):
        from windows_capture import WindowsCapture

        # 注意：Win10 不支持 draw_border / minimum_update_interval 这些 Win11 才有的选项，
        # 传 None 即“不设置”；帧率靠回调里按需取帧来节流。
        cap = WindowsCapture(cursor_capture=False, draw_border=None, window_hwnd=int(hwnd))

        @cap.event
        def on_frame_arrived(frame, control):
            with self._lock:
                if not self._want:
                    return
                try:
                    self._latest = (frame.frame_buffer.copy(), int(frame.width), int(frame.height))
                except Exception as e:  # noqa: BLE001
                    self.error = repr(e)
                    return
                self._want = False
            self._has.set()

        @cap.event
        def on_closed():
            self.closed.set()

        self._ctrl = cap.start_free_threaded()

    def grab(self, timeout=1.5):
        with self._lock:
            self._want = True
        if not self._has.wait(timeout):
            return None
        self._has.clear()
        with self._lock:
            frame, self._latest = self._latest, None
        return frame

    def stop(self):
        try:
            if self._ctrl:
                self._ctrl.stop()
        except Exception:
            pass
        self._ctrl = None
