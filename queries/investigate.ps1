param([string]$DataPath = (Join-Path $PSScriptRoot '..\data\ssh_events.csv'))

. (Join-Path $PSScriptRoot '../lib/ssh-events.ps1')
$events = @(Read-SshEvents -Path $DataPath)

Write-Output 'TIMELINE (UTC)'
$events | Select-Object timestamp_utc,host,event,account,source_ip,session_id | Format-Table -AutoSize | Out-String | Write-Output

Write-Output 'HOST, ACCOUNT AND SOURCE SUMMARY'
$events | Group-Object -CaseSensitive -Property { $_.host.ToLowerInvariant() }, account, { $_.source_ip.ToLowerInvariant() } | ForEach-Object {
    $group = @($_.Group)
    [pscustomobject]@{
        host = $group[0].host
        account = $group[0].account
        source_ip = $group[0].source_ip
        failures = @($group | Where-Object event -eq 'failed').Count
        successes = @($group | Where-Object event -eq 'success').Count
        first_utc = $group[0].timestamp_utc
        last_utc = $group[-1].timestamp_utc
    }
} | Format-Table -AutoSize | Out-String | Write-Output

Write-Output 'SUCCESS EVENTS (prior 5 minutes, same host, account and source)'
Get-SshSuccessCorrelation -Events $events -WindowMinutes 5 |
    Format-Table success_utc,host,account,source_ip,failure_count,session_id -AutoSize |
    Out-String -Width 180
