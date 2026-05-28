# iVISION Agent Config Validator
# Salve como: C:\iVISION-Agent\validate-config.ps1

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$BasePath = "C:\iVISION-Agent"
$ConfigPath = "$BasePath\config.json"
$LogsPath = "$BasePath\logs"
$ValidateLog = "$LogsPath\validate-config.log"

function Write-ValidateLog {
    param([string]$Message)

    if (!(Test-Path $LogsPath)) {
        New-Item -ItemType Directory -Path $LogsPath -Force | Out-Null
    }

    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | $Message"

    [System.IO.File]::AppendAllText(
        $ValidateLog,
        $line + [Environment]::NewLine,
        [System.Text.UTF8Encoding]::new($true)
    )
}

function Fail {
    param([string]$Message)
    Write-Host "ERRO: $Message" -ForegroundColor Red
    Write-ValidateLog "ERRO: $Message"
    $script:HasError = $true
}

function Warn {
    param([string]$Message)
    Write-Host "AVISO: $Message" -ForegroundColor Yellow
    Write-ValidateLog "AVISO: $Message"
}

function Ok {
    param([string]$Message)
    Write-Host "OK: $Message" -ForegroundColor Green
    Write-ValidateLog "OK: $Message"
}

$script:HasError = $false

Write-ValidateLog "Iniciando validação do config.json."

if (!(Test-Path $ConfigPath)) {
    Fail "config.json não encontrado em $ConfigPath"
    exit 1
}

try {
    $configRaw = Get-Content $ConfigPath -Encoding UTF8 -Raw
    $config = $configRaw | ConvertFrom-Json
    Ok "JSON válido."
}
catch {
    Fail "config.json inválido. Verifique vírgulas, aspas e chaves. Erro: $($_.Exception.Message)"
    exit 1
}

if ([string]::IsNullOrWhiteSpace($config.ApiBaseUrl)) {
    Fail "ApiBaseUrl ausente ou vazio."
}
else {
    Ok "ApiBaseUrl configurado."
}

if ([string]::IsNullOrWhiteSpace($config.TowerApiKey)) {
    Fail "TowerApiKey ausente ou vazio."
}
else {
    Ok "TowerApiKey configurado."
}

if ($null -eq $config.ExpectedCameraCount) {
    Fail "ExpectedCameraCount ausente. Informe 2 ou 3 conforme a torre."
}
else {
    try {
        $expected = [int]$config.ExpectedCameraCount
        Ok "ExpectedCameraCount configurado: $expected"
    }
    catch {
        Fail "ExpectedCameraCount precisa ser número."
    }
}

if ([string]::IsNullOrWhiteSpace($config.TelegramBotToken)) {
    Warn "TelegramBotToken ausente. Alertas Telegram não serão enviados."
}
else {
    Ok "TelegramBotToken configurado."
}

if ([string]::IsNullOrWhiteSpace($config.TelegramChatId)) {
    Warn "TelegramChatId ausente. Alertas Telegram não serão enviados."
}
else {
    Ok "TelegramChatId configurado."
}

if ([string]::IsNullOrWhiteSpace($config.DailyReportHour)) {
    Warn "DailyReportHour ausente. Instalador usará 18:00."
}
else {
    Ok "DailyReportHour configurado: $($config.DailyReportHour)"
}

if ([string]::IsNullOrWhiteSpace($config.DailyReportEndpoint)) {
    Warn "DailyReportEndpoint ausente. Script usará /torre/relatorio."
}
else {
    Ok "DailyReportEndpoint configurado: $($config.DailyReportEndpoint)"
}

if ($null -eq $config.Thresholds) {
    Warn "Thresholds ausente. Alertas de CPU/RAM/temperatura/disco podem não funcionar."
}
else {
    Ok "Thresholds encontrado."
}

if ($null -eq $config.Recovery) {
    Warn "Recovery ausente. Usando defaults no watchdog."
}
else {
    if ($null -eq $config.Recovery.MaxAttempts) {
        Warn "Recovery.MaxAttempts ausente. Usando default 3."
    }
    else {
        Ok "Recovery.MaxAttempts: $($config.Recovery.MaxAttempts)"
    }

    if ($null -eq $config.Recovery.CooldownMinutes) {
        Warn "Recovery.CooldownMinutes ausente. Usando default 30."
    }
    else {
        Ok "Recovery.CooldownMinutes: $($config.Recovery.CooldownMinutes)"
    }
}

if ([string]::IsNullOrWhiteSpace($config.CameraNameRegex)) {
    Warn "CameraNameRegex ausente. Detecção de câmera pode falhar."
}
else {
    Ok "CameraNameRegex configurado."
}

if ([string]::IsNullOrWhiteSpace($config.IgnoreDeviceRegex)) {
    Warn "IgnoreDeviceRegex ausente. Pode detectar dispositivos indevidos."
}
else {
    Ok "IgnoreDeviceRegex configurado."
}

if ($script:HasError) {
    Write-Host ""
    Write-Host "Configuração contém erro(s). Corrija antes de usar em produção." -ForegroundColor Red
    Write-ValidateLog "Validação finalizada com erro."
    exit 1
}
else {
    Write-Host ""
    Write-Host "Configuração validada com sucesso." -ForegroundColor Green
    Write-ValidateLog "Validação finalizada com sucesso."
    exit 0
}
