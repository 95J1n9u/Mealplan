@echo off
rem 요리 영상 설명란 모으기: 더블클릭하면 data\raw\video_descriptions.csv 가 만들어져요.
rem 키는 backend\.env 의 YOUTUBE_API_KEY (Render에 넣은 것과 같은 키). DB는 필요 없어요.
chcp 65001 >nul
set PYTHONUTF8=1
set PATH=%LOCALAPPDATA%\Microsoft\WinGet\Packages\astral-sh.uv_Microsoft.Winget.Source_8wekyb3d8bbwe;%PATH%
cd /d %~dp0
git pull --ff-only
pushd backend
call uv sync
call uv run python -m scripts.video_descriptions %*
popd
if exist data\raw\video_descriptions.csv explorer /select,"%~dp0data\raw\video_descriptions.csv"
pause
