# Instala tarefa agendada do iVISION Updater
# Salve como: C:\iVISION-Agent\install-updater-task.ps1
# Rode como Administrador.

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$BasePath = "C:\iVISION-Agent"
$ConfigPath = "$BasePath\config.json"

$CheckEveryHours = 6

try {
    if (Test-Path $ConfigPath) {
        $config = Get-Content $ConfigPath -Encoding UTF8 -Raw | ConvertFrom-Json

        if ($config.Update.CheckEveryHours) {
            $CheckEveryHours = [int]$config.Update.CheckEveryHours
        }
    }
}
catch {}

$Principal = New-ScheduledTaskPrincipal `
    -UserId "SYSTEM" `
    -RunLevel Highest

$Action = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$BasePath\updater.ps1`""

$Trigger = New-ScheduledTaskTrigger `
    -Once `
    -At (Get-Date).AddMinutes(5) `
    -RepetitionInterval (New-TimeSpan -Hours $CheckEveryHours)

Register-ScheduledTask `
    -TaskName "iVISION Agent Updater" `
    -Action $Action `
    -Trigger $Trigger `
    -Principal $Principal `
    -Force | Out-Null

Write-Host "Tarefa criada: iVISION Agent Updater"
Write-Host "Intervalo: a cada $CheckEveryHours hora(s)"
