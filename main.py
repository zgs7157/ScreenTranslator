# -*- coding: utf-8 -*-
"""ScreenTranslator —— 指定应用窗口的实时画面翻译（离线 OCR + 在线翻译 + 浮层覆盖）。"""
import json
import os
import sys

# 打包版里 cv2 是占位模块（见 _stub/cv2.py），要把 stub 目录放到最前面再导入依赖
if getattr(sys, "frozen", False):
    _stub_dir = os.path.join(getattr(sys, "_MEIPASS", os.path.dirname(sys.executable)), "stub")
    if os.path.isdir(_stub_dir) and _stub_dir not in sys.path:
        sys.path.insert(0, _stub_dir)

import capture as cap_mod

cap_mod.enable_dpi_awareness()

from PySide6.QtCore import QPoint, QRect, Qt, QTimer  # noqa: E402
from PySide6.QtGui import QAction, QColor, QFont, QGuiApplication, QIcon, QPainter, QPixmap  # noqa: E402
from PySide6.QtWidgets import (QApplication, QCheckBox, QComboBox, QDialog, QDialogButtonBox,  # noqa: E402
                               QFormLayout, QGridLayout, QGroupBox, QHBoxLayout, QLabel,
                               QLineEdit, QMenu, QMessageBox, QPushButton, QSpinBox,
                               QSystemTrayIcon, QVBoxLayout, QWidget)

from overlay import OverlayWindow  # noqa: E402
from translate import Translator  # noqa: E402
from worker import Pipeline  # noqa: E402
from i18n import tr, set_lang  # noqa: E402


def _system_ui_lang():
    """系统界面语言：中文系统 → zh，其余 → en。"""
    try:
        import ctypes

        lid = ctypes.windll.kernel32.GetUserDefaultUILanguage() & 0x3FF
        return "zh" if lid == 0x04 else "en"
    except Exception:  # noqa: BLE001
        return "zh"


def _resolve_ui_lang(cfg):
    v = str(cfg.get("ui_lang", "auto") or "auto").lower()
    return _system_ui_lang() if v == "auto" else ("en" if v.startswith("en") else "zh")

def _app_dir():
    """打包成 exe 后（PyInstaller）配置要落在 exe 旁边，而不是临时解包目录。"""
    if getattr(sys, "frozen", False):
        return os.path.dirname(os.path.abspath(sys.executable))
    return os.path.dirname(os.path.abspath(__file__))


APP_DIR = _app_dir()
CFG_PATH = os.path.join(APP_DIR, "config.json")

DEFAULT_CFG = {
    "window_title": "",
    "window_exe": "",
    "src_lang": "auto",
    "src_lang_key": "auto",
    "dst_lang": "zh-Hans",
    "engine": "bing",
    "mode": "inplace",
    "interval_ms": 900,
    "font_scale": 1.0,
    "opacity": 0.93,
    "edge_trim": True,
    "ui_lang": "auto",
    "azure": {"key": "", "region": ""},
    "baidu": {"appid": "", "key": ""},
    "baidu_llm": {"appid": "", "api_key": "", "secret": ""},
    "local": {"base_url": "http://127.0.0.1:18080/v1", "model": "local"},
    "llm": {"base_url": "https://open.bigmodel.cn/api/paas/v4", "api_key": "",
            "model": "glm-4-flash"},
}

SRC_ITEMS = [("自动（中/英）", "auto"), ("英文", "en"), ("中文", "zh")]
DST_ITEMS = [("简体中文", "zh-Hans"), ("英语", "en"), ("日语", "ja"), ("韩语", "ko")]
ENGINE_ITEMS = [("百度大模型翻译（你已开通的 Key）", "baidu_llm"),
                ("百度翻译（100 万字符/月·快）", "baidu"),
                ("本地模型（CodeForge·离线免费）", "local"), ("Azure 翻译 F0（需信用卡·最快）", "azure"),
                ("必应翻译（免费·慢 1s）", "bing"), ("MyMemory（免费备用）", "mymemory"),
                ("大模型（自填 API）", "llm")]
MODE_ITEMS = [("就地覆盖原文", "inplace"), ("底部字幕条", "subtitle")]


def load_cfg():
    cfg = json.loads(json.dumps(DEFAULT_CFG))
    try:
        with open(CFG_PATH, "r", encoding="utf-8") as f:
            cfg.update(json.load(f) or {})
    except Exception:
        pass
    return cfg


def save_cfg(cfg):
    try:
        with open(CFG_PATH, "w", encoding="utf-8") as f:
            json.dump(cfg, f, ensure_ascii=False, indent=2)
    except Exception:
        pass


def _host_port(url):
    try:
        rest = url.split("://", 1)[-1].split("/", 1)[0]
        if ":" in rest:
            h, p = rest.rsplit(":", 1)
            return h, int(p)
        return rest, 443 if url.startswith("https") else 80
    except Exception:
        return "127.0.0.1", 18080


def _port_open(host, port, timeout=0.5):
    import socket

    try:
        with socket.create_connection((host, port), timeout):
            return True
    except Exception:
        return False


def make_icon():
    pm = QPixmap(64, 64)
    pm.fill(Qt.transparent)
    p = QPainter(pm)
    p.setRenderHint(QPainter.Antialiasing)
    p.setBrush(QColor(32, 160, 200))
    p.setPen(Qt.NoPen)
    p.drawRoundedRect(2, 2, 60, 60, 14, 14)
    f = QFont("Microsoft YaHei UI")
    f.setPixelSize(38)
    f.setBold(True)
    p.setFont(f)
    p.setPen(QColor(255, 255, 255))
    p.drawText(pm.rect(), Qt.AlignCenter, "译")
    p.end()
    return QIcon(pm)


class ApiDialog(QDialog):
    """Azure 与大模型两套接口的填写窗口，可现场测试 Azure Key。"""

    def __init__(self, azure_conf, llm_conf, baidu_conf=None, parent=None,
                 baidu_llm_conf=None):
        super().__init__(parent)
        self.setWindowTitle(tr("接口设置"))
        self.setMinimumWidth(520)
        root = QVBoxLayout(self)
        baidu_conf = baidu_conf or {}

        bd = QGroupBox(tr("百度翻译开放平台（推荐·无需信用卡）"))
        f0 = QFormLayout(bd)
        self.bd_appid = QLineEdit(baidu_conf.get("appid", ""))
        self.bd_appid.setPlaceholderText(tr("fanyi-api.baidu.com 控制台里的 APP ID"))
        self.bd_key = QLineEdit(baidu_conf.get("key", ""))
        self.bd_key.setEchoMode(QLineEdit.Password)
        self.bd_key.setPlaceholderText(tr("对应的密钥"))
        f0.addRow("AppID", self.bd_appid)
        f0.addRow(tr("密钥"), self.bd_key)
        row0 = QHBoxLayout()
        self.btn_bd = QPushButton(tr("测试百度"))
        self.btn_bd.clicked.connect(self.test_baidu)
        self.lbl_bd = QLabel("")
        self.lbl_bd.setWordWrap(True)
        row0.addWidget(self.btn_bd)
        row0.addWidget(self.lbl_bd, 1)
        f0.addRow(row0)
        root.addWidget(bd)

        bl = QGroupBox(tr("百度大模型文本翻译（控制台 API Keys 里的 Key）"))
        fb = QFormLayout(bl)
        bl_conf = baidu_llm_conf or {}
        self.bl_appid = QLineEdit(bl_conf.get("appid", ""))
        self.bl_appid.setPlaceholderText(tr("开发者信息里的 APP ID（纯数字）"))
        self.bl_key = QLineEdit(bl_conf.get("api_key", ""))
        self.bl_key.setEchoMode(QLineEdit.Password)
        self.bl_key.setPlaceholderText(tr("API Keys 管理里创建的那串 Gd0… / sk-…"))
        self.bl_secret = QLineEdit(bl_conf.get("secret", ""))
        self.bl_secret.setEchoMode(QLineEdit.Password)
        self.bl_secret.setPlaceholderText(tr("可选：开发者信息里的密钥，签名过不去时再填"))
        fb.addRow("AppID", self.bl_appid)
        fb.addRow("API Key", self.bl_key)
        fb.addRow(tr("密钥（可选）"), self.bl_secret)
        rowb = QHBoxLayout()
        self.btn_bl = QPushButton(tr("测试百度大模型"))
        self.btn_bl.clicked.connect(self.test_baidu_llm)
        self.lbl_bl = QLabel("")
        self.lbl_bl.setWordWrap(True)
        rowb.addWidget(self.btn_bl)
        rowb.addWidget(self.lbl_bl, 1)
        fb.addRow(rowb)
        root.addWidget(bl)

        az = QGroupBox(tr("Azure Translator（F0 免费层·需信用卡验证）"))
        f1 = QFormLayout(az)
        self.az_key = QLineEdit(azure_conf.get("key", ""))
        self.az_key.setEchoMode(QLineEdit.Password)
        self.az_key.setPlaceholderText(tr("Azure 门户 → Translator 资源 → 密钥和终结点 → KEY 1"))
        self.az_region = QLineEdit(azure_conf.get("region", ""))
        self.az_region.setPlaceholderText(tr("例如 eastasia / global（资源的“位置/区域”）"))
        f1.addRow(tr("密钥 Key"), self.az_key)
        f1.addRow(tr("区域 Region"), self.az_region)
        row = QHBoxLayout()
        self.btn_test = QPushButton(tr("测试连接"))
        self.btn_test.clicked.connect(self.test_azure)
        self.lbl_test = QLabel("")
        self.lbl_test.setWordWrap(True)
        row.addWidget(self.btn_test)
        row.addWidget(self.lbl_test, 1)
        f1.addRow(row)
        root.addWidget(az)

        llm = QGroupBox(tr("大模型（OpenAI 兼容，可选）"))
        f2 = QFormLayout(llm)
        self.base = QLineEdit(llm_conf.get("base_url", ""))
        self.base.setPlaceholderText(tr("例如 https://open.bigmodel.cn/api/paas/v4 或 http://127.0.0.1:11434/v1"))
        self.key = QLineEdit(llm_conf.get("api_key", ""))
        self.key.setEchoMode(QLineEdit.Password)
        self.model = QLineEdit(llm_conf.get("model", ""))
        self.model.setPlaceholderText(tr("例如 glm-4-flash / deepseek-chat / qwen2.5:7b"))
        f2.addRow(tr("接口地址 base_url"), self.base)
        f2.addRow("API Key", self.key)
        f2.addRow(tr("模型名"), self.model)
        root.addWidget(llm)

        bb = QDialogButtonBox(QDialogButtonBox.Ok | QDialogButtonBox.Cancel)
        bb.accepted.connect(self.accept)
        bb.rejected.connect(self.reject)
        root.addWidget(bb)

    def test_azure(self):
        key = self.az_key.text().strip()
        if not key:
            self.lbl_test.setText(tr("先填 Key"))
            return
        self.btn_test.setEnabled(False)
        self.lbl_test.setText(tr("正在测试…"))
        QApplication.processEvents()
        try:
            from translate import AzureEngine

            eng = AzureEngine(key, self.az_region.text())
            out = eng.translate_batch(["The library stands at the edge of the harbor."], None, "zh-Hans")
            self.lbl_test.setStyleSheet("color:#1a7f37;")
            self.lbl_test.setText(tr("连接正常：") + out[0])
        except Exception as e:  # noqa: BLE001
            self.lbl_test.setStyleSheet("color:#c62828;")
            self.lbl_test.setText(str(e))
        finally:
            self.btn_test.setEnabled(True)

    def _run_test(self, btn, label, fn):
        btn.setEnabled(False)
        label.setStyleSheet("color:#555;")
        label.setText(tr("正在测试…"))
        QApplication.processEvents()
        try:
            out = fn()
            label.setStyleSheet("color:#1a7f37;")
            label.setText(tr("连接正常：") + out)
        except Exception as e:  # noqa: BLE001
            label.setStyleSheet("color:#c62828;")
            label.setText(str(e))
        finally:
            btn.setEnabled(True)

    def test_baidu(self):
        from translate import BaiduEngine

        eng = BaiduEngine(self.bd_appid.text(), self.bd_key.text())
        self._run_test(self.btn_bd, self.lbl_bd,
                       lambda: eng.translate_batch(["The library stands at the edge of the harbor."],
                                                   None, "zh-Hans")[0])

    def test_baidu_llm(self):
        from translate import BaiduLlmEngine

        eng = BaiduLlmEngine(self.bl_appid.text(), self.bl_key.text(), self.bl_secret.text())
        self._run_test(self.btn_bl, self.lbl_bl,
                       lambda: eng.translate_batch(["The library stands at the edge of the harbor."],
                                                   None, "zh-Hans")[0])

    def baidu_llm_value(self):
        return {"appid": self.bl_appid.text().strip(), "api_key": self.bl_key.text().strip(),
                "secret": self.bl_secret.text().strip()}

    def baidu_value(self):
        return {"appid": self.bd_appid.text().strip(), "key": self.bd_key.text().strip()}

    def azure_value(self):
        return {"key": self.az_key.text().strip(), "region": self.az_region.text().strip()}

    def llm_value(self):
        return {"base_url": self.base.text().strip(), "api_key": self.key.text().strip(),
                "model": self.model.text().strip()}


class ControlPanel(QWidget):
    def __init__(self, cfg):
        super().__init__()
        self.cfg = cfg
        self._i18n = []          # (控件, setter, 中文原文)
        self._last_stats = None
        self.setWindowTitle(tr("ScreenTranslator · 画面实时翻译"))
        self._reg(self, "ScreenTranslator · 画面实时翻译", "setWindowTitle")
        self.setWindowIcon(make_icon())
        self.setWindowFlag(Qt.WindowStaysOnTopHint, True)
        self.setMinimumWidth(430)

        self.overlay = OverlayWindow()
        self.translator = Translator(cfg.get("engine", "bing"), cfg)
        self.pipeline = Pipeline(cfg, self.translator)
        self.pipeline.frame_ready.connect(self.on_frame)
        self.pipeline.notice.connect(self.on_notice)

        root = QVBoxLayout(self)
        root.setContentsMargins(14, 12, 14, 12)
        root.setSpacing(10)

        # 界面语言 + 目标窗口
        win_box = QGroupBox(tr("目标窗口"))
        self._reg(win_box, "目标窗口", "setTitle")
        wl = QHBoxLayout(win_box)
        self.lang_combo = QComboBox()
        self.lang_combo.addItem("中文", "zh")
        self.lang_combo.addItem("English", "en")
        self.lang_combo.setFixedWidth(78)
        self.lang_combo.setToolTip("界面语言 / UI language")
        self.win_combo = QComboBox()
        self.win_combo.setMinimumWidth(220)
        self.btn_refresh = QPushButton(tr("刷新"))
        self._reg(self.btn_refresh, "刷新")
        self.btn_refresh.setFixedWidth(72)
        self.btn_refresh.clicked.connect(self.refresh_windows)
        wl.addWidget(self.lang_combo)
        wl.addWidget(self.win_combo, 1)
        wl.addWidget(self.btn_refresh)
        root.addWidget(win_box)

        # 语言与引擎
        self.box2 = QGroupBox(tr("识别与翻译"))
        self._reg(self.box2, "识别与翻译", "setTitle")
        g = QGridLayout(self.box2)
        self.src_combo = QComboBox()
        for label, val in SRC_ITEMS:
            self.src_combo.addItem(tr(label), val)
        self.dst_combo = QComboBox()
        for label, val in DST_ITEMS:
            self.dst_combo.addItem(tr(label), val)
        self.engine_combo = QComboBox()
        for label, val in ENGINE_ITEMS:
            self.engine_combo.addItem(tr(label), val)
        self.mode_combo = QComboBox()
        for label, val in MODE_ITEMS:
            self.mode_combo.addItem(tr(label), val)

        self.lab_src = QLabel(tr("画面语言"))
        self._reg(self.lab_src, "画面语言")
        self.lab_dst = QLabel(tr("翻译成"))
        self._reg(self.lab_dst, "翻译成")
        self.lab_engine = QLabel(tr("翻译引擎"))
        self._reg(self.lab_engine, "翻译引擎")
        self.lab_mode = QLabel(tr("显示方式"))
        self._reg(self.lab_mode, "显示方式")
        self.lab_interval = QLabel(tr("刷新间隔"))
        self._reg(self.lab_interval, "刷新间隔")
        self.lab_font = QLabel(tr("字号"))
        self._reg(self.lab_font, "字号")

        g.addWidget(self.lab_src, 0, 0)
        g.addWidget(self.src_combo, 0, 1)
        g.addWidget(self.lab_dst, 0, 2)
        g.addWidget(self.dst_combo, 0, 3)
        g.addWidget(self.lab_engine, 1, 0)
        g.addWidget(self.engine_combo, 1, 1, 1, 2)
        self.btn_llm = QPushButton(tr("设置…"))
        self._reg(self.btn_llm, "设置…")
        self.btn_llm.setFixedWidth(72)
        self.btn_llm.clicked.connect(self.edit_llm)
        g.addWidget(self.btn_llm, 1, 3)
        g.addWidget(self.lab_mode, 2, 0)
        g.addWidget(self.mode_combo, 2, 1)
        self.spin_interval = QSpinBox()
        self.spin_interval.setRange(300, 5000)
        self.spin_interval.setSingleStep(100)
        self.spin_interval.setSuffix(" ms")
        g.addWidget(self.lab_interval, 2, 2)
        g.addWidget(self.spin_interval, 2, 3)
        self.chk_trim = QCheckBox(tr("忽略标题栏 / 状态栏"))
        self._reg(self.chk_trim, "忽略标题栏 / 状态栏")
        g.addWidget(self.chk_trim, 3, 0, 1, 2)
        self.spin_font = QSpinBox()
        self.spin_font.setRange(70, 160)
        self.spin_font.setSingleStep(5)
        self.spin_font.setSuffix(" %")
        g.addWidget(self.lab_font, 3, 2)
        g.addWidget(self.spin_font, 3, 3)
        root.addWidget(self.box2)

        # 操作
        bar = QHBoxLayout()
        self.btn_start = QPushButton(tr("开始翻译"))
        self._reg(self.btn_start, "开始翻译")
        self.btn_start.setMinimumHeight(36)
        self.btn_start.setStyleSheet(
            "QPushButton{background:#1f8fd6;color:#fff;border:none;border-radius:8px;font-weight:600;}"
            "QPushButton:hover{background:#2aa2ea;}")
        self.btn_stop = QPushButton(tr("停止"))
        self._reg(self.btn_stop, "停止")
        self.btn_stop.setMinimumHeight(36)
        self.btn_stop.setEnabled(False)
        self.btn_start.clicked.connect(self.start)
        self.btn_stop.clicked.connect(self.stop)
        bar.addWidget(self.btn_start, 2)
        bar.addWidget(self.btn_stop, 1)
        root.addLayout(bar)

        self.status = QLabel(tr("就绪：选择要翻译的窗口后点“开始翻译”"))
        self.status.setWordWrap(True)
        self.status.setStyleSheet("color:#8a94a6;")
        root.addWidget(self.status)

        self.apply_cfg_to_ui()
        self.win_combo.currentIndexChanged.connect(self.on_window_changed)
        self.src_combo.currentIndexChanged.connect(self.on_setting_changed)
        self.dst_combo.currentIndexChanged.connect(self.on_setting_changed)
        self.engine_combo.currentIndexChanged.connect(self.on_setting_changed)
        self.mode_combo.currentIndexChanged.connect(self.on_setting_changed)
        self.spin_interval.valueChanged.connect(self.on_setting_changed)
        self.chk_trim.toggled.connect(self.on_setting_changed)
        self.spin_font.valueChanged.connect(self.on_setting_changed)
        self.lang_combo.currentIndexChanged.connect(self.on_lang_changed)

        self.translator.warmup()   # 提前取好必应 token，省掉点开始时那 1 秒
        self.tray = self._build_tray()
        self.refresh_windows()

    # ---------- 多语言 ----------
    def _reg(self, widget, zh, setter="setText"):
        self._i18n.append((widget, setter, zh))

    def retranslate(self):
        for w, setter, zh in self._i18n:
            getattr(w, setter)(tr(zh))
        for combo, items in ((self.src_combo, SRC_ITEMS), (self.dst_combo, DST_ITEMS),
                             (self.engine_combo, ENGINE_ITEMS), (self.mode_combo, MODE_ITEMS)):
            for i, (label, _v) in enumerate(items):
                combo.setItemText(i, tr(label))
        self._render_status()
        self._retranslate_tray()

    def _retranslate_tray(self):
        self.tray_menu.actions()[0].setText(tr("显示控制面板"))
        self.tray_menu.actions()[1].setText(tr("开始 / 停止"))
        self.tray_menu.actions()[-1].setText(tr("退出"))

    def on_lang_changed(self, _idx):
        lang = self.lang_combo.currentData()
        if lang not in ("zh", "en"):
            return
        self.cfg["ui_lang"] = lang
        set_lang(lang)
        self.retranslate()
        save_cfg(self.cfg)

    def _render_status(self):
        s = self._last_stats
        if self.pipeline.running and s:
            err = s.get("err") or ""
            if not s["items"] and err:
                self.status.setText(tr("识别 {a} 行 · 翻译失败：{b}").format(a=s["ocr_lines"], b=err[:120]))
            else:
                self.status.setText(tr("运行中 · 识别 {a} 行 · 已翻译 {b} 行").format(
                    a=s["ocr_lines"], b=s["items"]))
        elif self.pipeline.running:
            self.status.setText(tr("运行中…（浮层已开启，鼠标可以直接穿透它操作原窗口）"))
        elif getattr(self, "_stopped", False):
            self.status.setText(tr("已停止"))
        else:
            self.status.setText(tr("就绪：选择要翻译的窗口后点“开始翻译”"))

    # ---------- 托盘 ----------
    def _build_tray(self):
        tray = QSystemTrayIcon(make_icon(), self)
        tray.setToolTip("ScreenTranslator")
        menu = QMenu()
        self.tray_menu = menu
        act_show = QAction(tr("显示控制面板"), self)
        act_show.triggered.connect(self.show_panel)
        act_toggle = QAction(tr("开始 / 停止"), self)
        act_toggle.triggered.connect(self.toggle)
        act_quit = QAction(tr("退出"), self)
        act_quit.triggered.connect(self.quit_app)
        menu.addAction(act_show)
        menu.addAction(act_toggle)
        menu.addSeparator()
        menu.addAction(act_quit)
        tray.setContextMenu(menu)
        tray.activated.connect(lambda r: self.show_panel() if r == QSystemTrayIcon.Trigger else None)
        tray.show()
        return tray

    def show_panel(self):
        self.showNormal()
        self.raise_()
        self.activateWindow()

    def quit_app(self):
        self.stop()
        save_cfg(self.cfg)
        QApplication.quit()

    # ---------- 配置 ----------
    def apply_cfg_to_ui(self):
        self.spin_interval.setValue(int(self.cfg.get("interval_ms", 900)))
        for combo, key in ((self.src_combo, "src_lang"), (self.dst_combo, "dst_lang"),
                           (self.engine_combo, "engine"), (self.mode_combo, "mode")):
            idx = combo.findData(self.cfg.get(key))
            if idx >= 0:
                combo.setCurrentIndex(idx)
        self.overlay.set_mode(self.cfg.get("mode", "inplace"))
        self.overlay.set_opacity(self.cfg.get("opacity", 0.93))
        self.overlay.set_font_scale(self.cfg.get("font_scale", 1.0))
        self.chk_trim.setChecked(bool(self.cfg.get("edge_trim", True)))
        self.spin_font.setValue(int(round(float(self.cfg.get("font_scale", 1.0)) * 100)))
        li = self.lang_combo.findData(_resolve_ui_lang(self.cfg))
        self.lang_combo.blockSignals(True)
        self.lang_combo.setCurrentIndex(li if li >= 0 else 0)
        self.lang_combo.blockSignals(False)

    def on_window_changed(self, _idx):
        w = self.win_combo.currentData()
        if w:
            self.cfg["window_title"] = w.title
            self.cfg["window_exe"] = w.exe

    def on_setting_changed(self, *_):
        self.cfg["src_lang"] = self.src_combo.currentData()
        self.cfg["src_lang_key"] = "auto" if self.cfg["src_lang"] == "auto" else self.cfg["src_lang"]
        self.cfg["dst_lang"] = self.dst_combo.currentData()
        self.cfg["engine"] = self.engine_combo.currentData()
        self.cfg["mode"] = self.mode_combo.currentData()
        self.cfg["interval_ms"] = self.spin_interval.value()
        self.cfg["edge_trim"] = self.chk_trim.isChecked()
        self.cfg["font_scale"] = self.spin_font.value() / 100.0
        self.overlay.set_mode(self.cfg["mode"])
        self.overlay.set_font_scale(self.cfg["font_scale"])
        self.translator.warmup()
        self.translator.reconfigure(self.cfg["engine"], self.cfg)
        save_cfg(self.cfg)

    def edit_llm(self):
        dlg = ApiDialog(self.cfg.get("azure", {}), self.cfg.get("llm", {}),
                        self.cfg.get("baidu", {}), self,
                        self.cfg.get("baidu_llm", {}))
        if dlg.exec() == QDialog.Accepted:
            self.cfg["azure"] = dlg.azure_value()
            self.cfg["llm"] = dlg.llm_value()
            self.cfg["baidu"] = dlg.baidu_value()
            self.cfg["baidu_llm"] = dlg.baidu_llm_value()
            self.translator.reconfigure(self.engine_combo.currentData(), self.cfg)
            save_cfg(self.cfg)
            self._stopped = False
            self.status.setText(tr("接口设置已保存"))

    # ---------- 窗口列表 ----------
    def refresh_windows(self):
        cur = self.win_combo.currentData()
        keep = (cur.title, cur.exe) if cur else (self.cfg.get("window_title", ""),
                                                self.cfg.get("window_exe", ""))
        self.win_combo.blockSignals(True)
        self.win_combo.clear()
        wins = cap_mod.list_windows()
        best = 0
        for i, w in enumerate(wins):
            self.win_combo.addItem(w.label, w)
            if keep[0] and w.title == keep[0] and w.exe == keep[1]:
                best = i
        self.win_combo.setCurrentIndex(best)
        self.win_combo.blockSignals(False)
        if wins:
            self.on_window_changed(best)

    # ---------- 开停 ----------
    def toggle(self):
        self.stop() if self.pipeline.running else self.start()

    def start(self):
        w = self.win_combo.currentData()
        if not w or not w.same_window():
            QMessageBox.warning(self, tr("提示"), tr("请先选择一个仍打开着的窗口（可点“刷新”）。"))
            return
        self.cfg["window_title"], self.cfg["window_exe"] = w.title, w.exe
        eng = self.engine_combo.currentData()
        if eng == "baidu_llm":
            bl = self.cfg.get("baidu_llm", {})
            if not (bl.get("appid") and bl.get("api_key")):
                QMessageBox.information(self, tr("还没填百度大模型的凭证"),
                                        tr("点“设置…”→ 第一组“百度大模型文本翻译”，"
                                           "填 APP ID（纯数字）和 API Keys 里那串 Key。"))
                return
        if eng == "baidu" and not all(self.cfg.get("baidu", {}).values()):
            QMessageBox.information(self, tr("还差百度密钥"),
                                    tr("选了百度引擎但还没填 AppID / 密钥。\n\n点“设置…”填上，"
                                       "或者先用“必应翻译”顶着。"))
            self.edit_llm()
            return
        if eng == "local":
            base = self.cfg.get("local", {}).get("base_url", "http://127.0.0.1:18080/v1")
            host, port = _host_port(base)
            if not _port_open(host, port):
                QMessageBox.information(
                    self, tr("本地模型没启动"),
                    tr("连不上 {u}\n\n先打开 CodeForge 把模型跑起来，"
                       "或者双击软件目录里的“启动本地模型服务.bat”（会加载 7B 模型，约 20 秒）。").format(u=base))
                return
        if eng == "azure" and not self.cfg.get("azure", {}).get("key"):
            QMessageBox.information(self, tr("还差 Azure Key"),
                                    tr("选了 Azure 引擎但还没填 Key。\n\n点“设置…”填上 Key 和区域（Region），"
                                       "或者先用“必应翻译”顶着。"))
            self.edit_llm()
            return
        self.cfg["src_lang"] = self.src_combo.currentData()
        self.cfg["src_lang_key"] = "auto" if self.cfg["src_lang"] == "auto" else self.cfg["src_lang"]
        self.cfg["dst_lang"] = self.dst_combo.currentData()
        self.cfg["mode"] = self.mode_combo.currentData()
        self.cfg["interval_ms"] = self.spin_interval.value()
        self.cfg["edge_trim"] = self.chk_trim.isChecked()
        self.cfg["font_scale"] = self.spin_font.value() / 100.0
        save_cfg(self.cfg)

        self.overlay.set_mode(self.cfg["mode"])
        self.overlay.set_items([])
        self.overlay.show()
        self.pipeline.start(w.hwnd)
        self.btn_start.setEnabled(False)
        self.btn_stop.setEnabled(True)
        self._stopped = False
        self._last_stats = None
        self.status.setText(tr("运行中…（浮层已开启，鼠标可以直接穿透它操作原窗口）"))

    def stop(self):
        self.pipeline.stop()
        self.overlay.set_items([])
        self.overlay.set_subtitle([])
        self.overlay.update()
        self.overlay.hide()
        self.btn_start.setEnabled(True)
        self.btn_stop.setEnabled(False)
        self._stopped = True
        self._last_stats = None
        self.status.setText(tr("已停止"))

    # ---------- 结果 ----------
    def on_frame(self, data):
        if not self.pipeline.running:   # 停止后迟到的帧一律丢弃，避免浮层“复活”
            return
        bounds = data["bounds"]
        self._place_overlay(bounds)
        if self.cfg.get("mode") == "subtitle":
            self.overlay.set_items([])
            self.overlay.set_subtitle(data["subtitle"])
        else:
            self.overlay.set_subtitle([])
            self.overlay.set_items(data["items"])
        self._last_stats = data["stats"]
        self._render_status()

    def _place_overlay(self, bounds):
        x, y, w, h = bounds
        scr = QGuiApplication.screenAt(QPoint(int(x + w / 2), int(y + h / 2))) or QGuiApplication.primaryScreen()
        dpr = scr.devicePixelRatio() or 1.0
        geo = QRect(int(round(x / dpr)), int(round(y / dpr)),
                    max(1, int(round(w / dpr))), max(1, int(round(h / dpr))))
        if self.overlay.geometry() != geo:
            self.overlay.setGeometry(geo)
        if not self.overlay.isVisible() and self.pipeline.running:
            self.overlay.show()

    def on_notice(self, msg):
        # worker 发来的“已停止”也要跟随界面语言
        self.status.setText(tr(msg) if msg == "已停止" else msg)

    def closeEvent(self, ev):
        ev.ignore()
        self.hide()
        self.tray.showMessage("ScreenTranslator", tr("已最小化到托盘，仍在后台运行。"),
                              QSystemTrayIcon.Information, 1500)


def _cli_selftest():
    """给打包后的 exe 用：--selftest 时跑一遍抓帧/OCR/翻译，结果写到 exe 同目录的 selftest.log。"""
    import time

    lines = []

    def log(msg):
        lines.append(str(msg))

    try:
        cap_mod.enable_dpi_awareness()
        wins = cap_mod.list_windows()
        log("可见窗口 %d 个" % len(wins))
        # 跳过 UWP 壳（设置、计算器这类）与全屏桌面，否则 WGC 拿不到 GraphicsCaptureItem
        wins = [x for x in wins if "ApplicationFrameHost" not in (x.exe or "")
                and (x.rect[2] - x.rect[0]) < 1900]
        if wins:
            w = wins[0]
            log("候选窗口 %d 个" % len(wins))
            log("测试窗口：%s %s" % (w.label, w.rect))
            g = cap_mod.WindowGrabber()
            g.start(w.hwnd)
            got = g.grab(timeout=4)
            if got:
                buf, fw, fh = got
                log("抓帧 OK：%dx%d" % (fw, fh))
                from ocr import OcrService

                svc = OcrService()
                log("OCR 语言：%s" % ", ".join(svc.available_languages()))
                t0 = time.time()
                res = svc.recognize_many(buf.tobytes(), fw, fh, ("en-US", "zh-Hans-CN"))
                log("OCR 耗时 %d ms" % ((time.time() - t0) * 1000))
                texts = [ln[0] for arr in res.values() for ln in arr]
                log("识别到 %d 行，示例：%s" % (len(texts), texts[:3]))
                svc.close()
            else:
                log("抓帧失败（窗口可能最小化）")
            g.stop()
    except Exception as e:  # noqa: BLE001
        log("自检异常：%r" % (e,))
    log("END")
    try:
        with open(os.path.join(APP_DIR, "selftest.log"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
    except Exception:  # noqa: BLE001
        pass
    sys.exit(0)


def main():
    app = QApplication(sys.argv)
    app.setQuitOnLastWindowClosed(False)
    app.setApplicationName("ScreenTranslator")
    cfg = load_cfg()
    set_lang(_resolve_ui_lang(cfg))
    panel = ControlPanel(cfg)
    panel.show()
    code = app.exec()
    panel.stop()
    save_cfg(cfg)
    sys.exit(code)


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        _cli_selftest()
    main()
