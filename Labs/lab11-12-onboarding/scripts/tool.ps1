<#
.SYNOPSIS
Small admin tool: shows the state of the machine and onboards a new employee.

.DESCRIPTION
Four entries: Disk, Users, Check and NewUser. Without -Action the tool shows a menu and asks.
Exit codes: 0 ok, 1 could not do it, 2 wrong call, 3 account already exists.

.PARAMETER Action
Disk, Users, Check or NewUser.

.PARAMETER UserName
Account name for Check and NewUser: 3-16 lowercase letters or digits, starting with a letter.

.EXAMPLE
.\tool.ps1 -Action Disk

Shows used and free space on every drive.

.EXAMPLE
.\tool.ps1 -Action Check -UserName dabenova

Shows the account dabenova and its groups.

.EXAMPLE
.\tool.ps1 -Action NewUser -UserName dabenova

Creates the account dabenova. Run PowerShell as Administrator.
#>
param(
    [string]$Action,
    [string]$UserName
)

$ErrorActionPreference = 'Stop'
$NamePattern = '^[a-z][a-z0-9]{2,15}$'
$StaffGroup = 'staff'

# ValidateSet is on this function and not on the script's own param():
# there PowerShell rejects a bad value before the first line of the script runs,
# with a long red error and exit code 1. Here the script can catch it.
function Resolve-Entry {
    param(
        [ValidateSet('Disk', 'Users', 'Check', 'NewUser')]
        [string]$Action
    )
    $Action
}

function Stop-Tool {
    param([string]$Message, [int]$Code)
    Write-Host "tool.ps1: $Message" -ForegroundColor Red
    exit $Code
}

function Assert-UserName {
    param([string]$Entry, [string]$Name)
    if (-not $Name) {
        Stop-Tool "give a user name, for example: tool.ps1 -Action $Entry -UserName dabenova" 2
    }
    if ($Name -cnotmatch $NamePattern) {
        Stop-Tool "user name must be 3-16 lowercase letters or digits, starting with a letter, got '$Name'" 2
    }
}

function Show-Disk {
    "Disk usage on $([Environment]::MachineName), $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    Get-PSDrive -PSProvider FileSystem |
        Format-Table Name, Root,
            @{ Name = 'Used(GB)'; Expression = { '{0:N1}' -f ($_.Used / 1GB) }; Align = 'Right' },
            @{ Name = 'Free(GB)'; Expression = { '{0:N1}' -f ($_.Free / 1GB) }; Align = 'Right' } -AutoSize |
        Out-String -Width 120
}

function Show-Users {
    if (-not (Get-Command quser -ErrorAction SilentlyContinue)) {
        Stop-Tool 'quser is not on this machine (Windows Home does not have it)' 1
    }
    $ErrorActionPreference = 'Continue'   # quser writes to stderr when nobody is logged on
    quser 2>&1 | ForEach-Object { "$_" }
}

function Show-Account {
    param([string]$Name)
    $ErrorActionPreference = 'Continue'   # net writes to stderr when there is no such account
    $lines = net user $Name 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) {
        Stop-Tool "account '$Name' does not exist" 1
    }
    $lines
}

function New-Employee {
    param([string]$Name)

    $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Stop-Tool 'NewUser needs administrator rights. Open PowerShell with "Run as administrator".' 1
    }
    if (-not (Get-Command New-LocalUser -ErrorAction SilentlyContinue)) {
        Stop-Tool 'New-LocalUser is not available here. Run the tool in Windows PowerShell 5.1.' 1
    }
    # This check comes before anything that changes the system.
    if (Get-LocalUser -Name $Name -ErrorAction SilentlyContinue) {
        Stop-Tool "account '$Name' already exists - nothing changed." 3
    }

    $pw = Read-Host -AsSecureString "Password for $Name"
    if ($pw.Length -eq 0) {
        Stop-Tool 'the password is empty - nothing changed.' 1
    }

    $created = $false
    try {
        if (-not (Get-LocalGroup -Name $StaffGroup -ErrorAction SilentlyContinue)) {
            New-LocalGroup -Name $StaffGroup | Out-Null
        }
        New-LocalUser -Name $Name -Password $pw | Out-Null
        $created = $true
        # S-1-5-32-545 is the built-in Users group; its name is translated on non-English Windows.
        Add-LocalGroupMember -SID 'S-1-5-32-545' -Member $Name
        Add-LocalGroupMember -Group $StaffGroup -Member $Name
        net user $Name /logonpasswordchg:yes | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'could not set "change password at next logon"' }
    }
    catch {
        $state = 'the account was not created'
        if ($created) { $state = "the account is incomplete, remove it with: Remove-LocalUser $Name" }
        Stop-Tool "$($_.Exception.Message) - $state" 1
    }
    "Account '$Name' is ready: groups Users and $StaffGroup, password must be changed at first logon."
}

# Anything left over belongs to the name: -UserName Dana Abenova -> 'Dana Abenova'
if ($args.Count -gt 0) { $UserName = (@($UserName) + $args) -join ' ' }

if (-not $PSBoundParameters.ContainsKey('Action')) {
    Write-Host '1) Disk usage'
    Write-Host '2) Who is logged on'
    Write-Host '3) Show one account and its groups'
    Write-Host '4) Onboard a new employee'
    $choice = Read-Host 'Choose 1-4'
    switch ($choice) {
        '1' { $Action = 'Disk' }
        '2' { $Action = 'Users' }
        '3' { $Action = 'Check' }
        '4' { $Action = 'NewUser' }
        default { Stop-Tool "'$choice' is not on the menu. Choose 1, 2, 3 or 4." 2 }
    }
    if ($Action -in 'Check', 'NewUser') { $UserName = Read-Host 'User name' }
}

try { $entry = Resolve-Entry -Action $Action }
catch { Stop-Tool "'$Action' is not an entry. Use Disk, Users, Check or NewUser." 2 }

switch ($entry) {
    'Disk' { Show-Disk }
    'Users' { Show-Users }
    'Check' { Assert-UserName 'Check' $UserName; Show-Account $UserName }
    'NewUser' { Assert-UserName 'NewUser' $UserName; New-Employee $UserName }
}
exit 0
