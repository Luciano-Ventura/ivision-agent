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

$tempoLigadoHoras = if ($first -and $last) {
    [math]::Round((([datetime]$last.timestamp) - ([datetime]$first.timestamp)).TotalHours, 2)
}
else {
    $null
}

$cameraErrors = @(
    $events |
    Where-Object {
        $_.tipo -eq "erro_camera" -or
        $_.tipo -eq "camera_qtd_abaixo_esperado"
    }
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

$tempHigh = @(
    $events |
    Where-Object { $_.tipo -eq "temperatura_alta" }
)

$cpuHigh = @(
    $events |
    Where-Object { $_.tipo -eq "cpu_alta" }
)

$ramHigh = @(
    $events |
    Where-Object { $_.tipo -eq "memoria_alta" }
)

$statusFinal = "online"

if ($cameraErrors.Count -gt 0 -or $tempHigh.Count -gt 0) {
    $statusFinal = "com_problemas"
}

if ($metrics.Count -eq 0) {
    $statusFinal = "offline"
}

$lastCameras = @()

if ($last -and $last.cameras) {
    $lastCameras = @($last.cameras)
}

$cameraStatusLast = if ($last) {
    $last.camera_status
}
else {
    "UNKNOWN"
}

$cameraStatusFinal = "OK"

if ($cameraErrors.Count -gt 0 -or $resets.Count -gt 0) {
    $cameraStatusFinal = "WARNING"
}

if ($last -and $last.camera_status -ne "OK") {
    $cameraStatusFinal = "ERROR"
}

if ($metrics.Count -eq 0) {
    $cameraStatusFinal = "UNKNOWN"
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

# EVENTO INFORMATIVO PADRÃO DE CÂMERA
# Não duplica hardware. Serve apenas para timeline/status da câmera.
$eventosPayload += [ordered]@{
    tipo = "status_camera"
    hora = $ultimaAtividade
    descricao = "Status câmera: $cameraStatusFinal | Último status lido: $cameraStatusLast | Câmeras detectadas: $($lastCameras -join ', ') | Resets: $($resets.Count) | Erros: $($cameraErrors.Count)"
    severidade = "info"
}

$agentVersion = if ($config.AgentVersion) {
    [string]$config.AgentVersion
}
else {
    "0.0.0"
}

$payload = [ordered]@{
    anydesk = $AnyDeskId
    hostname = $env:COMPUTERNAME
    agent_version = $agentVersion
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

        # Tempo real de funcionamento da torre no dia.
        tempo_ligado_horas = $tempoLigadoHoras

        # Uptime do Windows desde o último boot. Não usar como tempo ligado do dia.
        uptime_windows_horas = if ($last) { [double]$last.uptime_horas } else { $null }
    }

    eventos = $eventosPayload
}

if ($lastCameras.Count -gt 0 -or $resets.Count -gt 0 -or $cameraErrors.Count -gt 0) {
    $payload["camera"] = [ordered]@{
        status_final = $cameraStatusFinal
        ultimo_status_lido = $cameraStatusLast
        cameras_detectadas = $lastCameras
        resets = $resets.Count
        erros = $cameraErrors.Count
        falhas_reset = @($events | Where-Object { $_.descricao -match "Falha ao resetar" -or $_.descricao -match "não recuperou" }).Count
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

# IMPORTANTE:
# O daily-report envia apenas o relatório atual.
# O reenvio de pendentes fica exclusivo do retry-reports.ps1 para evitar duplicidade.
Invoke-AgentApi `
    -Endpoint $endpoint `
    -Payload $payload `
    -OutboxFolder $ReportOutbox `
    -Prefix "relatorio" | Out-Null

$telegramSummary = @"
✅ Daily Report iVISION enviado

Torre: $AnyDeskId
Hostname: $env:COMPUTERNAME
Data: $Date
Versão agente: $agentVersion
Status final: $statusFinal

Primeira atividade: $primeiraAtividade
Última atividade: $ultimaAtividade
Tempo ligado no dia: $tempoLigadoHoras h

CPU média: $($payload.hardware.cpu_uso_pct_avg)%
CPU máxima: $($payload.hardware.cpu_uso_pct_max)%

RAM média: $($payload.hardware.memoria_uso_pct_avg)%
RAM máxima: $($payload.hardware.memoria_uso_pct_max)%

Temperatura média: $($payload.hardware.temperatura_cpu_avg)°C
Temperatura máxima: $($payload.hardware.temperatura_cpu_max)°C

Câmera: $cameraStatusFinal
Câmeras detectadas:
$($lastCameras -join "`n")

Eventos: $($payload.resumo.total_eventos)
"@

Send-TelegramAlert $telegramSummary
