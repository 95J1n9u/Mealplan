# 앱 전용 서명키(업로드 키)를 한 번만 만들어요. make_signing_key.bat이 불러요.
# 키 파일과 비밀번호는 이 PC의 %USERPROFILE%\mealplan-keys 에만 두고, 저장소에는 넣지 않아요.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$keyDir = Join-Path $env:USERPROFILE 'mealplan-keys'
$jks = Join-Path $keyDir 'mealplan-upload.jks'
$props = Join-Path $repo 'app\android\key.properties'
$backupProps = Join-Path $keyDir 'key.properties'

# keytool 찾기 (Android Studio에 들어 있는 Java)
$candidates = @(
  "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe",
  "$env:ProgramFiles\Android\Android Studio\jre\bin\keytool.exe",
  "$env:LOCALAPPDATA\Programs\Android Studio\jbr\bin\keytool.exe"
)
if ($env:JAVA_HOME) { $candidates += "$env:JAVA_HOME\bin\keytool.exe" }
$keytool = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $keytool) {
  $cmd = Get-Command keytool -ErrorAction SilentlyContinue
  if ($cmd) { $keytool = $cmd.Source }
}
if (-not $keytool) { throw 'keytool을 찾지 못했어요. Android Studio가 설치돼 있는지 확인하세요.' }

function Show-KeyHash($storePass) {
  $der = Join-Path $env:TEMP 'mealplan-upload.der'
  & $keytool -exportcert -alias upload -keystore $jks -storepass $storePass -file $der | Out-Null
  $bytes = [IO.File]::ReadAllBytes($der)
  Remove-Item $der
  $sha1 = [Security.Cryptography.SHA1]::Create().ComputeHash($bytes)
  Write-Host ''
  Write-Host ' 카카오 Android 키 해시 (카카오 개발자 콘솔 > 플랫폼 > Android에 넣으세요):' -ForegroundColor Cyan
  Write-Host "   $([Convert]::ToBase64String($sha1))" -ForegroundColor Yellow
}

if (Test-Path $jks) {
  # 이미 있으면 절대 새로 만들지 않아요. key.properties만 되살리고 키 해시를 보여줘요.
  Write-Host " 서명키가 이미 있어요: $jks (새로 만들지 않아요)"
  if (-not (Test-Path $props) -and (Test-Path $backupProps)) {
    Copy-Item $backupProps $props
    Write-Host ' app\android\key.properties를 되살렸어요.'
  }
  $line = Get-Content $backupProps | Where-Object { $_ -like 'storePassword=*' }
  Show-KeyHash ($line -replace '^storePassword=', '')
  exit 0
}

New-Item -ItemType Directory -Force -Path $keyDir | Out-Null
$chars = [char[]]((48..57) + (65..90) + (97..122))
$pass = -join (1..24 | ForEach-Object { $chars | Get-Random })

& $keytool -genkeypair -v -keystore $jks -storetype JKS -keyalg RSA -keysize 2048 `
  -validity 10000 -alias upload -storepass $pass -keypass $pass -dname 'CN=Mealplan'
if ($LASTEXITCODE -ne 0) { throw '서명키를 만들지 못했어요.' }

$storeFile = $jks -replace '\\', '/'
$text = "storeFile=$storeFile`nstorePassword=$pass`nkeyAlias=upload`nkeyPassword=$pass`n"
[IO.File]::WriteAllText($backupProps, $text)
[IO.File]::WriteAllText($props, $text)

Write-Host ''
Write-Host " 서명키를 만들었어요: $jks" -ForegroundColor Green
Write-Host ' app\android\key.properties도 만들었어요 (git에 올라가지 않아요).'
Show-KeyHash $pass
Write-Host ''
Write-Host ' 꼭 백업하세요: mealplan-keys 폴더 전체(키 파일 + key.properties)를' -ForegroundColor Red
Write-Host ' USB나 개인 클라우드 드라이브에 복사해 두세요. 잃어버리면 같은 앱으로 업데이트를 못 올려요.' -ForegroundColor Red
Write-Host ' 이 폴더 내용은 채팅이나 저장소에 올리지 마세요.' -ForegroundColor Red
