# iVISION Agent Common Functions v5 - Daily Only

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$BasePath = "C:\iVISION-Agent"
$ConfigPath = "$BasePath\config.json"
$LogsPath = "$BasePath\logs"
$DataPath = "$BasePath\data"
$OutboxPath = "$BasePath\outbox"

foreach ($p in @($LogsPath, $DataPath, $OutboxPath, "$OutboxPath\reports")) {
    if (!(Test-Path $p)) {
        New-Item -ItemType Directory -Path $p -Force | Out-Null
    }
}

$config = Get-Content $ConfigPath -Encoding UTF8 | ConvertFrom-Json

$Today = Get-Date -Format "yyyy-MM-dd"
$MetricsFile = "$DataPath\metrics-$Today.jsonl"
$EventsFile = "$DataPath\events-$Today.jsonl"

$StatusLog = "$LogsPath\status.log"
$AlertsLog = "$LogsPath\alerts.log"
$ResetsLog = "$LogsPath\resets.log"
$ErrorsLog = "$LogsPath\errors.log"
$ApiLog = "$LogsPath\api.log"

function Write-Utf8Append {
    param([string]$Path, [string]$Content)
    [System.IO.File]::AppendAllText(
        $Path,
        $Content + [Environment]::NewLine,
        [System.Text.UTF8Encoding]::new($true)
    )
}

function Write-Utf8Set {
    param([string]$Path, [string]$Content)
    [System.IO.File]::WriteAllText(
        $Path,
        $Content,
        [System.Text.UTF8Encoding]::new($true)
    )
}

function Write-Log {
    param([string]$Path, [string]$Message)
    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | $Message"
    Write-Utf8Append -Path $Path -Content $line
}

function Write-JsonLine {
    param([string]$Path, [object]$Object)
    $json = $Object | ConvertTo-Json -Depth 12 -Compress
    Write-Utf8Append -Path $Path -Content $json
}

function Get-AnyDeskId {
    try {
        $path = "C:\ProgramData\AnyDesk\system.conf"
        if (Test-Path $path) {
            $result = Get-Content $path -Encoding UTF8 | Select-String "ad.anynet.id"
            if ($result) {
                return (($result -split "=")[1]).Trim()
            }
        }
        return $env:COMPUTERNAME
    }
    catch {
        return $env:COMPUTERNAME
    }
}

$AnyDeskId = Get-AnyDeskId
$TowerId = $AnyDeskId
$TowerName = $AnyDeskId

function Write-OperationalLog {
    param([string]$Type, [string]$Message)

    $date = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = @"
[$date]
Torre: $TowerName
Hostname: $env:COMPUTERNAME
AnyDesk: $AnyDeskId

$Message
--------------------------------------------------

"@

    switch ($Type) {
        "STATUS" { Write-Utf8Append -Path $StatusLog -Content $line }
        "ALERT"  { Write-Utf8Append -Path $AlertsLog -Content $line }
        "RESET"  { Write-Utf8Append -Path $ResetsLog -Content $line }
        "ERROR"  { Write-Utf8Append -Path $ErrorsLog -Content $line }
        default  { Write-Utf8Append -Path $StatusLog -Content $line }
    }
}

function Send-TelegramAlert {
    param([string]$Message)

    try {
        if ([string]::IsNullOrWhiteSpace($config.TelegramBotToken) -or [string]::IsNullOrWhiteSpace($config.TelegramChatId)) {
            return
        }

        $uri = "https://api.telegram.org/bot$($config.TelegramBotToken)/sendMessage"
        $payload = @{
            chat_id = $config.TelegramChatId
            text = $Message
        } | ConvertTo-Json -Compress

        Invoke-RestMethod `
            -Uri $uri `
            -Method Post `
            -ContentType "application/json; charset=utf-8" `
            -Body ([System.Text.Encoding]::UTF8.GetBytes($payload)) | Out-Null
    }
    catch {
        Write-OperationalLog "ERROR" "Falha ao enviar Telegram.`nErro: $($_.Exception.Message)"
    }
}

function Add-Event {
    param(
        [string]$Tipo,
        [string]$Descricao,
        [string]$Severidade = "info",
        [nullable[int]]$DuracaoMinutos = $null
    )

    $event = [ordered]@{
        tipo = $Tipo
        hora = (Get-Date -Format "HH:mm")
        descricao = $Descricao
        severidade = $Severidade
    }

    if ($null -ne $DuracaoMinutos) {
        $event["duracao_minutos"] = $DuracaoMinutos
    }

    Write-JsonLine -Path $EventsFile -Object $event
}

function Disable-UsbPowerSaving {
    try {
        $usbSubGroup = "2a737441-1930-4402-8d77-b2bebba308a3"
        $usbSelectiveSuspend = "48e6b7a6-50f5-4782-a5d4-53bb8f07e226"

        powercfg /SETACVALUEINDEX SCHEME_CURRENT $usbSubGroup $usbSelectiveSuspend 0 2>$null | Out-Null
        powercfg /SETDCVALUEINDEX SCHEME_CURRENT $usbSubGroup $usbSelectiveSuspend 0 2>$null | Out-Null
        powercfg /SETACTIVE SCHEME_CURRENT 2>$null | Out-Null
    }
    catch {
        Write-OperationalLog "ERROR" "Erro ao desabilitar economia USB.`nErro: $($_.Exception.Message)"
        Add-Event -Tipo "erro_agente" -Descricao "Erro ao desabilitar economia USB: $($_.Exception.Message)" -Severidade "media"
    }
}

function Get-CpuUsagePercent {
    try {
        $cpu = Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average
        if ($null -eq $cpu.Average) { return $null }
        return [math]::Round($cpu.Average, 2)
    }
    catch {
        return $null
    }
}

function Get-MemoryInfo {
    try {
        $os = Get-CimInstance Win32_OperatingSystem
        $totalMb = [math]::Round($os.TotalVisibleMemorySize / 1024, 2)
        $freeMb = [math]::Round($os.FreePhysicalMemory / 1024, 2)
        $usedPct = if ($totalMb -gt 0) {
            [math]::Round((($totalMb - $freeMb) / $totalMb) * 100, 2)
        }
        else {
            $null
        }

        return @{
            total_mb = $totalMb
            free_mb = $freeMb
            uso_pct = $usedPct
        }
    }
    catch {
        return @{
            total_mb = $null
            free_mb = $null
            uso_pct = $null
        }
    }
}

function Get-DiskFreeGb {
    try {
        $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
        return [math]::Round($disk.FreeSpace / 1GB, 2)
    }
    catch {
        return $null
    }
}

function Get-UptimeHours {
    try {
        $os = Get-CimInstance Win32_OperatingSystem
        $boot = $os.LastBootUpTime
        return [math]::Round(((Get-Date) - $boot).TotalHours, 2)
    }
    catch {
        return $null
    }
}

function Get-CpuTemperatureCelsius {
    try {
        $temps = Get-CimInstance -Namespace "root/wmi" -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop
        if (!$temps) {
            return $null
        }

        $values = @()
        foreach ($t in $temps) {
            if ($t.CurrentTemperature) {
                $c = [math]::Round(($t.CurrentTemperature / 10) - 273.15, 2)
                if ($c -gt 0 -and $c -lt 130) {
                    $values += $c
                }
            }
        }

        if ($values.Count -eq 0) {
            return $null
        }

        return [math]::Round(($values | Measure-Object -Average).Average, 2)
    }
    catch {
        return $null
    }
}

function Get-Cameras {

    try {

        $regex = $config.CameraNameRegex
        $ignore = $config.IgnoreDeviceRegex

        $devices = Get-PnpDevice | Where-Object {

            (
                $_.Class -eq "Camera" -or
                $_.Class -eq "Image"
            ) -and
            $_.FriendlyName -match $regex -and
            $_.FriendlyName -notmatch $ignore
        }

        return @(
            $devices |
            Sort-Object FriendlyName, InstanceId -Unique
        )
    }
    catch {

        Write-OperationalLog `
            "ERROR" `
            "Erro ao consultar câmeras.`nErro: $($_.Exception.Message)"

        Add-Event `
            -Tipo "erro_agente" `
            -Descricao "Erro ao consultar câmeras: $($_.Exception.Message)" `
            -Severidade "media"

        return @()
    }
}

function Invoke-AgentApi {
    param(
        [string]$Endpoint,
        [object]$Payload,
        [string]$OutboxFolder,
        [string]$Prefix
    )

    if ([string]::IsNullOrWhiteSpace($config.ApiBaseUrl) -or $config.ApiBaseUrl -match "SEU_DOMINIO") {
        Write-Log -Path $ApiLog -Message "API não configurada. Payload não enviado: $Endpoint"
        return $false
    }

    if ([string]::IsNullOrWhiteSpace($config.TowerApiKey) -or $config.TowerApiKey -match "COLE_A_API_KEY") {
        Write-Log -Path $ApiLog -Message "TowerApiKey não configurada. Payload não enviado: $Endpoint"
        return $false
    }

    $uri = "$($config.ApiBaseUrl.TrimEnd('/'))$Endpoint"
    $json = $Payload | ConvertTo-Json -Depth 12

    try {
        $headers = @{
            "X-API-Key" = $config.TowerApiKey
        }

        $response = Invoke-RestMethod `
            -Uri $uri `
            -Method Post `
            -Headers $headers `
            -ContentType "application/json; charset=utf-8" `
            -Body ([System.Text.Encoding]::UTF8.GetBytes($json)) `
            -TimeoutSec 25

        Write-Log -Path $ApiLog -Message "POST $Endpoint enviado. HTTP $($response.StatusCode)"
        return $true
    }
    catch {
        Write-Log -Path $ApiLog -Message "Falha POST $Endpoint. Salvando em outbox. Erro: $($_.Exception.Message)"

        if (!(Test-Path $OutboxFolder)) {
            New-Item -ItemType Directory -Path $OutboxFolder -Force | Out-Null
        }

        if ($Prefix -eq "relatorio") {
            $reportDate = if ($Payload.data) {
                $Payload.data
            }
            else {
                Get-Date -Format "yyyy-MM-dd"
            }

            $file = Join-Path $OutboxFolder "relatorio-$reportDate.json"
        }
        else {
            $file = Join-Path $OutboxFolder "$Prefix-$(Get-Date -Format 'yyyyMMdd-HHmmss-fff').json"
        }

        Write-Utf8Set -Path $file -Content $json
        return $false
    }
}

function Retry-Outbox {
    param(
        [string]$Folder,
        [string]$Endpoint,
        [string]$Prefix
    )

    if (!(Test-Path $Folder)) {
        return
    }

    $files = @(Get-ChildItem $Folder -Filter "$Prefix-*.json" -ErrorAction SilentlyContinue)

    if ($files.Count -eq 0) {
        return
    }

    # Para relatórios, evita duplicidade: envia apenas o arquivo mais recente por data do relatório.
    # Arquivos antigos duplicados do mesmo dia são removidos para não gerar dois registros no banco.
    if ($Prefix -eq "relatorio") {
        $selectedFiles = @()
        $groups = @{}

        foreach ($file in $files) {
            try {
                $json = Get-Content $file.FullName -Encoding UTF8 -Raw
                $payload = $json | ConvertFrom-Json
                $reportDate = if ($payload.data) { [string]$payload.data } else { $file.BaseName }

                if (-not $groups.ContainsKey($reportDate)) {
                    $groups[$reportDate] = @()
                }

                $groups[$reportDate] += $file
            }
            catch {
                Write-Log -Path $ApiLog -Message "Erro ao ler outbox $($file.Name): $($_.Exception.Message)"
            }
        }

        foreach ($key in $groups.Keys) {
            $latest = @($groups[$key] | Sort-Object LastWriteTime -Descending | Select-Object -First 1)[0]
            $selectedFiles += $latest

            $duplicates = @($groups[$key] | Where-Object { $_.FullName -ne $latest.FullName })
            foreach ($dup in $duplicates) {
                Remove-Item $dup.FullName -Force -ErrorAction SilentlyContinue
                Write-Log -Path $ApiLog -Message "Outbox duplicado removido: $($dup.Name)"
            }
        }

        $files = @($selectedFiles | Sort-Object CreationTime | Select-Object -First 5)
    }
    else {
        $files = @($files | Sort-Object CreationTime | Select-Object -First 5)
    }

    foreach ($file in $files) {
        try {
            $json = Get-Content $file.FullName -Encoding UTF8 -Raw
            $payload = $json | ConvertFrom-Json

            $ok = Invoke-AgentApi -Endpoint $Endpoint -Payload $payload -OutboxFolder $Folder -Prefix $Prefix

            if ($ok) {
                Remove-Item $file.FullName -Force -ErrorAction SilentlyContinue
            }
        }
        catch {
            Write-Log -Path $ApiLog -Message "Erro ao processar outbox $($file.Name): $($_.Exception.Message)"
        }
    }
}

function Get-TowerSnapshot {
    Disable-UsbPowerSaving

    $cpu = Get-CpuUsagePercent
    $memory = Get-MemoryInfo
    $diskFreeGb = Get-DiskFreeGb
    $uptimeHours = Get-UptimeHours
    $tempCpu = Get-CpuTemperatureCelsius
    $cameras = Get-Cameras

    $cameraNames = @($cameras | Select-Object -ExpandProperty FriendlyName -Unique)
    $okCameras = @(
      $cameras | Where-Object {
        $_.Status -eq "OK"
      }
    )

    $disabledCameras = @(
        $cameras | Where-Object {
            $_.Status -match "Error|Unknown|Degraded|Disabled"
        }
    )

    if ($cameras.Count -eq 0) {
        $cameraStatus = "NOT_FOUND"
    }
    elseif ($disabledCameras.Count -gt 0) {
        $cameraStatus = "ERROR"
    }
    elseif ($okCameras.Count -gt 0) {
        $cameraStatus = "OK"
    }
    else {
        $cameraStatus = "UNKNOWN"
    }

    $overallStatus = "online"
    if ($cameraStatus -ne "OK") {
        $overallStatus = "com_problemas"
    }

    return [ordered]@{
        timestamp = (Get-Date).ToString("o")
        data = $Today
        anydesk = $AnyDeskId
        hostname = $env:COMPUTERNAME
        status = $overallStatus
        cpu_uso_pct = $cpu
        memoria_uso_pct = $memory.uso_pct
        memoria_livre_mb = $memory.free_mb
        disco_livre_gb = $diskFreeGb
        temperatura_cpu = $tempCpu
        uptime_horas = $uptimeHours
        camera_status = $cameraStatus
        cameras = $cameraNames
        _cameras_raw = $cameras
    }
}
