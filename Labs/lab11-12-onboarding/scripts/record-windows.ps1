# Runs every command the brief asks for on this machine and records the real output:
# evidence\session-windows.txt and the Windows half of evidence\scheduled.txt.
# Run in Windows PowerShell 5.1 as Administrator, after record-linux.sh:
#   powershell -ExecutionPolicy Bypass -File .\scripts\record-windows.ps1
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$newUser = 'dabenova'
$evidence = Join-Path (Split-Path $PSScriptRoot) 'evidence'
$scheduled = Join-Path $evidence 'scheduled.txt'

$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'Open PowerShell with "Run as administrator" and start this again.'; exit 1
}
if (Get-LocalUser -Name $newUser -ErrorAction SilentlyContinue) {
    Write-Host "$newUser already exists. Go back to the snapshot or run: Remove-LocalUser $newUser"; exit 1
}
New-Item -ItemType Directory -Force $evidence | Out-Null
# An account that exists already, for entry 3 (built-in names are translated on some systems).
$known = $env:USERNAME.ToLower(), 'administrator', 'defaultaccount' |
    Where-Object { $_ -cmatch '^[a-z][a-z0-9]{2,15}$' -and (Get-LocalUser -Name $_ -ErrorAction SilentlyContinue) } |
    Select-Object -First 1

function Invoke-Recorded {   # show the command, run it, show its exit code
    param([string]$Command, [switch]$NoExitCode)
    Write-Host "`nPS> $Command"
    $global:LASTEXITCODE = 0
    Invoke-Expression $Command | Out-Host
    if (-not $NoExitCode) { Write-Host "exit $LASTEXITCODE" }
}

Start-Transcript (Join-Path $evidence 'session-windows.txt') | Out-Null
try {
    Write-Host '(type 1 in the menu)'
    Invoke-Recorded '.\tool.ps1'
    Invoke-Recorded '.\tool.ps1 -Action Disk'
    Invoke-Recorded '.\tool.ps1 -Action Users'
    Invoke-Recorded ".\tool.ps1 -Action Check -UserName $known"
    Invoke-Recorded 'Get-Help .\tool.ps1 -Examples' -NoExitCode
    Invoke-Recorded '.\tool.ps1 -Action Dsk'
    Invoke-Recorded '.\tool.ps1 -Action Check'
    Invoke-Recorded '.\tool.ps1 -Action Check -UserName "Dana Abenova"'
    Invoke-Recorded '.\tool.ps1 -Action Check -UserName 1x'
    Invoke-Recorded ".\tool.ps1 -Action Check -UserName $newUser"
    Invoke-Recorded ".\tool.ps1 -Action NewUser -UserName $newUser"
    Invoke-Recorded ".\tool.ps1 -Action Check -UserName $newUser"
    Invoke-Recorded ".\tool.ps1 -Action NewUser -UserName $newUser"
}
finally { Stop-Transcript | Out-Null }

# Schedule entry 1, wait for two runs, then remove the task.
New-Item -ItemType Directory -Force C:\lab | Out-Null
Copy-Item .\tool.ps1 C:\lab\tool.ps1 -Force
Remove-Item C:\lab\disk.log -ErrorAction SilentlyContinue
$a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -Command "C:\lab\tool.ps1 -Action Disk | Out-File -Append C:\lab\disk.log"'
$t = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 1) -RepetitionDuration (New-TimeSpan -Minutes 10)
# By default a task does not start on battery power, so on a laptop it would never run.
$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName Lab11-Disk -Action $a -Trigger $t -Settings $s -Force | Out-Null
try {
    Write-Host "`nTask registered. Waiting for two runs (2-3 minutes)..."
    $runs = 0
    for ($i = 0; $i -lt 50 -and $runs -lt 2; $i++) {
        Start-Sleep -Seconds 5
        if (Test-Path C:\lab\disk.log) {
            $runs = @(Select-String -Path C:\lab\disk.log -Pattern '^Disk usage').Count
        }
    }
    Start-Sleep -Seconds 3   # let the last run finish, so LastTaskResult is final
    if ($runs -lt 2) { Write-Host 'The task did not run twice. Look at it in Task Scheduler and try again.'; exit 1 }

    $old = ''
    if (Test-Path $scheduled) { $old = (Get-Content $scheduled -Raw -Encoding UTF8) -replace '(?s)=== Windows ===.*$', '' }
    if ($old -notmatch '=== Linux ===') { Write-Host 'Note: scheduled.txt has no Linux half yet.' }
    $new = @(
        '=== Windows ==='
        'PS> Get-ScheduledTaskInfo Lab11-Disk'
        (Get-ScheduledTaskInfo Lab11-Disk | Out-String).Trim()
        ''
        'PS> Get-Content C:\lab\disk.log'
        (Get-Content C:\lab\disk.log | Out-String).Trim()
    ) -join "`r`n"
    [IO.File]::WriteAllText($scheduled, "$old$new`r`n")
}
finally { Unregister-ScheduledTask Lab11-Disk -Confirm:$false }
Write-Host "Done. Files are in $evidence. Remove the test account with: Remove-LocalUser $newUser"
