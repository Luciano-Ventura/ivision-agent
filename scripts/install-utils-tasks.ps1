# Agenda as tarefas de cleanup e validate-config
# Rode uma vez como Administrador.

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$BasePath = "C:\iVISION-Agent"

$Principal = New-ScheduledTaskPrincipal `
    -UserId "SYSTEM" `
    -RunLevel Highest

$CleanupAction = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$BasePath\cleanup.ps1`""

$CleanupTrigger = New-ScheduledTaskTrigger `
    -Daily `
    -AtStartup

Register-ScheduledTask `
    -TaskName "iVISION Cleanup" `
    -Action $CleanupAction `
    -Trigger $CleanupTrigger `
    -Principal $Principal `
    -Force | Out-Null

$ValidateAction = New-ScheduledTaskAction `
    -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$BasePath\validate-config.ps1`""

$ValidateTrigger = New-ScheduledTaskTrigger `
    -AtStartup

Register-ScheduledTask `
    -TaskName "iVISION Validate Config" `
    -Action $ValidateAction `
    -Trigger $ValidateTrigger `
    -Principal $Principal `
    -Force | Out-Null

Write-Host "Tarefas criadas:"
Write-Host "- iVISION Cleanup: diário às 03:00"
Write-Host "- iVISION Validate Config: ao iniciar o Windows"
