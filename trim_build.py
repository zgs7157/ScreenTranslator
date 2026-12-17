# -*- coding: utf-8 -*-
"""打包后裁剪 PySide6 里用不到的二进制，减小体积。用法：python trim_build.py release\\ScreenTranslator"""
import os
import sys

DROP_FILES = [
    "PySide6/opengl32sw.dll",           # 软件 OpenGL 后备，约 20 MB
    "PySide6/d3dcompiler_47.dll",
    "PySide6/Qt6Pdf.dll",
    "PySide6/Qt6Quick.dll",
    "PySide6/Qt6Qml.dll",
    "PySide6/Qt6QmlModels.dll",
    "PySide6/Qt6VirtualKeyboard.dll",
    "PySide6/Qt6Designer.dll",
    "PySide6/Qt6Network.dll",
    "PySide6/Qt6DBus.dll",
]
DROP_DIRS = ["PySide6/translations", "PySide6/plugins/platformthemes", "PySide6/plugins/iconengines"]


def main(root):
    internal = os.path.join(root, "_internal")
    if not os.path.isdir(internal):
        print("找不到 _internal：", internal)
        return 1
    saved = 0
    for rel in DROP_FILES:
        p = os.path.join(internal, rel.replace("/", os.sep))
        if os.path.isfile(p):
            saved += os.path.getsize(p)
            os.remove(p)
    for rel in DROP_DIRS:
        d = os.path.join(internal, rel.replace("/", os.sep))
        if os.path.isdir(d):
            for base, _dirs, files in os.walk(d):
                for f in files:
                    saved += os.path.getsize(os.path.join(base, f))
            import shutil

            shutil.rmtree(d, ignore_errors=True)
    total = sum(os.path.getsize(os.path.join(b, f)) for b, _d, fs in os.walk(root) for f in fs)
    print("裁掉 %.1f MB，当前总共 %.1f MB" % (saved / 1048576, total / 1048576))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "release/ScreenTranslator"))
