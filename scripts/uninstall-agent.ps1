# iVISION Agent Daily Only v5 Uninstaller
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

Unregister-ScheduledTask -TaskName "iVISION Local Watchdog" -Confirm:$false -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName "iVISION Daily Report" -Confirm:$false -ErrorAction SilentlyContinue

# Compatibilidade com nomes antigos
Unregister-ScheduledTask -TaskName "iVISION USB Watchdog" -Confirm:$false -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName "iVISION API Heartbeat" -Confirm:$false -ErrorAction SilentlyContinue

Write-Host "Tarefas do iVISION Agent removidas."
Write-Host "Arquivos em C:\iVISION-Agent foram preservados para manter logs e relatórios."
