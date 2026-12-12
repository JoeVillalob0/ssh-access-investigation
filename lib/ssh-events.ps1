function Read-SshEvents {
    param([string]$Path)

    $rows = @(Import-Csv -LiteralPath $Path -ErrorAction Stop)
    if ($rows.Count -eq 0) { throw "No event rows in $Path" }

    $columns = @('timestamp_utc', 'host', 'event', 'account', 'source_ip', 'method', 'session_id')
    foreach ($column in $columns) {
        if ($column -notin $rows[0].PSObject.Properties.Name) {
            throw "Missing CSV column: $column"
        }
    }

    $culture = [Globalization.CultureInfo]::InvariantCulture
    $styles = [Globalization.DateTimeStyles]::AssumeUniversal
    $parsed = for ($index = 0; $index -lt $rows.Count; $index++) {
        $row = $rows[$index]
        foreach ($column in $columns[0..5]) {
            if ([string]::IsNullOrWhiteSpace($row.$column)) {
                throw "Empty field '$column' in event $($index + 1)"
            }
        }
        if ($row.event -cnotin @('failed', 'success', 'session_closed')) {
            throw "Unknown event type in event $($index + 1): $($row.event)"
        }
        $time = [datetimeoffset]::MinValue
        if (-not [datetimeoffset]::TryParseExact($row.timestamp_utc, "yyyy-MM-dd'T'HH:mm:ss'Z'", $culture, $styles, [ref]$time)) {
            throw "Expected a UTC timestamp (yyyy-MM-ddTHH:mm:ssZ) in event $($index + 1)"
        }
        $row | Add-Member -NotePropertyName time -NotePropertyValue $time -PassThru
    }
    $parsed | Sort-Object time
}

function Get-SshSuccessCorrelation {
    param([object[]]$Events, [int]$WindowMinutes)

    $failures = @($Events | Where-Object event -eq 'failed')
    foreach ($success in @($Events | Where-Object event -eq 'success')) {
        $windowStart = $success.time.AddMinutes(-$WindowMinutes)
        $prior = @($failures | Where-Object {
            $_.host -eq $success.host -and
            $_.account -ceq $success.account -and
            $_.source_ip -eq $success.source_ip -and
            $_.time -ge $windowStart -and $_.time -lt $success.time
        })
        $firstFailure = if ($prior.Count -gt 0) { $prior[0].timestamp_utc }
        [pscustomobject]@{
            host = $success.host
            account = $success.account
            source_ip = $success.source_ip
            failure_count = $prior.Count
            first_failure_utc = $firstFailure
            success_utc = $success.timestamp_utc
            session_id = $success.session_id
        }
    }
}
