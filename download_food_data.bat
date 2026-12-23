@echo off
rem 식약처 음식·가공식품 영양 데이터 받기: 더블클릭하면 data\raw\food_data.zip 이 만들어져요.
rem 공공데이터포털이 해외(클라우드) 접속을 끊어서 PC에서 받아요. 키는 필요 없어요.
rem 다 되면 탐색기에 food_data.zip 이 보여요. 그 파일을 Claude 대화창에 올려 주세요.
chcp 65001 >nul
set PYTHONUTF8=1
set PATH=%LOCALAPPDATA%\Microsoft\WinGet\Packages\astral-sh.uv_Microsoft.Winget.Source_8wekyb3d8bbwe;%PATH%
cd /d %~dp0
git pull --ff-only
pushd backend
call uv sync
call uv run python -m scripts.download_foods --dataset dish
call uv run python -m scripts.download_foods --dataset processed
popd
powershell -NoProfile -Command "Compress-Archive -Force -Path data\raw\foods_dish_*.csv,data\raw\foods_processed_*.csv -DestinationPath data\raw\food_data.zip"
if exist data\raw\food_data.zip explorer /select,"%~dp0data\raw\food_data.zip"
pause
