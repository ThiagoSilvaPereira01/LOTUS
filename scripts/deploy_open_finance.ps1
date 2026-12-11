# Lotus 2.1 — Deploy automatico do Open Finance (Firebase Cloud Functions + Regras)
# Uso (PowerShell na pasta LOTUS):
#   powershell -ExecutionPolicy Bypass -File .\scripts\deploy_open_finance.ps1

$ErrorActionPreference = "Stop"
$ProjectId = "lotus-41062"
$Firebase = "$env:APPDATA\npm\firebase.cmd"

if (-not (Test-Path $Firebase)) {
    Write-Host "Erro: firebase.cmd nao encontrado em $Firebase" -ForegroundColor Red
    exit 1
}

Write-Host "=== 1/4: Configurando PLUGGY_CLIENT_ID no Firebase Secret Manager ===" -ForegroundColor Cyan
Write-Host "Cole o seu Client ID da aplicacao Pluggy (ex.: 31b061f0-...):" -ForegroundColor Yellow
& $Firebase functions:secrets:set PLUGGY_CLIENT_ID --project $ProjectId

Write-Host ""
Write-Host "=== 2/4: Configurando PLUGGY_CLIENT_SECRET no Firebase Secret Manager ===" -ForegroundColor Cyan
Write-Host "Cole o NOVO Client Secret gerado no Dashboard da Pluggy (comeca com pluggy_sk_):" -ForegroundColor Yellow
& $Firebase functions:secrets:set PLUGGY_CLIENT_SECRET --project $ProjectId

Write-Host ""
Write-Host "=== 3/4: Publicando Firestore Rules e Cloud Functions (Connect Token, Sync & Webhook) ===" -ForegroundColor Cyan
& $Firebase deploy --only firestore:rules,functions --project $ProjectId

Write-Host ""
Write-Host "=== 4/4: Concluido! ===" -ForegroundColor Green
Write-Host "URL do Webhook (para cadastrar no Dashboard da Pluggy, opcional):" -ForegroundColor Gray
Write-Host "  https://southamerica-east1-$ProjectId.cloudfunctions.net/pluggyWebhook" -ForegroundColor White
Write-Host ""
Write-Host "Agora abra o Lotus v2.1.0 no seu Galaxy S24+ e toque em 'Conectar banco agora'!" -ForegroundColor Green
