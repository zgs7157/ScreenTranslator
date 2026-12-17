@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo 需要先把要测试的窗口打开（例如一个英文记事本），再运行本脚本。
".venv\Scripts\python.exe" selftest.py
pause
