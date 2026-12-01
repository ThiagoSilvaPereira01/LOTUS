param(
  [string]$Version = ""
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $projectRoot

if ($Version -ne "") {
  Write-Host "Atualizando pubspec.yaml para versao $Version..." -ForegroundColor Cyan
  $pubspec = Get-Content "pubspec.yaml" -Raw
  $pubspec = $pubspec -replace "(?m)^version:\s*.*$", "version: $Version"
  Set-Content "pubspec.yaml" $pubspec -NoNewline
}

Write-Host "Rodando testes..." -ForegroundColor Cyan
flutter test

Write-Host "Gerando APK de producao..." -ForegroundColor Cyan
flutter build apk --release

$apkPath = Join-Path $projectRoot "build\app\outputs\flutter-apk\app-release.apk"
if (Test-Path $apkPath) {
  $sizeMb = [math]::Round((Get-Item $apkPath).Length / 1MB, 2)
  Write-Host "APK pronto ($sizeMb MB): $apkPath" -ForegroundColor Green
}
