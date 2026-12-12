param(
    [string]$DataPath = (Join-Path $PSScriptRoot '..\data\ssh_events.csv'),
    [ValidateRange(1, 2147483647)][int]$Threshold = 5,
    [ValidateRange(1, 525600)][int]$WindowMinutes = 5
)

. (Join-Path $PSScriptRoot '../lib/ssh-events.ps1')
$events = @(Read-SshEvents -Path $DataPath)
Get-SshSuccessCorrelation -Events $events -WindowMinutes $WindowMinutes |
    Where-Object failure_count -ge $Threshold |
    Select-Object @{Name = 'alert'; Expression = { 'repeated_failures_then_success' }}, *
