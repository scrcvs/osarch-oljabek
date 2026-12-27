<#
.SYNOPSIS
    Cleans the HR staff export and builds a report by department.
.DESCRIPTION
    Removes duplicates by email, normalises names, department names and dates,
    flags records that cannot be repaired. Flagged rows stay in both outputs
    with a reason; they are never dropped.

    Writes two files to OutputDir (existing copies are overwritten):
        staff-clean.csv    one row per person, with Status, Issue and Note
        staff-report.html  summary, totals by department, flagged rows, people

    Works in Windows PowerShell 5.1 and PowerShell 7. Exit code is 0 on
    success and 1 on any error.
.PARAMETER InputPath
    Path to the source CSV. Must be UTF-8, separated by commas or semicolons.
.PARAMETER OutputDir
    Directory for staff-clean.csv and staff-report.html. Created if missing.
.EXAMPLE
    .\Build-StaffReport.ps1 -InputPath .\input\staff-raw.csv -OutputDir .\output
#>

#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$InputPath,
    [Parameter(Mandatory)][string]$OutputDir
)

# This file is ASCII only on purpose: PowerShell 5.1 misreads other characters.

# Errors use Write-Host: Write-Error adds line numbers that look like a stack trace.
if (-not (Test-Path -LiteralPath $InputPath -PathType Leaf)) {
    Write-Host "ERROR: Input file not found: $InputPath" -ForegroundColor Red
    exit 1
}

$ErrorActionPreference = 'Stop'
$inv = [Globalization.CultureInfo]::InvariantCulture

# ---------- Lookup table: add new department spellings here (lower case) ----------
$deptMap = @{
    'it'                     = 'IT'
    'i.t.'                   = 'IT'
    'information technology' = 'IT'
    'finance'                = 'Finance'
    'fin'                    = 'Finance'
    'hr'                     = 'HR'
    'human resources'        = 'HR'
    'sales'                  = 'Sales'
    'operations'             = 'Operations'
    'ops'                    = 'Operations'
}
$columns = 'EmployeeID', 'FullName', 'Email', 'Department', 'Position', 'HireDate', 'Salary'

# ---------- Helpers ----------
function Format-Text([string]$Text) {
    # Trim and collapse repeated spaces
    ($Text -replace '\s+', ' ').Trim()
}

function Format-Name([string]$Text) {
    # Only all-capitals or all-lower-case names are changed
    $name = Format-Text $Text
    if ($name -ceq $name.ToUpperInvariant() -or $name -ceq $name.ToLowerInvariant()) {
        $name = $inv.TextInfo.ToTitleCase($name.ToLowerInvariant())
    }
    $name
}

function Format-Money($Number) {
    ([decimal]$Number).ToString('N0', $inv).Replace(',', ' ')
}

function Convert-HireDate([string]$Text, [string]$SlashOrder) {
    # Returns Value (yyyy-MM-dd, or the original text), Issue and Note
    $result = @{ Value = $Text; Issue = ''; Note = '' }
    if ($Text -eq '') { return $result }          # reported as an empty field instead

    $format = $null
    if     ($Text -match '^\d{4}-\d{1,2}-\d{1,2}$')   { $format = 'yyyy-M-d' }
    elseif ($Text -match '^\d{1,2}\.\d{1,2}\.\d{4}$') { $format = 'd.M.yyyy' }
    elseif ($Text -match '^(\d{1,2})/(\d{1,2})/\d{4}$') {
        $a = [int]$Matches[1]; $b = [int]$Matches[2]
        if     ($a -eq $b -or $b -gt 12) { $format = 'M/d/yyyy' }
        elseif ($a -gt 12)               { $format = 'd/M/yyyy' }
        elseif ($SlashOrder) {
            $format = $SlashOrder
            $result.Note = "HireDate '$Text' read as $SlashOrder, like the other slash dates in this file"
        }
        else {
            $result.Issue = "ambiguous HireDate '$Text'"
            return $result
        }
    }
    if (-not $format) { $result.Issue = "unknown HireDate format '$Text'"; return $result }

    $parsed = [datetime]::MinValue
    if ([datetime]::TryParseExact($Text, $format, $inv, [Globalization.DateTimeStyles]::None, [ref]$parsed)) {
        $result.Value = $parsed.ToString('yyyy-MM-dd', $inv)
    }
    else {
        $result.Issue = "impossible HireDate '$Text'"
        $result.Note  = ''
    }
    $result
}

try {
    # ---------- Read ----------
    $inFile = (Resolve-Path -LiteralPath $InputPath).ProviderPath
    try {
        # Strict UTF-8: stop on a wrong encoding instead of producing broken names
        $text = [IO.File]::ReadAllText($inFile, (New-Object Text.UTF8Encoding($false, $true)))
    }
    catch [Text.DecoderFallbackException] {
        throw "The input file is not UTF-8. In Excel, save it as 'CSV UTF-8' and run again."
    }

    # Excel with Russian or Kazakh regional settings separates columns with ';'
    $header    = ($text -split "`r?`n")[0]
    $delimiter = ','
    if ($header.Split(';').Count -gt $header.Split(',').Count) { $delimiter = ';' }

    $raw = @($text | ConvertFrom-Csv -Delimiter $delimiter)
    if ($raw.Count -eq 0) { throw 'The input file has no data rows.' }
    $missing = @($columns | Where-Object { $raw[0].PSObject.Properties.Name -notcontains $_ })
    if ($missing.Count) { throw "Missing columns in the input file: $($missing -join ', ')" }

    # Which way round are this file's slash dates? Only dates with a day above 12
    # prove it. If they prove both orders, or nothing, unclear dates are flagged.
    $monthFirst = 0; $dayFirst = 0
    foreach ($r in $raw) {
        if ("$($r.HireDate)".Trim() -match '^(\d{1,2})/(\d{1,2})/\d{4}$') {
            if ([int]$Matches[2] -gt 12) { $monthFirst++ }
            if ([int]$Matches[1] -gt 12) { $dayFirst++ }
        }
    }
    $slashOrder = ''
    if ($monthFirst -gt 0 -and $dayFirst -eq 0) { $slashOrder = 'M/d/yyyy' }
    if ($dayFirst -gt 0 -and $monthFirst -eq 0) { $slashOrder = 'd/M/yyyy' }

    # ---------- Normalise and validate every row ----------
    $rows = foreach ($r in $raw) {
        $issues = New-Object 'Collections.Generic.List[string]'
        $date   = Convert-HireDate (Format-Text $r.HireDate) $slashOrder

        $row = [PSCustomObject]@{
            EmployeeID = Format-Text $r.EmployeeID
            FullName   = Format-Name $r.FullName
            Email      = (Format-Text $r.Email).ToLowerInvariant()
            Department = Format-Text $r.Department
            Position   = Format-Text $r.Position
            HireDate   = $date.Value
            Salary     = "$($r.Salary)" -replace '\s', ''
            Status     = ''
            Issue      = ''
            Note       = $date.Note
        }

        foreach ($c in $columns) { if ($row.$c -eq '') { $issues.Add("empty $c") } }
        if ($date.Issue) { $issues.Add($date.Issue) }

        if ($row.Department -ne '') {
            $key = $row.Department.ToLowerInvariant()
            if ($deptMap.ContainsKey($key)) { $row.Department = $deptMap[$key] }
            else { $issues.Add("unknown department '$($row.Department)'") }
        }
        if ($row.Email -ne '' -and $row.Email -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$') {
            $issues.Add("invalid Email '$($row.Email)'")
        }
        if ($row.Salary -ne '' -and $row.Salary -notmatch '^\d+(\.\d+)?$') {
            $issues.Add("invalid Salary '$($row.Salary)'")
        }

        $row.Issue = $issues -join '; '
        $row
    }
    $rows = @($rows)

    # ---------- Duplicates: same email after normalising. The first row is kept ----------
    $byEmail = @{}
    $people  = New-Object 'Collections.Generic.List[object]'
    $removed = New-Object 'Collections.Generic.List[object]'
    foreach ($row in $rows) {
        if ($row.Email -eq '' -or -not $byEmail.ContainsKey($row.Email)) {
            if ($row.Email -ne '') { $byEmail[$row.Email] = $row }
            $people.Add($row)
            continue
        }
        $removed.Add($row)
        # If the two copies disagree, a person has to decide which one is right
        $kept = $byEmail[$row.Email]
        foreach ($c in $columns) {
            if ($row.$c -cne $kept.$c) {
                $msg = "duplicate row has a different $c '$($row.$c)'"
                $kept.Issue = (@($kept.Issue, $msg) | Where-Object { $_ }) -join '; '
            }
        }
    }

    # One EmployeeID used by two different people cannot be repaired either
    $people | Where-Object { $_.EmployeeID } | Group-Object EmployeeID |
        Where-Object { $_.Count -gt 1 } | ForEach-Object {
            foreach ($p in $_.Group) {
                $p.Issue = (@($p.Issue, 'EmployeeID used by more than one person') | Where-Object { $_ }) -join '; '
            }
        }

    foreach ($p in $people) { $p.Status = if ($p.Issue) { 'FLAGGED' } else { 'OK' } }

    $people  = @($people | Sort-Object EmployeeID)
    $flagged = @($people | Where-Object { $_.Status -eq 'FLAGGED' })
    $noted   = @($people | Where-Object { $_.Note })
    $okCount = $people.Count - $flagged.Count

    # ---------- Totals by department ----------
    function Get-SalarySum($Items) {
        $sum = [decimal]0
        foreach ($i in $Items) {
            if ($i.Salary -match '^\d+(\.\d+)?$') { $sum += [decimal]::Parse($i.Salary, $inv) }
        }
        $sum
    }
    function Get-TotalsRow([string]$Name, $Items) {
        $bad = @($Items | Where-Object { $_.Status -eq 'FLAGGED' })
        [PSCustomObject]@{
            'Department'              = $Name
            'People'                  = @($Items).Count
            'Of these, flagged'       = $bad.Count
            'Salary total'            = Format-Money (Get-SalarySum $Items)
            'Of this, flagged salary' = Format-Money (Get-SalarySum $bad)
        }
    }
    $groups = @($people | Where-Object { $_.Department } | Group-Object Department | Sort-Object Name)
    $noDept = @($people | Where-Object { -not $_.Department })
    $totals = @(
        foreach ($g in $groups) { Get-TotalsRow $g.Name $g.Group }
        if ($noDept.Count) { Get-TotalsRow '(no department)' $noDept }
        Get-TotalsRow 'Total' $people
    )

    # ---------- Build the HTML ----------
    $summary = [PSCustomObject]@{
        'Rows in'                   = $raw.Count
        'Duplicates removed'        = $removed.Count
        'People in the clean list'  = $people.Count
        'Rows flagged unrepairable' = $flagged.Count
        'Dates to double-check'     = $noted.Count
    }
    $personColumns = 'EmployeeID', 'FullName', 'Email', 'Position', 'HireDate', 'Salary', 'Status'
    $source = [Net.WebUtility]::HtmlEncode((Split-Path -Leaf $inFile))

    $html = @(
        '<h1>Staff report</h1>'
        "<p>Source: $source. Generated $((Get-Date).ToString('yyyy-MM-dd HH:mm', $inv)).</p>"
        $summary | ConvertTo-Html -Fragment -As List -PreContent '<h2>Summary</h2>'
        $totals  | ConvertTo-Html -Fragment -PreContent '<h2>Totals by department</h2>'
        "<h2>Flagged rows ($($flagged.Count))</h2>"
        if ($flagged.Count) {
            '<p>These need a correction from HR. They are included in the totals above.</p>'
            $flagged | Select-Object EmployeeID, FullName, Email, Department, Issue | ConvertTo-Html -Fragment
        }
        else { '<p>None.</p>' }
        if ($noted.Count) {
            "<h2>Dates to double-check ($($noted.Count))</h2>"
            $noted | Select-Object EmployeeID, FullName, HireDate, Note | ConvertTo-Html -Fragment
        }
        foreach ($g in $groups) {
            "<h2>$([Net.WebUtility]::HtmlEncode($g.Name)) ($($g.Count))</h2>"
            $g.Group | Sort-Object FullName | Select-Object $personColumns | ConvertTo-Html -Fragment
        }
        if ($noDept.Count) {
            "<h2>(no department) ($($noDept.Count))</h2>"
            $noDept | Select-Object $personColumns | ConvertTo-Html -Fragment
        }
    ) -join "`r`n"
    $html = $html.Replace('<td>FLAGGED</td>', '<td class="flag">FLAGGED</td>')

    $page = @"
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Staff report</title>
<style>
 body { font-family: Segoe UI, Arial, sans-serif; margin: 24px; color: #222; }
 h1, h2 { color: #1f4e79; }
 h2 { border-bottom: 2px solid #9dbad5; padding-bottom: 4px; margin-top: 28px; }
 table { border-collapse: collapse; margin-top: 8px; }
 th { background: #1f4e79; color: #fff; text-align: left; }
 th, td { padding: 4px 10px; border: 1px solid #ddd; }
 tr:nth-child(even) td { background: #f3f7fb; }
 td.flag { color: #b00020; font-weight: bold; }
</style>
</head>
<body>
$html
</body>
</html>
"@

    # ---------- Write both outputs. The BOM makes Excel show Cyrillic correctly ----------
    if (-not (Test-Path -LiteralPath $OutputDir)) {
        New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    }
    $outDir  = (Resolve-Path -LiteralPath $OutputDir).ProviderPath
    $csvOut  = Join-Path $outDir 'staff-clean.csv'
    $htmlOut = Join-Path $outDir 'staff-report.html'
    $utf8Bom = New-Object Text.UTF8Encoding($true)
    $csv     = ($people | ConvertTo-Csv -NoTypeInformation) -join "`r`n"
    [IO.File]::WriteAllText($csvOut, $csv + "`r`n", $utf8Bom)
    [IO.File]::WriteAllText($htmlOut, $page, $utf8Bom)
}
catch {
    Write-Host "ERROR: Report not completed: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# ---------- Console summary ----------
Write-Output "Rows in:                      $($raw.Count)"
Write-Output "Duplicates removed:           $($removed.Count)"
Write-Output "Rows flagged as unrepairable: $($flagged.Count)"
Write-Output "Rows OK:                      $okCount"
foreach ($f in $flagged) { Write-Output "  FLAGGED $($f.EmployeeID): $($f.Issue)" }
if ($noted.Count) { Write-Output "Dates to double-check:        $($noted.Count) (see the Note column)" }
Write-Output "Wrote $csvOut"
Write-Output "Wrote $htmlOut"
exit 0
