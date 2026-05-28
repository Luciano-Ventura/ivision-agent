# iVISION Agent Daily Only v6

## Objetivo

Esta versão deixa a API recebendo SOMENTE o relatório diário consolidado e garante que o array eventos sempre venha preenchido, mesmo sem erro.

Durante o dia:
- A torre coleta dados localmente a cada 5 minutos.
- Gera logs locais.
- Registra eventos locais.
- Envia Telegram apenas em problema crítico.

Para a API:
- NÃO envia heartbeat.
- NÃO envia dados a cada 5 minutos.
- Envia apenas 1 relatório diário consolidado.

## Por que esse modelo?

Porque vocês querem saber o que aconteceu durante o dia sem sobrecarregar banco/API.

A torre funciona como uma "caixa-preta local".

## O que é coletado localmente

- CPU
- RAM
- Temperatura da CPU quando disponível
- Disco livre
- Uptime
- Câmeras Logitech
- Eventos de câmera
- Resets
- Alertas de CPU/RAM/temperatura/disco

## O que vai para API

Somente:

POST /api/v1/torre/relatorio

Header:

X-API-Key: <api_key_da_torre>

## Instalação

1. Extraia o ZIP.

Exemplo:

C:\ivision-agent-daily-only-v5

2. Abra PowerShell como Administrador.

3. Execute:

Set-ExecutionPolicy Bypass -Scope Process -Force

cd C:\ivision-agent-daily-only-v5

Get-ChildItem . -Recurse | Unblock-File

.\install-agent.ps1

## Configuração

Edite:

C:\iVISION-Agent\config.json

Exemplo:

{
  "ApiBaseUrl": "https://seudominio.com/api/v1",
  "TowerApiKey": "API_KEY_DA_TORRE",
  "DailyReportHour": "18:00"
}

## Tarefas criadas

iVISION Local Watchdog
- a cada 5 minutos
- coleta dados localmente
- não envia API

iVISION Daily Report
- 1 vez ao dia
- envia o relatório consolidado para API

## Testes manuais

Coleta local:

powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\ivision-watchdog.ps1

Relatório diário:

powershell -ExecutionPolicy Bypass -File C:\iVISION-Agent\daily-report.ps1

## Logs

C:\iVISION-Agent\logs

status.log
alerts.log
resets.log
errors.log
api.log
daily-report.log

## Dados locais

C:\iVISION-Agent\data

metrics-YYYY-MM-DD.jsonl
events-YYYY-MM-DD.jsonl

## Outbox

C:\iVISION-Agent\outbox\reports

Se a API falhar, o relatório fica salvo aqui e será reenviado depois.

## Importante

Esta versão NÃO tem heartbeat para API.
Esta versão NÃO monitora iVISION.exe.
Esta versão NÃO monitora internet.


## Alteração v6

O campo `eventos` agora sempre terá pelo menos 3 eventos informativos:

- `resumo_operacional`
- `metricas_hardware`
- `status_camera`

Exemplo:

```json
{
  "tipo": "metricas_hardware",
  "hora": "18:00",
  "descricao": "CPU média: 33.46% | CPU máxima: 52.93% | RAM média: 41.87% | RAM máxima: 55.49% | Temperatura média: 27.85°C | Temperatura máxima: 27.85°C | Disco livre: 375.88 GB | Uptime: 2.93h",
  "severidade": "info"
}
```

Os valores dos campos principais também são enviados como string para facilitar conversão no backend.
