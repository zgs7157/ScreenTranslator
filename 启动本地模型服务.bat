@echo off
chcp 65001 >nul
setlocal
set PORT=18080
set LLAMA=D:\app\CodeForge\llama
set M3B=D:\app\CodeForge\models\qwen2.5-coder-3b-instruct-q4_k_m.gguf
set M7B=D:\app\CodeForge\models\qwen2.5-coder-7b-instruct-q4_k_m.gguf

netstat -ano | findstr ":%PORT%" | findstr "LISTENING" >nul
if not errorlevel 1 (
  echo 端口 %PORT% 已在监听 —— 模型服务已经跑起来了（CodeForge 或之前的实例）。
  echo 直接双击“启动.bat”用软件即可。
  pause
  exit /b 0
)

echo   1 = 3B 模型  ^(快，约 1.5 秒/整屏，适合看视频/游戏^)
echo   2 = 7B 模型  ^(质量更好，约 3 秒/整屏，适合读文档^)
choice /c 12 /t 10 /d 1 /m "选哪个模型？10 秒后默认 3B："
if errorlevel 2 (set MODEL=%M7B%) else (set MODEL=%M3B%)

if not exist "%MODEL%" (
  echo 找不到模型文件：%MODEL%
  pause
  exit /b 1
)

echo 正在启动本地模型…（占显存约 4.5 GB）
cd /d "%LLAMA%"
start "llama-server :%PORT%" /min "%LLAMA%\llama-server.exe" -m "%MODEL%" -ngl 99 -c 4096 --host 127.0.0.1 --port %PORT%
echo 已启动，等 15~25 秒加载完成后再回软件点“开始翻译”。
timeout /t 5 >nul
