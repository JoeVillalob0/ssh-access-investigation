$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$detector = Join-Path $root 'detection/detect.ps1'
$events = @(Import-Csv -LiteralPath (Join-Path $root 'data/ssh_events.csv'))
$fixture = [IO.Path]::GetTempFileName()

try {
    foreach ($case in @('deploy', 'ana')) {
        $events | Where-Object account -eq $case | Export-Csv -LiteralPath $fixture
        $alerts = @(& $detector -DataPath $fixture)
        if ($case -eq 'deploy') {
            if ($alerts.Count -ne 1 -or $alerts[0].account -cne 'deploy' -or
                $alerts[0].failure_count -ne 6 -or $alerts[0].session_id -cne 'S-104') {
                throw 'Expected one deploy alert with six failures and session S-104'
            }
        } elseif ($alerts.Count -ne 0) {
            throw 'Expected no alert for two user errors'
        }
        Write-Output "PASS $case : $($alerts.Count) alert(s)"
    }

    @'
timestamp_utc,host,event,account,source_ip,method,session_id
2026-11-26T09:05:00Z,srv-portfolio-01,success,deploy,192.0.2.44,password,S-test
2026-11-26T09:00:00Z,srv-portfolio-01,failed,deploy,192.0.2.44,password,
2026-11-26T08:59:59Z,srv-portfolio-01,failed,deploy,192.0.2.44,password,
2026-11-26T09:04:59Z,other-host,failed,deploy,192.0.2.44,password,
2026-11-26T09:04:59Z,srv-portfolio-01,failed,Deploy,192.0.2.44,password,
2026-11-26T09:04:59Z,srv-portfolio-01,failed,deploy,203.0.113.1,password,
2026-11-26T09:05:00Z,srv-portfolio-01,failed,deploy,192.0.2.44,password,
2026-11-26T09:05:01Z,srv-portfolio-01,failed,deploy,192.0.2.44,password,
'@ | Set-Content -LiteralPath $fixture -Encoding ascii
    $alerts = @(& $detector -DataPath $fixture -Threshold 1)
    if ($alerts.Count -ne 1 -or $alerts[0].failure_count -ne 1 -or
        $alerts[0].first_failure_utc -cne '2026-11-26T09:00:00Z') {
        throw 'Expected only the failure exactly five minutes before success'
    }
    Write-Output 'PASS window and isolation: boundary included, other events excluded'

    $broken = (Get-Content -LiteralPath $fixture -Raw).Replace('2026-11-26T09:05:00Z', 'invalid')
    Set-Content -LiteralPath $fixture -Value $broken -Encoding ascii
    $rejected = $false
    try { & $detector -DataPath $fixture | Out-Null }
    catch {
        if ($_.Exception.Message -notlike 'Expected a UTC timestamp*') { throw }
        $rejected = $true
    }
    if (-not $rejected) { throw 'Expected invalid timestamps to be rejected' }
    Write-Output 'PASS invalid timestamp rejected'
} finally {
    Remove-Item -LiteralPath $fixture
}
