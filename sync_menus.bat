@echo off
rem 새 메뉴·재료·알레르기 표시(data\seed\catalog.jsonl.gz)를 운영 DB(Render)에 맞춰요. 더블클릭하세요.
rem backend\.env 에 PROD_DATABASE_URL=<Render DB의 External Database URL> 한 줄이 있어야 해요 (git에 안 올라가요).
rem 사용자 식단 기록은 건드리지 않아요. 여러 번 해도 같아요.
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

pushd backend
call uv sync
echo.
echo 먼저 무엇이 바뀌는지 보여드려요 (아직 저장 안 해요).
call uv run python -m scripts.catalog_seed sync
echo.
echo 이대로 운영 DB에 저장하려면 아무 키나 누르세요 (그만두려면 창을 닫으세요).
pause >nul
call uv run python -m scripts.catalog_seed sync --apply
popd
echo 끝났어요. 이제 새로 만드는 식단부터 새 메뉴가 나와요.
pause
