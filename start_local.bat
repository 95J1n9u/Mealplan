@echo off
rem 앱을 다시 보는 방법: 이 파일을 더블클릭하세요.
rem 0) 최신 코드 받기 + 서버 의존성·DB 맞추기  1) 로컬 서버(127.0.0.1:8000)
rem 2) 안드로이드 에뮬레이터  3) 앱 실행
chcp 65001 >nul
set PYTHONUTF8=1
set PATH=D:\flutter\bin;%LOCALAPPDATA%\Microsoft\WinGet\Packages\astral-sh.uv_Microsoft.Winget.Source_8wekyb3d8bbwe;%PATH%
set ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe
cd /d %~dp0

rem ── 0) 예전에 켠 서버 창을 닫고 최신 코드를 받아요 ──
taskkill /fi "WINDOWTITLE eq mealplan-server*" /t /f >nul 2>&1
echo [1/4] 최신 코드 받는 중...
git pull --ff-only
if errorlevel 1 (
  echo.
  echo  ! 최신 코드를 받지 못했어요. 이 폴더에서 고친 파일이 있거나 인터넷이 끊겼을 수 있어요.
  echo  ! 지금 폴더에 있는 코드로 그대로 실행해요. 'git status'로 확인해 보세요.
  echo.
)
for /f "delims=" %%c in ('git log --oneline -1') do echo  지금 코드: %%c

echo [2/4] 서버 의존성과 DB 맞추는 중...
pushd backend
call uv sync
call uv run alembic upgrade head
if errorlevel 1 echo  ! DB 마이그레이션이 실패했어요. Docker에서 PostgreSQL이 켜져 있는지 확인하세요 (docker compose up -d db).
popd

rem ── 1) 서버 ──
echo [3/4] 서버와 에뮬레이터 켜는 중...
start "mealplan-server" cmd /k "cd /d %~dp0backend && uv run uvicorn app.main:app --host 127.0.0.1 --port 8000"

rem ── 2) 에뮬레이터 (이미 켜져 있으면 그대로 써요) ──
"%ADB%" devices | find "emulator-5554" >nul
if errorlevel 1 start "emulator" "%LOCALAPPDATA%\Android\Sdk\emulator\emulator.exe" -avd Medium_Phone_API_37.0 -gpu swiftshader_indirect -no-boot-anim
echo 에뮬레이터가 켜질 때까지 기다리는 중... (1~2분)
"%ADB%" wait-for-device
:boot
for /f %%b in ('"%ADB%" shell getprop sys.boot_completed') do if "%%b"=="1" goto run
timeout /t 3 >nul
goto boot

rem ── 3) 앱 ──
:run
echo [4/4] 앱 실행 중...
cd /d %~dp0app
call flutter pub get
flutter run -d emulator-5554
