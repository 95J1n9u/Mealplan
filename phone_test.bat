@echo off
rem 내 폰으로 점검하기: 이 파일을 더블클릭하세요.
rem PC에서 서버를 켜고, 폰이 같은 와이파이로 PC 서버에 붙는 디버그 APK를 만들어요.
rem USB로 폰이 연결돼 있으면(USB 디버깅 켜기) 바로 설치까지 해요.
rem PC 주소를 직접 정하려면: phone_test.bat 192.168.0.10
chcp 65001 >nul
set PYTHONUTF8=1
set PATH=D:\flutter\bin;%LOCALAPPDATA%\Microsoft\WinGet\Packages\astral-sh.uv_Microsoft.Winget.Source_8wekyb3d8bbwe;%PATH%
set ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe
cd /d %~dp0

rem ── PC의 와이파이(공유기) 주소 찾기 ──
set IP=%1
if "%IP%"=="" for /f "usebackq delims=" %%i in (`powershell -NoProfile -Command "(Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.InterfaceAlias -notmatch 'Loopback|vEthernet|WSL|Virtual|VMware|Bluetooth' -and $_.IPAddress -notlike '169.254.*' -and $_.IPAddress -ne '127.0.0.1' } | Select-Object -First 1).IPAddress"`) do set IP=%%i
if "%IP%"=="" (
  echo  ! PC 주소를 찾지 못했어요. ipconfig로 IPv4 주소를 확인해서 이렇게 실행하세요: phone_test.bat 192.168.0.10
  pause
  exit /b 1
)
echo  PC 주소: %IP%  (폰은 http://%IP%:8000 으로 서버에 붙어요)

rem ── 최신 코드, 서버 의존성·DB ──
taskkill /fi "WINDOWTITLE eq mealplan-server*" /t /f >nul 2>&1
echo [1/4] 최신 코드 받는 중...
git pull --ff-only
if errorlevel 1 echo  ! 최신 코드를 받지 못했어요. 지금 폴더에 있는 코드로 만들어요.
for /f "delims=" %%c in ('git log --oneline -1') do echo  지금 코드: %%c
echo [2/4] 서버 의존성과 DB 맞추는 중...
pushd backend
call uv sync
call uv run alembic upgrade head
popd

rem ── 서버: 폰이 붙을 수 있게 모든 주소(0.0.0.0)에서 받아요 ──
rem 처음에 Windows 방화벽 창이 뜨면 "개인 네트워크"만 허용하세요.
echo [3/4] 서버 켜는 중 (폰용)...
start "mealplan-server" cmd /k "cd /d %~dp0backend && uv run uvicorn app.main:app --host 0.0.0.0 --port 8000"

rem ── APK 만들기 (디버그: 개발용 로그인 버튼이 있어요) ──
echo [4/4] APK 만드는 중... (처음엔 몇 분 걸려요)
cd /d %~dp0app
call flutter pub get
call flutter build apk --debug --dart-define=API_BASE_URL=http://%IP%:8000
if errorlevel 1 (
  echo  ! APK를 만들지 못했어요. 위 오류를 확인하세요.
  pause
  exit /b 1
)
set APK=%~dp0app\build\app\outputs\flutter-apk\app-debug.apk
echo.
echo  APK: %APK%

rem ── USB로 연결된 폰이 있으면 바로 설치 ──
"%ADB%" -d get-state >nul 2>&1
if errorlevel 1 (
  echo  USB로 연결된 폰이 없어요. 위 APK 파일을 폰으로 옮겨서 설치하세요.
  explorer /select,"%APK%"
) else (
  echo  USB로 연결된 폰에 설치하는 중...
  "%ADB%" -d install -r "%APK%"
)
echo.
echo  폰과 PC가 같은 와이파이에 있어야 해요. 점검하는 동안 서버 창(mealplan-server)은 켜 두세요.
pause
