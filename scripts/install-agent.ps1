# iVISION Agent Daily Only v6 Installer
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$dest = "C:\iVISION-Agent"

Write-Host ""
Write-Host "Instalando iVISION Agent Daily Only v6..."

foreach ($p in @($dest, "$dest\logs", "$dest\data", "$dest\outbox", "$dest\outbox\reports")) {
    if (!(Test-Path $p)) {
        New-Item -ItemType Directory -Path $p -Force | Out-Null
    }
}

Copy-Item "$PSScriptRoot\common.ps1" "$dest\common.ps1" -Force
Copy-Item "$PSScriptRoot\ivision-watchdog.ps1" "$dest\ivision-watchdog.ps1" -Force
Copy-Item "$PSScriptRoot\daily-report.ps1" "$dest\daily-report.ps1" -Force
Copy-Item "$PSScriptRoot\uninstall-agent.ps1" "$dest\uninstall-agent.ps1" -Force

if (!(Test-Path "$dest\config.json")) {
    Copy-Item "$PSScriptRoot\config.json" "$dest\config.json" -Force
    Write-Host "config.json copiado para C:\iVISION-Agent."
}
else {
    Write-Host "config.json já existe em C:\iVISION-Agent. Mantendo configuração atual."
}

$Principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -RunLevel Highest

$WatchdogAction = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dest\ivision-watchdog.ps1`""

$WatchdogTrigger = New-ScheduledTaskTrigger `
    -Once `
    -At (Get-Date).AddMinutes(1) `
    -RepetitionInterval (New-TimeSpan -Minutes 5)

Register-ScheduledTask `
    -TaskName "iVISION Local Watchdog" `
    -Action $WatchdogAction `
    -Trigger $WatchdogTrigger `
    -Principal $Principal `
    -Force | Out-Null

$ReportHour = "18:00"
try {
    $cfg = Get-Content "$dest\config.json" -Encoding UTF8 | ConvertFrom-Json
    if ($cfg.DailyReportHour) {
        $ReportHour = $cfg.DailyReportHour
    }
}
catch {}

$ReportAction = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dest\daily-report.ps1`""

$ReportTrigger = New-ScheduledTaskTrigger -Daily -At $ReportHour

Register-ScheduledTask `
    -TaskName "iVISION Daily Report" `
    -Action $ReportAction `
    -Trigger $ReportTrigger `
    -Principal $Principal `
    -Force | Out-Null

Write-Host ""
Write-Host "iVISION Agent Daily Only v6 instalado com sucesso."
Write-Host "Pasta: C:\iVISION-Agent"
Write-Host "Coleta local/watchdog: a cada 5 minutos"
Write-Host "API: somente relatório diário"
Write-Host "Relatório diário: $ReportHour"
Write-Host ""
Write-Host "IMPORTANTE: configure C:\iVISION-Agent\config.json com ApiBaseUrl e TowerApiKey."
Write-Host ""
Write-Host "Teste coleta local:"
Write-Host "powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\ivision-watchdog.ps1"
Write-Host ""
Write-Host "Teste relatório:"
Write-Host "powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\daily-report.ps1"
