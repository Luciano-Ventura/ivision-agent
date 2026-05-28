# iVISION Agent Updater
# Salve como: C:\iVISION-Agent\updater.ps1
# Objetivo:
# - Consultar version.json no GitHub
# - Comparar com AgentVersion local
# - Baixar ZIP novo
# - Atualizar scripts
# - Preservar config.json, logs, data e outbox

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$BasePath = "C:\iVISION-Agent"
$ConfigPath = "$BasePath\config.json"
$LogsPath = "$BasePath\logs"
$TempPath = "$BasePath\update-temp"
$BackupPath = "$BasePath\backup"
$UpdaterLog = "$LogsPath\updater.log"

function Write-UpdaterLog {
    param([string]$Message)

    if (!(Test-Path $LogsPath)) {
        New-Item -ItemType Directory -Path $LogsPath -Force | Out-Null
    }

    $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | $Message"

    [System.IO.File]::AppendAllText(
        $UpdaterLog,
        $line + [Environment]::NewLine,
        [System.Text.UTF8Encoding]::new($true)
    )
}

function Compare-Version {
    param(
        [string]$LocalVersion,
        [string]$RemoteVersion
    )

    try {
        $local = [version]$LocalVersion
        $remote = [version]$RemoteVersion

        if ($remote -gt $local) {
            return $true
        }

        return $false
    }
    catch {
        Write-UpdaterLog "Erro ao comparar versões. Local: $LocalVersion | Remota: $RemoteVersion | Erro: $($_.Exception.Message)"
        return $false
    }
}

function Get-FileSha256 {
    param([string]$Path)

    try {
        return (Get-FileHash -Path $Path -Algorithm SHA256).Hash.ToLower()
    }
    catch {
        return $null
    }
}

function Update-ConfigVersion {
    param([string]$NewVersion)

    try {
        $configRaw = Get-Content $ConfigPath -Encoding UTF8 -Raw
        $config = $configRaw | ConvertFrom-Json

        $config.AgentVersion = $NewVersion

        $json = $config | ConvertTo-Json -Depth 10

        [System.IO.File]::WriteAllText(
            $ConfigPath,
            $json,
            [System.Text.UTF8Encoding]::new($true)
        )

        Write-UpdaterLog "AgentVersion atualizado no config.json para $NewVersion."
    }
    catch {
        Write-UpdaterLog "Erro ao atualizar AgentVersion no config.json: $($_.Exception.Message)"
    }
}

function Backup-CurrentScripts {
    try {
        if (!(Test-Path $BackupPath)) {
            New-Item -ItemType Directory -Path $BackupPath -Force | Out-Null
        }

        $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
        $backupFolder = Join-Path $BackupPath $stamp
        New-Item -ItemType Directory -Path $backupFolder -Force | Out-Null

        $filesToBackup = @(
            "common.ps1",
            "ivision-watchdog.ps1",
            "daily-report.ps1",
            "retry-reports.ps1",
            "cleanup.ps1",
            "validate-config.ps1",
            "updater.ps1",
            "install-agent.ps1",
            "uninstall-agent.ps1"
        )

        foreach ($file in $filesToBackup) {
            $source = Join-Path $BasePath $file
            if (Test-Path $source) {
                Copy-Item $source (Join-Path $backupFolder $file) -Force
            }
        }

        Write-UpdaterLog "Backup criado em $backupFolder."
        return $backupFolder
    }
    catch {
        Write-UpdaterLog "Erro ao criar backup: $($_.Exception.Message)"
        return $null
    }
}

function Copy-NewScripts {
    param([string]$ExtractedPath)

    $filesToUpdate = @(
        "common.ps1",
        "ivision-watchdog.ps1",
        "daily-report.ps1",
        "retry-reports.ps1",
        "cleanup.ps1",
        "validate-config.ps1",
        "updater.ps1",
        "install-agent.ps1",
        "uninstall-agent.ps1",
        "README.txt"
    )

    foreach ($file in $filesToUpdate) {
        $source = Join-Path $ExtractedPath $file
        $dest = Join-Path $BasePath $file

        if (Test-Path $source) {
            Copy-Item $source $dest -Force
            Write-UpdaterLog "Atualizado: $file"
        }
        else {
            Write-UpdaterLog "Arquivo não encontrado no pacote, ignorado: $file"
        }
    }
}

Write-UpdaterLog "Iniciando verificação de atualização."

if (!(Test-Path $ConfigPath)) {
    Write-UpdaterLog "config.json não encontrado. Abortando update."
    exit 1
}

try {
    $config = Get-Content $ConfigPath -Encoding UTF8 -Raw | ConvertFrom-Json
}
catch {
    Write-UpdaterLog "config.json inválido. Abortando update. Erro: $($_.Exception.Message)"
    exit 1
}

if ($null -eq $config.Update -or $config.Update.Enabled -ne $true) {
    Write-UpdaterLog "Update desabilitado no config.json."
    exit 0
}

if ([string]::IsNullOrWhiteSpace($config.Update.VersionUrl)) {
    Write-UpdaterLog "Update.VersionUrl vazio. Abortando."
    exit 0
}

$localVersion = if ($config.AgentVersion) {
    [string]$config.AgentVersion
}
else {
    "0.0.0"
}

Write-UpdaterLog "Versão local: $localVersion"

try {
    $remoteInfo = Invoke-RestMethod `
        -Uri $config.Update.VersionUrl `
        -Method Get `
        -TimeoutSec 30
}
catch {
    Write-UpdaterLog "Erro ao consultar version.json: $($_.Exception.Message)"
    exit 1
}

if ([string]::IsNullOrWhiteSpace($remoteInfo.version) -or [string]::IsNullOrWhiteSpace($remoteInfo.zipUrl)) {
    Write-UpdaterLog "version.json inválido. Precisa conter version e zipUrl."
    exit 1
}

$remoteVersion = [string]$remoteInfo.version

Write-UpdaterLog "Versão remota: $remoteVersion"

$needsUpdate = Compare-Version -LocalVersion $localVersion -RemoteVersion $remoteVersion

if (-not $needsUpdate) {
    Write-UpdaterLog "Nenhuma atualização necessária."
    exit 0
}

Write-UpdaterLog "Atualização disponível: $localVersion -> $remoteVersion"

if (Test-Path $TempPath) {
    Remove-Item $TempPath -Recurse -Force -ErrorAction SilentlyContinue
}

New-Item -ItemType Directory -Path $TempPath -Force | Out-Null

$zipPath = Join-Path $TempPath "ivision-agent-update.zip"
$extractPath = Join-Path $TempPath "extracted"

try {
    Invoke-WebRequest `
        -Uri $remoteInfo.zipUrl `
        -OutFile $zipPath `
        -UseBasicParsing `
        -TimeoutSec 120

    Write-UpdaterLog "Pacote baixado: $zipPath"
}
catch {
    Write-UpdaterLog "Erro ao baixar pacote: $($_.Exception.Message)"
    exit 1
}

if ($remoteInfo.sha256) {
    $actualHash = Get-FileSha256 -Path $zipPath
    $expectedHash = ([string]$remoteInfo.sha256).ToLower()

    if ($actualHash -ne $expectedHash) {
        Write-UpdaterLog "SHA256 inválido. Esperado: $expectedHash | Atual: $actualHash"
        exit 1
    }

    Write-UpdaterLog "SHA256 validado com sucesso."
}
else {
    Write-UpdaterLog "version.json sem sha256. Pulando validação de hash."
}

try {
    Expand-Archive -Path $zipPath -DestinationPath $extractPath -Force
    Write-UpdaterLog "Pacote extraído."
}
catch {
    Write-UpdaterLog "Erro ao extrair pacote: $($_.Exception.Message)"
    exit 1
}

# Se o ZIP tiver uma pasta raiz única, entra nela automaticamente.
$packageRoot = $extractPath
$childrenDirs = @(Get-ChildItem $extractPath -Directory -ErrorAction SilentlyContinue)
$childrenFiles = @(Get-ChildItem $extractPath -File -ErrorAction SilentlyContinue)

if ($childrenDirs.Count -eq 1 -and $childrenFiles.Count -eq 0) {
    $packageRoot = $childrenDirs[0].FullName
}

$backup = Backup-CurrentScripts

if ($null -eq $backup) {
    Write-UpdaterLog "Backup falhou. Abortando atualização."
    exit 1
}

try {
    Copy-NewScripts -ExtractedPath $packageRoot
    Update-ConfigVersion -NewVersion $remoteVersion
    Write-UpdaterLog "Atualização concluída com sucesso para versão $remoteVersion."
}
catch {
    Write-UpdaterLog "Erro durante cópia dos arquivos: $($_.Exception.Message)"
    Write-UpdaterLog "Backup disponível em: $backup"
    exit 1
}

try {
    Remove-Item $TempPath -Recurse -Force -ErrorAction SilentlyContinue
}
catch {}

exit 0
