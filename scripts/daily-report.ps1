. "C:\iVISION-Agent\common.ps1"

$ReportOutbox = "$OutboxPath\reports"

if (!(Test-Path $ReportOutbox)) {
    New-Item -ItemType Directory -Path $ReportOutbox -Force | Out-Null
}

$Date = Get-Date -Format "yyyy-MM-dd"
$MetricsFile = "$DataPath\metrics-$Date.jsonl"
$EventsFile = "$DataPath\events-$Date.jsonl"
$ReportFile = "$ReportOutbox\relatorio-$Date.json"
$DailyLog = "$LogsPath\daily-report.log"

function Append-ReportLog {
    param([string]$Message)
    Write-Log -Path $DailyLog -Message $Message
}

function Read-JsonLines {
    param([string]$Path)

    if (!(Test-Path $Path)) {
        return @()
    }

    $items = @()

    foreach ($line in Get-Content $Path -Encoding UTF8) {
        if (![string]::IsNullOrWhiteSpace($line)) {
            try {
                $items += ($line | ConvertFrom-Json)
            }
            catch {}
        }
    }

    return @($items)
}

function Avg-Field {
    param([array]$Items, [string]$Field)

    $values = @(
        $Items |
        ForEach-Object { $_.$Field } |
        Where-Object { $null -ne $_ -and $_ -ne "" }
    )

    if ($values.Count -eq 0) {
        return $null
    }

    return [math]::Round(
        ($values | Measure-Object -Average).Average,
        2
    )
}

function Max-Field {
    param([array]$Items, [string]$Field)

    $values = @(
        $Items |
        ForEach-Object { $_.$Field } |
        Where-Object { $null -ne $_ -and $_ -ne "" }
    )

    if ($values.Count -eq 0) {
        return $null
    }

    return [math]::Round(
        ($values | Measure-Object -Maximum).Maximum,
        2
    )
}

$metrics = Read-JsonLines -Path $MetricsFile
$events = Read-JsonLines -Path $EventsFile

$first = if ($metrics.Count -gt 0) {
    $metrics[0]
}
else {
    $null
}

$last = if ($metrics.Count -gt 0) {
    $metrics[$metrics.Count - 1]
}
else {
    $null
}

$primeiraAtividade = if ($first) {
    ([datetime]$first.timestamp).ToString("HH:mm")
}
else {
    (Get-Date).ToString("HH:mm")
}

$ultimaAtividade = if ($last) {
    ([datetime]$last.timestamp).ToString("HH:mm")
}
else {
    (Get-Date).ToString("HH:mm")
}

$cameraErrors = @(
    $events |
    Where-Object { $_.tipo -eq "erro_camera" }
)

$resets = @(
    $events |
    Where-Object {
        $_.tipo -eq "usb_reconectado" -or
        $_.descricao -match "Reset"
    }
)

$reboots = @(
    $events |
    Where-Object { $_.tipo -eq "reinicializacao" }
)

$statusFinal = "online"

if ($cameraErrors.Count -gt 0) {
    $statusFinal = "com_problemas"
}

if ($metrics.Count -eq 0) {
    $statusFinal = "offline"
}

$lastCameras = @()

if ($last -and $last.cameras) {
    $lastCameras = @($last.cameras)
}

$cameraStatus = if ($last) {
    $last.camera_status
}
else {
    "UNKNOWN"
}

$eventosPayload = @()

# EVENTOS REAIS
$eventosPayload += @(
    $events |
    ForEach-Object {

        $obj = [ordered]@{
            tipo = $_.tipo
            hora = $_.hora
            descricao = $_.descricao
            severidade = $_.severidade
        }

        if ($_.duracao_minutos) {
            $obj["duracao_minutos"] = $_.duracao_minutos
        }

        $obj
    }
)

# EVENTO INFORMATIVO PADRÃO
$eventosPayload += [ordered]@{
    tipo = "status_camera"
    hora = $ultimaAtividade
    descricao = "Status câmera: $cameraStatus"
    severidade = "info"
}

$payload = [ordered]@{
    anydesk = $AnyDeskId
    data = $Date
    status_final = $statusFinal

    resumo = [ordered]@{
        primeira_atividade = $primeiraAtividade
        ultima_atividade = $ultimaAtividade
        tempo_offline_minutos = 0
        total_reinicializacoes = $reboots.Count
        total_eventos = $eventosPayload.Count
    }

    hardware = [ordered]@{
        cpu_uso_pct_avg = Avg-Field -Items $metrics -Field "cpu_uso_pct"
        cpu_uso_pct_max = Max-Field -Items $metrics -Field "cpu_uso_pct"
        memoria_uso_pct_avg = Avg-Field -Items $metrics -Field "memoria_uso_pct"
        memoria_uso_pct_max = Max-Field -Items $metrics -Field "memoria_uso_pct"
        temperatura_cpu_avg = Avg-Field -Items $metrics -Field "temperatura_cpu"
        temperatura_cpu_max = Max-Field -Items $metrics -Field "temperatura_cpu"
        disco_livre_gb = if ($last) { [double]$last.disco_livre_gb } else { $null }
        uptime_horas = if ($last) { [double]$last.uptime_horas } else { $null }
    }

    eventos = $eventosPayload
}

if ($lastCameras.Count -gt 0 -or $resets.Count -gt 0 -or $cameraErrors.Count -gt 0) {
    $payload["camera"] = [ordered]@{
        status_final = $cameraStatus
        cameras_detectadas = $lastCameras
        resets = $resets.Count
        erros = $cameraErrors.Count
        falhas_reset = @($events | Where-Object { $_.descricao -match "Falha ao resetar" }).Count
    }
}

if ($cpuHigh.Count -gt 0 -or $ramHigh.Count -gt 0 -or $tempHigh.Count -gt 0) {
    $payload["alertas"] = [ordered]@{
        cpu_alta = $cpuHigh.Count
        memoria_alta = $ramHigh.Count
        temperatura_alta = $tempHigh.Count
    }
}

$json = $payload | ConvertTo-Json -Depth 12

Write-Utf8Set -Path $ReportFile -Content $json

Append-ReportLog "Relatório gerado: $ReportFile"

$endpoint = if ($config.DailyReportEndpoint) {
    $config.DailyReportEndpoint
}
else {
    "/torre/relatorio"
}

Retry-Outbox `
    -Folder $ReportOutbox `
    -Endpoint $endpoint `
    -Prefix "relatorio"

Invoke-AgentApi `
    -Endpoint $endpoint `
    -Payload $payload `
    -OutboxFolder $ReportOutbox `
    -Prefix "relatorio" | Out-Null