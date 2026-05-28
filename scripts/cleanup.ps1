# iVISION Agent Cleanup
# Salve como: C:\iVISION-Agent\cleanup.ps1

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$BasePath = "C:\iVISION-Agent"
$LogsPath = "$BasePath\logs"
$DataPath = "$BasePath\data"
$OutboxPath = "$BasePath\outbox"
$CleanupLog = "$LogsPath\cleanup.log"

function Write-CleanupLog {
    param([string]$Message)

    if (!(Test-Path $LogsPath)) {
        New-Item -ItemType Directory -Path $LogsPath -Force | Out-Null
    }

    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | $Message"

    [System.IO.File]::AppendAllText(
        $CleanupLog,
        $line + [Environment]::NewLine,
        [System.Text.UTF8Encoding]::new($true)
    )
}

function Remove-OldFiles {
    param(
        [string]$Path,
        [string]$Filter,
        [int]$DaysToKeep,
        [string]$Description
    )

    try {
        if (!(Test-Path $Path)) {
            Write-CleanupLog "${Description}: pasta não encontrada: $Path"
            return
        }

        $limitDate = (Get-Date).AddDays(-$DaysToKeep)

        $files = Get-ChildItem -Path $Path -Filter $Filter -File -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt $limitDate }

        $count = 0

        foreach ($file in $files) {
            try {
                Remove-Item $file.FullName -Force -ErrorAction Stop
                $count++
            }
            catch {
                Write-CleanupLog "Erro ao remover $($file.FullName): $($_.Exception.Message)"
            }
        }

        Write-CleanupLog "${Description}: $count arquivo(s) removido(s). Retenção: $DaysToKeep dia(s)."
    }
    catch {
        Write-CleanupLog "Erro geral em ${Description}: $($_.Exception.Message)"
    }
}

Write-CleanupLog "Iniciando limpeza do iVISION Agent."

Remove-OldFiles -Path $LogsPath -Filter "*.log" -DaysToKeep 30 -Description "Logs"
Remove-OldFiles -Path $DataPath -Filter "metrics-*.jsonl" -DaysToKeep 30 -Description "Métricas"
Remove-OldFiles -Path $DataPath -Filter "events-*.jsonl" -DaysToKeep 30 -Description "Eventos"
Remove-OldFiles -Path "$OutboxPath\reports" -Filter "relatorio-*.json" -DaysToKeep 15 -Description "Outbox de relatórios"

Write-CleanupLog "Limpeza finalizada."
