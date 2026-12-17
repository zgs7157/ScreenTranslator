@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo ============================================
echo  ScreenTranslator 一键打包（PyInstaller）
echo ============================================
if not exist .venv (
  echo [1/4] 创建虚拟环境并安装依赖...
  python -m venv .venv || goto :err
  .venv\Scripts\python.exe -m pip install -q --upgrade pip -i https://pypi.tuna.tsinghua.edu.cn/simple
  .venv\Scripts\python.exe -m pip install -q -r requirements.txt -i https://pypi.tuna.tsinghua.edu.cn/simple ^
     || .venv\Scripts\python.exe -m pip install -q -r requirements.txt
  .venv\Scripts\python.exe -m pip install -q pyinstaller -i https://pypi.tuna.tsinghua.edu.cn/simple
) else (
  echo [1/4] 已有 .venv，跳过依赖安装
)

echo [2/4] 打包...
.venv\Scripts\pyinstaller.exe --noconfirm --clean --windowed --name ScreenTranslator ^
  --distpath release ^
  --add-data "_stub;stub" --exclude-module cv2 --exclude-module opencv ^
  --collect-all winrt_runtime --collect-all winrt_windows_foundation ^
  --collect-all winrt_windows_foundation_collections --collect-all winrt_windows_globalization ^
  --collect-all winrt_windows_graphics_imaging --collect-all winrt_windows_media_ocr ^
  --collect-all winrt_windows_storage_streams --collect-all windows_capture ^
  --exclude-module PySide6.QtWebEngineCore --exclude-module PySide6.QtWebEngineWidgets ^
  --exclude-module PySide6.Qt3DCore --exclude-module PySide6.QtCharts --exclude-module PySide6.QtDataVisualization ^
  --exclude-module tkinter --exclude-module unittest --exclude-module pydoc_data ^
  main.py || goto :err

echo [3/4] 裁剪用不到的 Qt 组件...
.venv\Scripts\python.exe trim_build.py release\ScreenTranslator || goto :err

echo [4/4] 完成，产物在 release\ScreenTranslator\ScreenTranslator.exe
echo 自检：release\ScreenTranslator\ScreenTranslator.exe --selftest   ^(结果写到同目录 selftest.log^)
pause
exit /b 0

:err
echo.
echo 打包失败，请看上面的报错。
pause
exit /b 1
