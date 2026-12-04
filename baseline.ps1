<#
baseline.ps1 - an idle memory reading: a handful of samples a minute apart, medians at the end.
Companion to "What survived four months: a Windows 11 trim, re-audited". Read-only. Writes nothing.

For a real baseline: reboot, sign in, open nothing, wait ten minutes, then

    powershell -NoProfile -ExecutionPolicy Bypass -File .\baseline.ps1

If you can't reboot, list the process names of what you have open and it will report them
separately from everything else (names as Task Manager's Details tab shows them, without .exe):

    .\baseline.ps1 -Mine chrome, Code, WindowsTerminal, pwsh, conhost

    -Samples <n>          how many samples (default 5)
    -IntervalSeconds <n>  seconds between samples (default 60)

"In use" is the memory Windows can see minus what it reports as available. Working set and
private bytes are summed over processes; shared pages are counted once per process, so the
working-set totals run high. Windows PowerShell 5.1 and PowerShell 7; no admin needed.
#>
[CmdletBinding()]
param(
    [int]$Samples = 5,
    [int]$IntervalSeconds = 60,
    [string[]]$Mine = @()
)

$ErrorActionPreference = 'Stop'
if ($Samples -lt 1) { $Samples = 1 }
# "-Mine a,b" arrives as one string when the script is started with -File, so split it here
$Mine = @($Mine | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })

function Get-Median($values) {
    $s = @($values | Sort-Object)
    $s[[int][math]::Floor(($s.Count - 1) / 2)]
}

$os = Get-CimInstance Win32_OperatingSystem
$visible = [math]::Round($os.TotalVisibleMemorySize / 1KB)
'Up for {0:N1} hours. Windows sees {1:N0} MB. {2} sample(s), {3} s apart.' -f ((Get-Date) - $os.LastBootUpTime).TotalHours, $visible, $Samples, $IntervalSeconds
if ($Mine.Count -gt 0) { 'Counting these as yours: ' + ($Mine -join ', ') }
''
'{0,-9} {1,8} {2,8} {3,9} {4,8} {5,8} {6,6} {7,9} {8,9} {9,6} {10,9} {11,9}' -f 'time', 'in use', 'avail', 'commit', 'nonpaged', 'paged', 'yours', 'WS', 'private', 'rest', 'WS', 'private'

$rows = @()
for ($i = 1; $i -le $Samples; $i++) {
    $p = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory
    $all = @(Get-Process)
    $m = @($all | Where-Object { $Mine -contains $_.ProcessName })
    $r = @($all | Where-Object { $Mine -notcontains $_.ProcessName })
    $mw = [double]0; $mp = [double]0; foreach ($x in $m) { $mw += $x.WorkingSet64; $mp += $x.PrivateMemorySize64 }
    $rw = [double]0; $rp = [double]0; foreach ($x in $r) { $rw += $x.WorkingSet64; $rp += $x.PrivateMemorySize64 }
    $row = New-Object psobject -Property @{
        InUse = [int]($visible - [double]$p.AvailableMBytes); Avail = [int]$p.AvailableMBytes
        Commit = [int](([double]$p.CommittedBytes) / 1MB)
        NonPaged = [int](([double]$p.PoolNonpagedBytes) / 1MB); Paged = [int](([double]$p.PoolPagedBytes) / 1MB)
        MineN = $m.Count; MineWS = [int]($mw / 1MB); MinePriv = [int]($mp / 1MB)
        RestN = $r.Count; RestWS = [int]($rw / 1MB); RestPriv = [int]($rp / 1MB)
    }
    $rows += $row
    '{0,-9} {1,8:N0} {2,8:N0} {3,9:N0} {4,8:N0} {5,8:N0} {6,6} {7,9:N0} {8,9:N0} {9,6} {10,9:N0} {11,9:N0}' -f (Get-Date -Format 'HH:mm:ss'), $row.InUse, $row.Avail, $row.Commit, $row.NonPaged, $row.Paged, $row.MineN, $row.MineWS, $row.MinePriv, $row.RestN, $row.RestWS, $row.RestPriv
    if ($i -lt $Samples) { Start-Sleep -Seconds $IntervalSeconds }
}
'{0,-9} {1,8:N0} {2,8:N0} {3,9:N0} {4,8:N0} {5,8:N0} {6,6} {7,9:N0} {8,9:N0} {9,6} {10,9:N0} {11,9:N0}' -f 'median', (Get-Median ($rows | ForEach-Object { $_.InUse })), (Get-Median ($rows | ForEach-Object { $_.Avail })), (Get-Median ($rows | ForEach-Object { $_.Commit })), (Get-Median ($rows | ForEach-Object { $_.NonPaged })), (Get-Median ($rows | ForEach-Object { $_.Paged })), (Get-Median ($rows | ForEach-Object { $_.MineN })), (Get-Median ($rows | ForEach-Object { $_.MineWS })), (Get-Median ($rows | ForEach-Object { $_.MinePriv })), (Get-Median ($rows | ForEach-Object { $_.RestN })), (Get-Median ($rows | ForEach-Object { $_.RestWS })), (Get-Median ($rows | ForEach-Object { $_.RestPriv }))
''
'All figures in MB. "rest" is every process you did not name: Windows, drivers'' helpers, security software and'
'whatever starts by itself. After a clean boot with nothing opened, leave -Mine off and "rest" is your idle floor.'
