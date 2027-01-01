@echo off
rem 앱 설정의 "의견 보내기"로 받은 글을 보여 줘요 (최근 30일, 새 글부터). 더블클릭하세요.
rem backend\.env 에 PROD_DATABASE_URL=<Render DB의 External Database URL> 한 줄이 있어야 해요 (git에 안 올라가요).
rem 읽기만 하고 아무것도 바꾸지 않아요.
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
call uv run python -m scripts.read_feedback
popd
pause
