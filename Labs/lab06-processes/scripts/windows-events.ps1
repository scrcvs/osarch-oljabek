# Lab 6 — step 37, on the WINDOWS GUEST (PowerShell as Administrator).
# Finds the Windows equivalent of a Linux OOM event:
#   System log, source Microsoft-Windows-Resource-Exhaustion-Detector, Event ID 2004
#   ("Windows successfully diagnosed a low virtual memory condition ... programs consumed the most")
# Writes ..\evidence\windows-event-log.txt
#
# If no event exists yet, trigger one first (snapshot the VM!):
#   .\windows-events.ps1 -Trigger

param([switch]$Trigger)

$out = Join-Path $PSScriptRoot "..\evidence\windows-event-log.txt"

if ($Trigger) {
    Write-Host "Allocating 100 MB blocks until the commit limit is hit. Watch Task Manager > Performance > Memory."
    $blocks = New-Object System.Collections.ArrayList
    try {
        while ($true) {
            $b = New-Object byte[] (100MB)
            for ($i = 0; $i -lt $b.Length; $i += 4096) { $b[$i] = 1 }   # touch every page
            [void]$blocks.Add($b)
            Write-Host ("{0:HH:mm:ss}  {1} MB committed by this process" -f (Get-Date), $blocks.Count * 100)
        }
    } catch {
        Write-Host "Allocation failed: $($_.Exception.Message)"
    }
    $blocks = $null; [GC]::Collect()
    Start-Sleep -Seconds 60   # the detector writes its event shortly after the condition
}

$events = Get-WinEvent -FilterHashtable @{
    LogName      = 'System'
    ProviderName = 'Microsoft-Windows-Resource-Exhaustion-Detector'
    Id           = 2004
} -MaxEvents 5 -ErrorAction SilentlyContinue

if ($events) {
    $events | Format-List TimeCreated, Id, ProviderName, LevelDisplayName, Message |
        Out-File -FilePath $out -Encoding utf8
    Write-Host "Saved $($events.Count) event(s) to $out"
} else {
    "No Resource-Exhaustion-Detector 2004 events found. Run with -Trigger." |
        Out-File -FilePath $out -Encoding utf8
    Write-Host "No events found. Run: .\windows-events.ps1 -Trigger"
}
