. "C:\iVISION-Agent\common.ps1"

$ReportOutbox = "$OutboxPath\reports"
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