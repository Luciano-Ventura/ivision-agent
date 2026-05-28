# iVISION Agent - Guia Completo

## Objetivo

O iVISION Agent é um sistema local para monitoramento de torres com:

- watchdog de câmeras;
- recovery USB automático;
- cooldown de recovery;
- alertas Telegram;
- coleta de métricas;
- daily report;
- retry automático;
- limpeza automática;
- validação de configuração;
- atualização automática via GitHub.

---

# Estrutura local recomendada

```txt
C:\iVISION-Agent
├── common.ps1
├── ivision-watchdog.ps1
├── daily-report.ps1
├── retry-reports.ps1
├── cleanup.ps1
├── validate-config.ps1
├── updater.ps1
├── install-agent.ps1
├── uninstall-agent.ps1
├── install-utils-tasks.ps1
├── install-updater-task.ps1
├── config.json
├── README.txt
├── logs\
├── data\
├── outbox\
└── backup\
```

---

# Estrutura GitHub

```txt
ivision-agent/
├── release/
│   └── ivision-agent.zip
├── scripts/
│   ├── common.ps1
│   ├── ivision-watchdog.ps1
│   ├── daily-report.ps1
│   ├── retry-reports.ps1
│   ├── cleanup.ps1
│   ├── validate-config.ps1
│   ├── updater.ps1
│   ├── install-agent.ps1
│   ├── uninstall-agent.ps1
│   ├── install-utils-tasks.ps1
│   └── install-updater-task.ps1
├── config.example.json
├── version.json
└── README.md
```

---

# Como criar o repositório no GitHub

## 1. Criar repositório

Nome sugerido:

```txt
ivision-agent
```

Tipo:

```txt
Private
```

---

## 2. Criar pasta release

No GitHub:

```txt
Add file
→ Create new file
```

Nome:

```txt
release/.gitkeep
```

Commit.

---

## 3. Criar pasta scripts

Mesmo processo:

```txt
scripts/.gitkeep
```

Commit.

---

## 4. Upload dos scripts

Enviar para:

```txt
scripts/
```

Arquivos:

```txt
common.ps1
ivision-watchdog.ps1
daily-report.ps1
retry-reports.ps1
cleanup.ps1
validate-config.ps1
updater.ps1
install-agent.ps1
uninstall-agent.ps1
install-utils-tasks.ps1
install-updater-task.ps1
README.txt
```

---

# O que NÃO enviar para o GitHub

NÃO enviar:

```txt
config.json
logs\
data\
outbox\
backup\
```

Porque cada torre possui:

- API Key própria;
- cooldown próprio;
- logs próprios;
- recovery-state próprio;
- métricas próprias.

---

# config.example.json

Criar na raiz do GitHub:

```txt
config.example.json
```

Conteúdo:

```json
{
  "AgentVersion": "1.0.0",

  "ApiBaseUrl": "https://SEU-DOMINIO/api/v1",
  "TowerApiKey": "COLE_A_API_KEY",

  "ExpectedCameraCount": 3,

  "TelegramBotToken": "",
  "TelegramChatId": "",

  "DailyReportHour": "18:00",
  "DailyReportEndpoint": "/torre/relatorio",

  "CameraNameRegex": "Logitech|Logi|Webcam|Camera|USB Video|HD Pro|BRIO|C920|C922|C930",

  "IgnoreDeviceRegex": "Microphone|HP|LaserJet|Printer|Scanner|Fax|WSD|eSCL",

  "Thresholds": {
    "CpuHighPercent": 90,
    "RamHighPercent": 90,
    "TemperatureHighCelsius": 85,
    "DiskLowGb": 10
  },

  "Recovery": {
    "MaxAttempts": 3,
    "CooldownMinutes": 60
  },

  "Update": {
    "Enabled": false,
    "CheckEveryHours": 6,
    "VersionUrl": ""
  }
}
```

---

# version.json

Criar na raiz do GitHub:

```txt
version.json
```

Exemplo:

```json
{
  "version": "1.0.1",
  "zipUrl": "https://raw.githubusercontent.com/SEU-USUARIO/ivision-agent/main/release/ivision-agent.zip",
  "sha256": "",
  "notes": "Correções no watchdog e cooldown"
}
```

Trocar:

```txt
SEU-USUARIO
```

pelo usuário do GitHub.

---

# Como criar o ZIP da release

Selecionar os arquivos do agente:

```txt
common.ps1
ivision-watchdog.ps1
daily-report.ps1
retry-reports.ps1
cleanup.ps1
validate-config.ps1
updater.ps1
install-agent.ps1
uninstall-agent.ps1
install-utils-tasks.ps1
install-updater-task.ps1
README.txt
```

Depois:

```txt
Botão direito
→ Enviar para
→ Pasta compactada
```

Nome:

```txt
ivision-agent.zip
```

Upload em:

```txt
release/
```

---

# Como funciona o updater

## Fluxo

```txt
1. Torre consulta version.json
2. Compara AgentVersion
3. Se houver nova versão:
   - baixa ZIP
   - cria backup
   - atualiza scripts
   - preserva config/logs/data/outbox
   - atualiza AgentVersion
```

---

# O que o updater atualiza

Pode atualizar:

```txt
common.ps1
ivision-watchdog.ps1
daily-report.ps1
retry-reports.ps1
cleanup.ps1
validate-config.ps1
updater.ps1
install-agent.ps1
uninstall-agent.ps1
install-utils-tasks.ps1
install-updater-task.ps1
README.txt
```

---

# O que o updater preserva

NUNCA sobrescreve:

```txt
config.json
logs\
data\
outbox\
backup\
```

---

# Instalação local da torre

## 1. Criar pasta

```txt
C:\iVISION-Agent
```

---

## 2. Copiar scripts

Copiar todos os `.ps1`.

---

## 3. Criar config.json

Usar config.example.json como base.

---

## 4. Validar config

```powershell
powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\validate-config.ps1
```

---

## 5. Instalar tarefas

### Agente principal

```powershell
powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\install-agent.ps1
```

### Cleanup + validate

```powershell
powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\install-utils-tasks.ps1
```

### Updater

```powershell
powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\install-updater-task.ps1
```

---

# Tarefas esperadas

```txt
iVISION Local Watchdog
iVISION Daily Report
iVISION Retry Reports
iVISION Cleanup
iVISION Validate Config
iVISION Agent Updater
```

Conferir:

```powershell
Get-ScheduledTask | Where-Object {$_.TaskName -like "*iVISION*"}
```

---

# Como testar o watchdog

```powershell
powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\ivision-watchdog.ps1
```

---

# Como testar o daily report

```powershell
powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\daily-report.ps1
```

---

# Como testar o updater

```powershell
powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\updater.ps1
```

---

# Logs

## Pasta

```txt
C:\iVISION-Agent\logs
```

## Logs esperados

```txt
alerts.log
api.log
cleanup.log
daily-report.log
errors.log
resets.log
status.log
updater.log
validate-config.log
```

---

# Data

## Pasta

```txt
C:\iVISION-Agent\data
```

## Arquivos

```txt
metrics-YYYY-MM-DD.jsonl
events-YYYY-MM-DD.jsonl
recovery-state.json
```

---

# Outbox

## Pasta

```txt
C:\iVISION-Agent\outbox
```

## Objetivo

Guardar relatórios pendentes quando API estiver offline.

Retry automático:

```txt
iVISION Retry Reports
```

---

# Cooldown Recovery

## Objetivo

Evitar:

- loop infinito;
- flood Telegram;
- travamento USB;
- resets contínuos.

---

## Exemplo

```txt
08:00 tentativa 1
08:05 tentativa 2
08:10 tentativa 3
08:15 cooldown
09:15 nova tentativa
```

---

# Fluxo do watchdog

```txt
1. Verifica quantidade de câmeras
2. Se faltando:
   - alerta Telegram
   - registra evento
   - tenta reset USB
3. Valida novamente
4. Se falhar:
   - entra cooldown
5. Daily report consolida tudo
```

---

# Payload esperado do daily report

```json
{
  "anydesk": "1114381004",
  "data": "2026-05-28",
  "status_final": "online",
  "hardware": {},
  "camera": {},
  "alertas": {},
  "eventos": []
}
```

---

# Atualização futura

Quando houver nova versão:

```txt
1. altera scripts
2. cria novo ZIP
3. sobe release nova
4. altera version.json
5. torres atualizam automaticamente
```

---

# Objetivo final

Gerenciar 700+ torres com:

- atualização centralizada;
- monitoramento automático;
- recovery automático;
- observabilidade;
- retry;
- controle operacional;
- baixo custo operacional.
