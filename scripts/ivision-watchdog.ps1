. "C:\iVISION-Agent\common.ps1"

function Reset-LogitechUsbDevices {

    $devices = Get-PnpDevice | Where-Object {
        $_.FriendlyName -match "Logitech|Logi|BRIO|C920|C922|C930"
    }

    foreach ($device in $devices) {

        try {

            Disable-PnpDevice `
                -InstanceId $device.InstanceId `
                -Confirm:$false `
                -ErrorAction SilentlyContinue

            Start-Sleep -Seconds 3

            Enable-PnpDevice `
                -InstanceId $device.InstanceId `
                -Confirm:$false `
                -ErrorAction SilentlyContinue
        }
        catch {}
    }

    Start-Sleep -Seconds 10
}

$snapshot = Get-TowerSnapshot

$cameras = @($snapshot._cameras_raw)
$cameraNames = @($snapshot.cameras)

$snapshot.Remove("_cameras_raw")

Write-JsonLine `
    -Path $MetricsFile `
    -Object $snapshot

$expectedCameraCount = if ($config.ExpectedCameraCount) {
    [int]$config.ExpectedCameraCount
}
else {
    1
}

$detectedCameraCount = $cameraNames.Count

$RecoveryStateFile = "$DataPath\recovery-state.json"

$maxAttempts = if ($config.Recovery.MaxAttempts) {
    [int]$config.Recovery.MaxAttempts
}
else {
    3
}

$cooldownMinutes = if ($config.Recovery.CooldownMinutes) {
    [int]$config.Recovery.CooldownMinutes
}
else {
    30
}

$recoveryState = @{
    attempt_count = 0
    cooldown_until = $null
}

if (Test-Path $RecoveryStateFile) {

    try {

        $recoveryState = Get-Content `
            $RecoveryStateFile `
            -Raw `
            -Encoding UTF8 | ConvertFrom-Json
    }
    catch {}
}

$cooldownActive = $false

if ($recoveryState.cooldown_until) {

    $cooldownUntil = [datetime]$recoveryState.cooldown_until

    if ((Get-Date) -lt $cooldownUntil) {
        $cooldownActive = $true
    }
}

$checkTitle = "CHECK OK"

if (
    $detectedCameraCount -lt $expectedCameraCount `
    -and -not $cooldownActive
) {

    $checkTitle = "CHECK COM PROBLEMA"

    Add-Event `
        -Tipo "camera_qtd_abaixo_esperado" `
        -Descricao "Câmeras abaixo do esperado. Esperadas: $expectedCameraCount | Detectadas: $detectedCameraCount | Câmeras detectadas: $($cameraNames -join ', ')" `
        -Severidade "alta"

    $message = @"
⚠️ ALERTA iVISION USB Watchdog

Problema: câmeras abaixo do esperado

Esperadas: $expectedCameraCount
Detectadas: $detectedCameraCount

Câmeras detectadas:
$($cameraNames -join "`n")

Ação:
Iniciando tentativa de reset USB

Torre: $TowerName
AnyDesk: $AnyDeskId
Hostname: $env:COMPUTERNAME

Horário:
$(Get-Date -Format "dd/MM/yyyy HH:mm:ss")
"@

    Send-TelegramAlert $message

    Write-OperationalLog `
        "ALERT" `
        "Câmeras abaixo do esperado. Tentando reset USB.`nEsperadas: $expectedCameraCount`nDetectadas: $detectedCameraCount"

    Reset-LogitechUsbDevices

    $recoveryState.attempt_count++

    if ($recoveryState.attempt_count -ge $maxAttempts) {

        $cooldownUntil = (
            Get-Date
        ).AddMinutes($cooldownMinutes)

        $recoveryState.cooldown_until = $cooldownUntil.ToString("o")

        Add-Event `
            -Tipo "recovery_cooldown" `
            -Descricao "Cooldown ativado após $maxAttempts tentativas de recovery. Próxima tentativa após $($cooldownUntil.ToString("HH:mm"))" `
            -Severidade "media"

        Write-OperationalLog `
            "WARNING" `
            "Cooldown ativado após $maxAttempts tentativas de recovery."
    }

    $snapshotAfterReset = Get-TowerSnapshot

    $cameraNamesAfterReset = @(
        $snapshotAfterReset.cameras
    )

    $detectedAfterReset = $cameraNamesAfterReset.Count

    if ($detectedAfterReset -ge $expectedCameraCount) {

        $recoveryState.attempt_count = 0
        $recoveryState.cooldown_until = $null

        $checkTitle = "CHECK RECUPERADO"

        Add-Event `
            -Tipo "usb_reconectado" `
            -Descricao "Reset USB executado com sucesso. Esperadas: $expectedCameraCount | Detectadas após reset: $detectedAfterReset | Câmeras: $($cameraNamesAfterReset -join ', ')" `
            -Severidade "info"

        $message = @"
✅ iVISION USB Watchdog

Reset USB executado com sucesso

Esperadas: $expectedCameraCount
Detectadas após reset: $detectedAfterReset

Câmeras:
$($cameraNamesAfterReset -join "`n")

Torre: $TowerName
AnyDesk: $AnyDeskId
Hostname: $env:COMPUTERNAME

Horário:
$(Get-Date -Format "dd/MM/yyyy HH:mm:ss")
"@

        Send-TelegramAlert $message

        Write-OperationalLog `
            "RESET" `
            "Reset USB executado com sucesso.`nEsperadas: $expectedCameraCount`nDetectadas: $detectedAfterReset"

        $cameraNames = $cameraNamesAfterReset
        $detectedCameraCount = $detectedAfterReset
    }
    else {

        $checkTitle = "CHECK COM ERRO"

        Add-Event `
            -Tipo "erro_camera" `
            -Descricao "Reset USB não recuperou todas as câmeras. Esperadas: $expectedCameraCount | Detectadas após reset: $detectedAfterReset | Câmeras: $($cameraNamesAfterReset -join ', ')" `
            -Severidade "alta"

        $message = @"
🚨 ALERTA iVISION USB Watchdog

Problema:
Reset USB não recuperou todas as câmeras

Esperadas: $expectedCameraCount
Detectadas após reset: $detectedAfterReset

Câmeras:
$($cameraNamesAfterReset -join "`n")

Torre: $TowerName
AnyDesk: $AnyDeskId
Hostname: $env:COMPUTERNAME

Horário:
$(Get-Date -Format "dd/MM/yyyy HH:mm:ss")
"@

        Send-TelegramAlert $message

        Write-OperationalLog `
            "ERROR" `
            "Reset USB não recuperou todas as câmeras.`nEsperadas: $expectedCameraCount`nDetectadas: $detectedAfterReset"

        $cameraNames = $cameraNamesAfterReset
        $detectedCameraCount = $detectedAfterReset
    }
}
elseif ($cooldownActive) {

    $checkTitle = "CHECK EM COOLDOWN"

    Add-Event `
        -Tipo "recovery_cooldown_ativo" `
        -Descricao "Cooldown ativo até $($cooldownUntil.ToString("HH:mm")). Recovery USB temporariamente pausado." `
        -Severidade "media"

    Write-OperationalLog `
        "WARNING" `
        "Cooldown ativo até $($cooldownUntil.ToString("HH:mm")). Nenhuma tentativa de recovery executada."

}

try {

    if (
        $config.Thresholds.CpuHighPercent `
        -and $snapshot.cpu_uso_pct `
        -ne $null `
        -and $snapshot.cpu_uso_pct `
        -ge $config.Thresholds.CpuHighPercent
    ) {

        Add-Event `
            -Tipo "cpu_alta" `
            -Descricao "CPU acima do limite: $($snapshot.cpu_uso_pct)%" `
            -Severidade "media"
    }

    if (
        $config.Thresholds.RamHighPercent `
        -and $snapshot.memoria_uso_pct `
        -ne $null `
        -and $snapshot.memoria_uso_pct `
        -ge $config.Thresholds.RamHighPercent
    ) {

        Add-Event `
            -Tipo "memoria_alta" `
            -Descricao "RAM acima do limite: $($snapshot.memoria_uso_pct)%" `
            -Severidade "media"
    }

    if (
        $config.Thresholds.TemperatureHighCelsius `
        -and $snapshot.temperatura_cpu `
        -ne $null `
        -and $snapshot.temperatura_cpu `
        -ge $config.Thresholds.TemperatureHighCelsius
    ) {

        Add-Event `
            -Tipo "temperatura_alta" `
            -Descricao "Temperatura CPU acima do limite: $($snapshot.temperatura_cpu) °C" `
            -Severidade "alta"
    }

    if (
        $config.Thresholds.DiskLowGb `
        -and $snapshot.disco_livre_gb `
        -ne $null `
        -and $snapshot.disco_livre_gb `
        -le $config.Thresholds.DiskLowGb
    ) {

        Add-Event `
            -Tipo "disco_baixo" `
            -Descricao "Disco C: com pouco espaço livre: $($snapshot.disco_livre_gb) GB" `
            -Severidade "media"
    }
}
catch {}

$summary = @"
$checkTitle

Status: $($snapshot.status)

CPU: $($snapshot.cpu_uso_pct)%
RAM: $($snapshot.memoria_uso_pct)%
Temperatura: $($snapshot.temperatura_cpu)°C

Câmeras esperadas: $expectedCameraCount
Câmeras detectadas: $detectedCameraCount

Câmeras:
$($cameraNames -join "`n")
"@

$recoveryState | ConvertTo-Json -Depth 5 |
Set-Content `
    -Path $RecoveryStateFile `
    -Encoding UTF8

Write-OperationalLog `
    "STATUS" `
    $summary