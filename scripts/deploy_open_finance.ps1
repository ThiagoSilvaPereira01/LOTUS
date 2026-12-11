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

function Set-FirebaseSecret($Name, $Value) {
    $tempFile = [System.IO.Path]::GetTempFileName()
    try {
        [System.IO.File]::WriteAllText($tempFile, $Value.Trim(), [System.Text.UTF8Encoding]::new($false))
        & $Firebase functions:secrets:set $Name --data-file $tempFile --project $ProjectId
        if ($LASTEXITCODE -ne 0) {
            throw "Falha ao salvar o secret $Name (exit code $LASTEXITCODE)."
        }
    } finally {
        Remove-Item -Path $tempFile -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "=== 1/3: PLUGGY_CLIENT_ID ===" -ForegroundColor Cyan
$defaultClientId = "31b061f0-531c-49ec-92ae-fb315cce6389"
$clientId = Read-Host "Pluggy Client ID (aperte Enter para usar $defaultClientId)"
if ([string]::IsNullOrWhiteSpace($clientId)) { $clientId = $defaultClientId }
Set-FirebaseSecret "PLUGGY_CLIENT_ID" $clientId

Write-Host ""
Write-Host "=== 2/3: PLUGGY_CLIENT_SECRET ===" -ForegroundColor Cyan
Write-Host "Cole o NOVO Client Secret gerado na Pluggy (comeca com pluggy_sk_) e aperte Enter:" -ForegroundColor Yellow
$clientSecret = (Read-Host "Pluggy Client Secret").Trim()
if ([string]::IsNullOrWhiteSpace($clientSecret)) {
    Write-Host "Erro: Client Secret vazio." -ForegroundColor Red
    exit 1
}
if (([regex]::Matches($clientSecret, "pluggy_sk_")).Count -gt 1) {
    Write-Host "Aviso: voce colou o secret duplicado! Usando apenas a primeira metade automaticamente." -ForegroundColor Yellow
    $idx = $clientSecret.IndexOf("pluggy_sk_", 10)
    if ($idx -gt 0) { $clientSecret = $clientSecret.Substring(0, $idx) }
}
Set-FirebaseSecret "PLUGGY_CLIENT_SECRET" $clientSecret

Write-Host ""
Write-Host "=== 3/3: Publicando Firestore Rules e Cloud Functions (Connect Token, Sync & Webhook) ===" -ForegroundColor Cyan
& $Firebase deploy --only firestore:rules,functions --project $ProjectId
if ($LASTEXITCODE -ne 0) {
    Write-Host "Erro no deploy do Firebase (exit code $LASTEXITCODE)." -ForegroundColor Red
    exit $LASTEXITCODE
}

Write-Host ""
Write-Host "=== TUDO PRONTO! ===" -ForegroundColor Green
Write-Host "URL do Webhook (opcional no Dashboard da Pluggy):" -ForegroundColor Gray
Write-Host "  https://southamerica-east1-$ProjectId.cloudfunctions.net/pluggyWebhook" -ForegroundColor White
Write-Host ""
Write-Host "Agora abra o Lotus v2.1.0 no seu Galaxy S24+ e toque em 'Conectar banco agora'!" -ForegroundColor Green
