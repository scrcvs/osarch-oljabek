#Requires -Version 7.0
<#
.SYNOPSIS
    Lab 10 - The fleet report.
.DESCRIPTION
    Collects live data from this machine, joins it with input/inventory.csv,
    cleans input/staff.csv and writes two outputs:
        output/fleet-clean.csv   - one row per person, flagged rows included
        output/fleet-report.html - summary, departments, needs attention,
                                   machines with no owner, flagged rows
    Every path is built from $PSScriptRoot, so it runs from any folder.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

# ---------- Paths (all from $PSScriptRoot) ----------
$labRoot   = Split-Path -Parent $PSScriptRoot
$inputDir  = Join-Path $labRoot 'input'
$outputDir = Join-Path $labRoot 'output'
$staffPath = Join-Path $inputDir 'staff.csv'
$invPath   = Join-Path $inputDir 'inventory.csv'
$csvOut    = Join-Path $outputDir 'fleet-clean.csv'
$htmlOut   = Join-Path $outputDir 'fleet-report.html'

if (-not (Test-Path $outputDir)) { New-Item -ItemType Directory -Path $outputDir | Out-Null }

# ---------- Step 1: live data from this machine ----------
function Get-LiveMachine {
    $gb = { param($bytes) [math]::Round([double]$bytes / 1GB, 1) }

    if ($IsWindows) {
        $os   = Get-CimInstance Win32_OperatingSystem
        $cs   = Get-CimInstance Win32_ComputerSystem
        $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'"
        $hostName = $env:COMPUTERNAME
        $osName   = "$($os.Caption) $($os.Version)".Trim()
        $memBytes = $cs.TotalPhysicalMemory
        $freeB    = $disk.FreeSpace
        $user     = if ($cs.UserName) { $cs.UserName } else { [Environment]::UserName }
    }
    else {
        $hostName = [Environment]::MachineName
        $osName   = [Environment]::OSVersion.VersionString
        if ($IsMacOS) {
            $memBytes = [double](sysctl -n hw.memsize)
        }
        else {
            $memLine  = (free -b | Select-String '^Mem:').Line
            $memBytes = [double](($memLine -split '\s+')[1])
        }
        $freeB = (Get-PSDrive -PSProvider FileSystem | Where-Object Root -eq '/' | Select-Object -First 1).Free
        $user  = [Environment]::UserName
    }

    [PSCustomObject]@{
        Hostname   = $hostName
        OS         = $osName
        MemoryGB   = & $gb $memBytes
        FreeDiskGB = & $gb $freeB
        UptimeDays = [math]::Round((Get-Uptime).TotalDays, 1)
        LastUser   = $user
        ReportedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm')
    }
}

$live = Get-LiveMachine
Write-Host "Live machine: $($live.Hostname)"

# ---------- Read input ----------
$staffRaw  = @(Import-Csv -Path $staffPath -Encoding utf8)
$inventory = @(Import-Csv -Path $invPath -Encoding utf8)
$rowsIn    = $staffRaw.Count

# Machines: inventory + live, keyed by hostname (hashtable is case-insensitive)
$machines = @{}
foreach ($m in $inventory) { $machines[$m.Hostname.Trim()] = $m }
$machines[$live.Hostname] = $live

# ---------- Step 3: clean ----------
$deptMap = @{
    'it'                     = 'IT'
    'i.t.'                   = 'IT'
    'information technology' = 'IT'
    'finance'                = 'Finance'
    'fin'                    = 'Finance'
    'hr'                     = 'HR'
    'human resources'        = 'HR'
    'sales'                  = 'Sales'
    'logistics'              = 'Logistics'
}

$inv = [Globalization.CultureInfo]::InvariantCulture

function Repair-Date([string]$text) {
    # returns @{ Value = 'yyyy-MM-dd' or original; Issue = $null or reason }
    $parsed = [datetime]::MinValue
    foreach ($fmt in 'yyyy-MM-dd', 'dd.MM.yyyy') {
        if ([datetime]::TryParseExact($text, $fmt, $inv, 'None', [ref]$parsed)) {
            return @{ Value = $parsed.ToString('yyyy-MM-dd'); Issue = $null }
        }
    }
    if ($text -match '^\d{4}-\d{2}-\d{2}$' -or $text -match '^\d{2}\.\d{2}\.\d{4}$') {
        return @{ Value = $text; Issue = "impossible HireDate '$text'" }
    }
    return @{ Value = $text; Issue = "ambiguous HireDate format '$text'" }
}

# Normalise every row first (trim everything, e-mail lower case)
$normalised = foreach ($r in $staffRaw) {
    [PSCustomObject]@{
        EmployeeId = "$($r.EmployeeId)".Trim()
        FullName   = "$($r.FullName)".Trim()
        Department = "$($r.Department)".Trim()
        Email      = "$($r.Email)".Trim().ToLower()
        Hostname   = "$($r.Hostname)".Trim()
        HireDate   = "$($r.HireDate)".Trim()
    }
}

# Duplicates: after normalising, same EmployeeId (case-insensitive) = same person. Keep the first.
$seen       = @{}
$unique     = [System.Collections.Generic.List[object]]::new()
$duplicates = 0
foreach ($r in $normalised) {
    if ($r.EmployeeId -ne '') {
        if ($seen.ContainsKey($r.EmployeeId)) { $duplicates++; continue }
        $seen[$r.EmployeeId] = $true
    }
    $unique.Add($r)   # rows with an empty id cannot be duplicates; they get flagged below
}

# Validate, repair, join
$clean = foreach ($r in $unique) {
    $issues = [System.Collections.Generic.List[string]]::new()

    foreach ($field in 'EmployeeId', 'FullName', 'Department', 'HireDate', 'Hostname') {
        if ([string]::IsNullOrWhiteSpace($r.$field)) { $issues.Add("empty $field") }
    }

    $dept = $r.Department
    if ($dept -ne '') {
        $key = $dept.ToLower()
        if ($deptMap.ContainsKey($key)) { $dept = $deptMap[$key] }
        else { $issues.Add("unknown department '$dept'") }
    }

    $hire = $r.HireDate
    if ($hire -ne '') {
        $d = Repair-Date $hire
        $hire = $d.Value
        if ($d.Issue) { $issues.Add($d.Issue) }
    }

    $m = $null
    if ($r.Hostname) {                       # never look up an empty hostname
        $m = $machines[$r.Hostname]
        if (-not $m) { $issues.Add('no machine report') }
    }

    [PSCustomObject]@{
        EmployeeId = $r.EmployeeId
        FullName   = $r.FullName
        Department = $dept
        Email      = $r.Email
        Hostname   = $r.Hostname
        HireDate   = $hire
        OS         = if ($m) { $m.OS } else { '' }
        MemoryGB   = if ($m) { $m.MemoryGB } else { '' }
        FreeDiskGB = if ($m) { $m.FreeDiskGB } else { '' }
        UptimeDays = if ($m) { $m.UptimeDays } else { '' }
        Status     = if ($issues.Count) { 'FLAGGED' } else { 'OK' }
        Issue      = $issues -join '; '
    }
}
$clean = @($clean)

# ---------- Step 4: join, filter, sort, group ----------
$flagged = @($clean | Where-Object Status -eq 'FLAGGED')
$okRows  = @($clean | Where-Object Status -eq 'OK')

$ownedHosts = @{}
foreach ($p in $clean) { if ($p.Hostname) { $ownedHosts[$p.Hostname] = $true } }

$noOwner = @($machines.Values | Where-Object { -not $ownedHosts.ContainsKey($_.Hostname) } |
    Sort-Object Hostname |
    Select-Object Hostname, OS, MemoryGB, FreeDiskGB, UptimeDays, LastUser)

$needsAttention = @($machines.Values |
    Where-Object { [double]$_.FreeDiskGB -lt 10 -or [double]$_.UptimeDays -gt 30 } |
    Sort-Object Hostname |
    ForEach-Object {
        $reasons = @()
        if ([double]$_.FreeDiskGB -lt 10) { $reasons += "low disk ($($_.FreeDiskGB) GB free)" }
        if ([double]$_.UptimeDays -gt 30) { $reasons += "uptime $($_.UptimeDays) days" }
        $owner = ($clean | Where-Object Hostname -eq $_.Hostname | Select-Object -First 1).FullName
        [PSCustomObject]@{
            Hostname   = $_.Hostname
            Owner      = if ($owner) { $owner } else { '(no owner)' }
            FreeDiskGB = $_.FreeDiskGB
            UptimeDays = $_.UptimeDays
            Reason     = $reasons -join '; '
        }
    })

# ---------- Step 5: export ----------
$columns = 'EmployeeId', 'FullName', 'Department', 'Email', 'Hostname', 'HireDate',
           'OS', 'MemoryGB', 'FreeDiskGB', 'UptimeDays', 'Status', 'Issue'
$clean | Select-Object $columns | Export-Csv -Path $csvOut -Encoding utf8BOM

$summary = [PSCustomObject]@{
    'Rows in'            = $rowsIn
    'Duplicates removed' = $duplicates
    'Rows flagged'       = $flagged.Count
    'Rows OK'            = $okRows.Count
    'Check (in = OK + flagged + duplicates)' =
        if ($rowsIn -eq $okRows.Count + $flagged.Count + $duplicates) { 'adds up' } else { 'DOES NOT ADD UP' }
}

$personCols = 'EmployeeId', 'FullName', 'Email', 'Hostname', 'HireDate', 'OS', 'FreeDiskGB', 'UptimeDays', 'Status'
$fragments = [System.Collections.Generic.List[string]]::new()
$fragments.Add('<h1>Fleet report</h1>')
$fragments.Add("<p>Generated $(Get-Date -Format 'yyyy-MM-dd HH:mm') on $($live.Hostname)</p>")
$fragments.Add(($summary | ConvertTo-Html -Fragment -As List -PreContent '<h2>Summary</h2>' | Out-String))

$byDept = $clean | Sort-Object @{ Expression = { if ($_.Department) { $_.Department } else { '~' } } }, FullName |
    Group-Object { if ($_.Department) { $_.Department } else { '(no department)' } }
foreach ($g in $byDept) {
    $fragments.Add(($g.Group | Select-Object $personCols |
        ConvertTo-Html -Fragment -PreContent "<h2>$($g.Name) ($($g.Count) people)</h2>" | Out-String))
}

$fragments.Add(($needsAttention | ConvertTo-Html -Fragment `
    -PreContent "<h2>Needs attention ($($needsAttention.Count) machines: &lt; 10 GB free or &gt; 30 days uptime)</h2>" | Out-String))
$fragments.Add(($noOwner | ConvertTo-Html -Fragment `
    -PreContent "<h2>Machines with no owner ($($noOwner.Count))</h2>" | Out-String))
$fragments.Add(($flagged | Select-Object EmployeeId, FullName, Department, Hostname, HireDate, Issue |
    ConvertTo-Html -Fragment -PreContent "<h2>Flagged rows ($($flagged.Count))</h2>" | Out-String))

$css = @'
<meta charset="utf-8">
<style>
 body { font-family: Segoe UI, Arial, sans-serif; margin: 24px; color: #222; }
 h1 { color: #5c1a2b; } h2 { color: #5c1a2b; border-bottom: 2px solid #c8a04a; padding-bottom: 4px; margin-top: 28px; }
 table { border-collapse: collapse; margin-top: 8px; }
 th { background: #5c1a2b; color: #fff; text-align: left; }
 th, td { padding: 4px 10px; border: 1px solid #ddd; }
 tr:nth-child(even) td { background: #f7f3ea; }
</style>
'@
ConvertTo-Html -Title 'Fleet report' -Head $css -Body ($fragments -join "`n") |
    Out-File -FilePath $htmlOut -Encoding utf8

# ---------- Console summary ----------
Write-Host "Rows in: $rowsIn | duplicates removed: $duplicates | flagged: $($flagged.Count) | OK: $($okRows.Count)"
Write-Host "Wrote $csvOut"
Write-Host "Wrote $htmlOut"
