@echo off
rem 앱 전용 서명키 만들기: 이 파일을 한 번 더블클릭하세요. (이미 있으면 새로 만들지 않고 키 해시만 보여줘요)
chcp 65001 >nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0app\tool\make_signing_key.ps1"
pause
