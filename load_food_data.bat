@echo off
rem 식약처 음식·가공식품 데이터(기록용 log_foods)를 운영 DB(Render)에 넣어요. 더블클릭하세요.
rem 먼저 download_food_data.bat 로 data\raw 에 CSV 두 개를 받아 두세요.
rem backend\.env 에 PROD_DATABASE_URL=<Render DB의 External Database URL> 한 줄이 있어야 해요 (git에 안 올라가요).
rem 여러 번 해도 같아요 (식품코드 기준으로 덮어써요). 식단 엔진은 이 표를 쓰지 않아요.
chcp 65001 >nul
set PYTHONUTF8=1
set PATH=%LOCALAPPDATA%\Microsoft\WinGet\Packages\astral-sh.uv_Microsoft.Winget.Source_8wekyb3d8bbwe;%PATH%
cd /d %~dp0
git pull --ff-only

set DATABASE_URL=
for /f "tokens=1,* delims==" %%a in ('findstr /b "PROD_DATABASE_URL=" backend\.env') do set DATABASE_URL=%%b
if "%DATABASE_URL%"=="" (
  echo.
  echo  ! backend\.env 에 PROD_DATABASE_URL 이 없어요.
  echo  ! Render 대시보드 ^> PostgreSQL ^> Connect ^> External Database URL 을 복사해서
  echo  ! backend\.env 에 PROD_DATABASE_URL=복사한주소 한 줄로 넣어 주세요.
  pause
  exit /b 1
)

set DISH=
set PROC=
for /f "delims=" %%f in ('dir /b /o:d data\raw\foods_dish_*.csv 2^>nul') do set DISH=data\raw\%%f
for /f "delims=" %%f in ('dir /b /o:d data\raw\foods_processed_*.csv 2^>nul') do set PROC=data\raw\%%f
if "%DISH%"=="" (
  echo  ! data\raw 에 foods_dish_*.csv 가 없어요. download_food_data.bat 를 먼저 실행하세요.
  pause
  exit /b 1
)
echo 넣을 파일: %DISH% %PROC%
echo 운영 DB에 넣어요. 계속하려면 아무 키나 누르세요 (그만두려면 창을 닫으세요).
pause >nul

pushd backend
call uv sync
call uv run python -m scripts.import_log_foods ..\%DISH% --kind dish
if not "%PROC%"=="" call uv run python -m scripts.import_log_foods ..\%PROC% --kind processed
popd
echo 끝났어요. 앱에서 '밖에서 먹었어요' 검색이나 사진 기록으로 확인해 보세요.
pause
