# -*- coding: utf-8 -*-
"""字幕/覆盖层：透明、置顶、点击穿透。"""
from PySide6.QtCore import QRectF, Qt
from PySide6.QtGui import QColor, QFont, QFontMetricsF, QPainter, QPen
from PySide6.QtWidgets import QWidget

FONT_FAMILIES = ["Microsoft YaHei UI", "Microsoft YaHei", "Segoe UI"]


class OverlayWindow(QWidget):
    def __init__(self):
        super().__init__(None, Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint |
                         Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus)
        self.setAttribute(Qt.WA_TranslucentBackground, True)
        self.setAttribute(Qt.WA_ShowWithoutActivating, True)
        self.setAttribute(Qt.WA_TransparentForMouseEvents, True)
        self.setFocusPolicy(Qt.NoFocus)
        self.setWindowTitle("ScreenTranslatorOverlay")

        self._items = []          # [{text, x, y, w, h}]
        self._mode = "inplace"    # inplace | subtitle
        self._opacity = 0.93
        self._font_scale = 1.0
        self._subtitle_lines = []

    # ---------- 外部接口 ----------
    def set_mode(self, mode):
        self._mode = mode
        self.update()

    def set_opacity(self, v):
        self._opacity = max(0.15, min(1.0, float(v)))
        self.update()

    def set_font_scale(self, v):
        self._font_scale = max(0.5, min(2.2, float(v)))
        self.update()

    def set_items(self, items):
        self._items = items or []
        self.update()

    def set_subtitle(self, lines):
        self._subtitle_lines = lines or []
        self.update()

    # ---------- 绘制 ----------
    def paintEvent(self, _ev):
        if not self._items and not self._subtitle_lines:
            return
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing, True)
        p.setRenderHint(QPainter.TextAntialiasing, True)
        dpr = self.devicePixelRatioF() or 1.0
        if dpr != 1.0:
            p.scale(1.0 / dpr, 1.0 / dpr)  # 以后按物理像素坐标绘制

        if self._mode == "subtitle":
            self._paint_subtitle(p)
        else:
            self._paint_inplace(p)
        p.end()

    def _paint_inplace(self, p):
        W = self.width() * (self.devicePixelRatioF() or 1.0)
        for it in self._items:
            text = it["text"]
            if not text:
                continue
            x, y, w, h = it["x"], it["y"], it["w"], it["h"]
            pad_x, pad_y = 3, 1
            font, tw = self._fit_font(text, max(w, 24) - 2 * pad_x, max(h, 10) * 0.94)
            bw = min(max(w, tw + 2 * pad_x), W - x)
            bh = max(h, QFontMetricsF(font).height())
            rect = QRectF(x - pad_x, y - pad_y, bw + pad_x, bh + pad_y)
            p.setPen(Qt.NoPen)
            p.setBrush(QColor(10, 12, 16, int(255 * self._opacity)))
            p.drawRoundedRect(rect, 4, 4)
            p.setFont(font)
            p.setPen(QPen(QColor(236, 245, 255, 255)))
            p.drawText(rect.adjusted(pad_x, 0, -2, 0), Qt.AlignLeft | Qt.AlignVCenter, text)

    def _paint_subtitle(self, p):
        if not self._subtitle_lines:
            return
        dpr = self.devicePixelRatioF() or 1.0
        W = self.width() * dpr
        H = self.height() * dpr
        lines = self._subtitle_lines[-3:]
        font = QFont(FONT_FAMILIES[0])
        size = max(14, int(H * 0.030 * self._font_scale))
        font.setPixelSize(size)
        font.setBold(True)
        fm = QFontMetricsF(font)
        line_h = fm.height() * 1.18
        box_h = line_h * len(lines) + 18
        rect = QRectF(0, H - box_h - 8, W, box_h)
        p.setPen(Qt.NoPen)
        p.setBrush(QColor(8, 10, 14, int(255 * min(0.95, self._opacity + 0.05))))
        p.drawRoundedRect(rect, 8, 8)
        p.setFont(font)
        p.setPen(QPen(QColor(240, 248, 255)))
        y = rect.top() + 9
        for ln in lines:
            p.drawText(QRectF(16, y, W - 32, line_h), Qt.AlignLeft | Qt.AlignVCenter,
                       fm.elidedText(ln, Qt.ElideRight, W - 32))
            y += line_h

    def _fit_font(self, text, max_w, max_h):
        """按框大小挑字号，返回 (font, 文本宽度)。"""
        size = max(8, int(max_h * 0.74 * self._font_scale))
        for _ in range(10):
            f = QFont(FONT_FAMILIES[0])
            f.setPixelSize(size)
            f.setBold(True)
            tw = QFontMetricsF(f).horizontalAdvance(text)
            if tw <= max_w or size <= 8:
                return f, tw
            size = max(8, int(size * max_w / max(tw, 1) * 0.98))
        f = QFont(FONT_FAMILIES[0])
        f.setPixelSize(8)
        return f, QFontMetricsF(f).horizontalAdvance(text)
