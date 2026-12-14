@echo off
rem 아침에 앱을 다시 보는 방법: 이 파일을 더블클릭하세요.
rem 1) 로컬 서버(127.0.0.1:8000)  2) 안드로이드 에뮬레이터  3) 앱 실행
chcp 65001 >nul
set PYTHONUTF8=1
set PATH=D:\flutter\bin;%LOCALAPPDATA%\Microsoft\WinGet\Packages\astral-sh.uv_Microsoft.Winget.Source_8wekyb3d8bbwe;%PATH%
start "mealplan-server" cmd /k "cd /d %~dp0backend && uv run uvicorn app.main:app --host 127.0.0.1 --port 8000"
start "emulator" "%LOCALAPPDATA%\Android\Sdk\emulator\emulator.exe" -avd Medium_Phone_API_37.0 -gpu swiftshader_indirect -no-boot-anim
echo 에뮬레이터가 켜질 때까지 기다리는 중... (1~2분)
"%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" wait-for-device
:boot
for /f %%b in ('"%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" shell getprop sys.boot_completed') do if "%%b"=="1" goto run
timeout /t 3 >nul
goto boot
:run
cd /d %~dp0app
flutter run -d emulator-5554
