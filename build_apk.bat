@echo off
rem Render 서버에 붙는 APK 만들기: 이 파일을 더블클릭하세요.
rem   build_apk.bat          디버그 APK (폰에 바로 설치해서 점검)
rem   build_apk.bat release  출시용 AAB (Play 콘솔에 올리는 파일)
rem 앱 전용 서명키(make_signing_key.bat로 만든 키)로 서명해서 카카오 키 해시가 늘 같아요.
rem 카카오 네이티브 앱 키는 저장소 밖 %USERPROFILE%\mealplan-keys\kakao_native_app_key.txt 에 둬요.
chcp 65001 >nul
set PATH=D:\flutter\bin;%PATH%
set ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe
set SERVER=https://mealplan-api-n7mk.onrender.com
set KEYDIR=%USERPROFILE%\mealplan-keys
set KAKAOFILE=%KEYDIR%\kakao_native_app_key.txt
cd /d %~dp0

rem ── 서명키 확인 ──
if not exist "%~dp0app\android\key.properties" (
  echo  ! 앱 전용 서명키가 없어요. 먼저 make_signing_key.bat 을 실행하세요.
  pause
  exit /b 1
)

rem ── 카카오 네이티브 앱 키 (처음 한 번만 물어요) ──
if not exist "%KAKAOFILE%" (
  if not exist "%KEYDIR%" mkdir "%KEYDIR%"
  echo  카카오 디벨로퍼스 ^> 잇츠플랜 ^> 앱 키 ^> 네이티브 앱 키를 붙여 넣고 Enter:
  set /p KAKAO_INPUT=
  call echo %%KAKAO_INPUT%%> "%KAKAOFILE%"
)
set /p KAKAO_KEY=<"%KAKAOFILE%"
set KAKAO_KEY=%KAKAO_KEY: =%
if "%KAKAO_KEY%"=="" (
  echo  ! 카카오 키가 비어 있어요. %KAKAOFILE% 을 지우고 다시 실행하세요.
  pause
  exit /b 1
)

rem ── RevenueCat 공개 SDK 키 (있으면 결제 버튼이 켜져요. 없어도 빌드돼요) ──
set RC_KEY=
if exist "%KEYDIR%\revenuecat_google_key.txt" set /p RC_KEY=<"%KEYDIR%\revenuecat_google_key.txt"

echo [1/3] 최신 코드 받는 중...
git pull --ff-only
if errorlevel 1 echo  ! 최신 코드를 받지 못했어요. 지금 폴더에 있는 코드로 만들어요.
for /f "delims=" %%c in ('git log --oneline -1') do echo  지금 코드: %%c

cd /d %~dp0app
echo [2/3] 패키지 받는 중...
call flutter pub get

set DEFINES=--dart-define=API_BASE_URL=%SERVER% --dart-define=KAKAO_NATIVE_APP_KEY=%KAKAO_KEY%
if not "%RC_KEY%"=="" set DEFINES=%DEFINES% --dart-define=REVENUECAT_GOOGLE_KEY=%RC_KEY%

if /i "%1"=="release" goto release

echo [3/3] 디버그 APK 만드는 중... (처음엔 몇 분 걸려요)
call flutter build apk --debug %DEFINES%
if errorlevel 1 goto fail
set OUT=%~dp0app\build\app\outputs\flutter-apk\app-debug.apk
echo.
echo  APK: %OUT%
"%ADB%" -d get-state >nul 2>&1
if errorlevel 1 (
  echo  USB로 연결된 폰이 없어요. 위 APK 파일을 폰으로 옮겨서 설치하세요.
  explorer /select,"%OUT%"
) else (
  echo  USB로 연결된 폰에 설치하는 중...
  "%ADB%" -d install -r "%OUT%"
)
pause
exit /b 0

:release
echo [3/3] 출시용 AAB 만드는 중...
call flutter build appbundle --release %DEFINES%
if errorlevel 1 goto fail
set OUT=%~dp0app\build\app\outputs\bundle\release\app-release.aab
echo.
echo  AAB: %OUT%  (Play 콘솔 ^> 테스트 또는 프로덕션 ^> 새 버전에 올려요)
explorer /select,"%OUT%"
pause
exit /b 0

:fail
echo  ! 빌드에 실패했어요. 위 오류를 확인하세요.
pause
exit /b 1
