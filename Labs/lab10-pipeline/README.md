# Lab 10 — The fleet report

One script, `scripts/Get-FleetReport.ps1`, gets live data from this machine and joins it to `input/inventory.csv`. It also cleans `input/staff.csv` and writes two files: `output/fleet-clean.csv` and `output/fleet-report.html`. No row is dropped without being counted.

## How to run it

Needs **PowerShell 7** (`$PSVersionTable.PSVersion` must be 7.x). Works on Windows. Linux and macOS use the fallbacks from Step 1.

```powershell
& '<repo>\Labs\lab10-pipeline\scripts\Get-FleetReport.ps1'
```

It runs from any folder, because every path is built from `$PSScriptRoot`. Test from `$HOME`:

```powershell
cd $HOME
& 'C:\osarch-oljabek\Labs\lab10-pipeline\scripts\Get-FleetReport.ps1'
Get-ChildItem 'C:\osarch-oljabek\Labs\lab10-pipeline\output'   # both files, new timestamps
```

The only edit I made to the input by hand: row `E1001` in `staff.csv` now has my hostname instead of `CHANGE-ME`.

## What was wrong with the input

I found all of these with read-only commands, before writing any cleaning logic. `$s = Import-Csv .\input\staff.csv`

| Problem | How I found it | Rows | What the script does |
|---|---|---|---|
| Same EmployeeId twice | `$s \| Group-Object EmployeeId \| Where-Object Count -gt 1` | 2 (E1007 exact copy; E1015 again with lower-case name + trailing space) | normalises first (trim), then keeps the first, counts the rest |
| Department spelled several ways | `$s \| Group-Object Department -CaseSensitive \| Select Count, Name` | 12 spellings for 5 departments: `IT`, `it`, `I.T.`, `Information Technology`, `Finance`, ` finance `, `FIN`, `HR`, `Human Resources`, `Sales`, `sales `, `Logistics` | lookup table → `IT`, `Finance`, `HR`, `Sales`, `Logistics`; anything not in the table is flagged |
| Spaces around values | `$s \| Where-Object { $_.Department -ne $_.Department.Trim() -or $_.FullName -ne $_.FullName.Trim() }` | 3 (` finance `, `sales `, `zarina kenzhebekova `) | trims every field |
| E-mail in capitals | `$s \| Where-Object { $_.Email -cmatch '[A-Z]' }` | 1 (E1009) | lower-cases e-mail |
| Empty required field | `$s \| Where-Object { -not $_.EmployeeId -or -not $_.Department -or -not $_.Hostname }` | 3 (empty EmployeeId: Arman Dzhaksybekov; empty Department: E1017; empty Hostname: E1014) | flagged with `empty <field>` |
| Date in `dd.MM.yyyy` | `$s \| Where-Object HireDate -notmatch '^\d{4}-\d{2}-\d{2}$'` | 3 (E1003, E1009, E1020) | unambiguous → converted to `yyyy-MM-dd` with `TryParseExact` |
| Ambiguous date | same command | 1 (E1011 `03/04/2023`: could be 3 April or 4 March) | flagged |
| Impossible date | `TryParseExact` fails on a `yyyy-MM-dd` value | 1 (E1018 `2023-02-30`) | flagged |
| Hostname not in inventory | `$s \| Where-Object { $_.Hostname -and $_.Hostname -notin $inv.Hostname }` | 3 before the fix (`CHANGE-ME`, `ALM-SAL-04`, `ALM-FIN-05`); 2 after it | flagged `no machine report` |
| Machines with no owner | `$inv \| Where-Object Hostname -notin $s.Hostname` | 2 (`ALM-OLD-07`, `ALM-MTG-01`) | listed separately in the report |

## Rows

| | Count |
|---|---|
| Rows in | **25** |
| Duplicates removed | **2** |
| Rows flagged | **5** |
| Rows OK | **18** |
| Check: in = OK + flagged + duplicates | 25 = 18 + 5 + 2 ✔ |

Flagged rows and reasons:

| EmployeeId | Name | Issue |
|---|---|---|
| *(empty)* | Arman Dzhaksybekov | empty EmployeeId; no machine report (ALM-SAL-04) |
| E1011 | Kamila Ismailova | ambiguous HireDate format '03/04/2023' |
| E1014 | Bauyrzhan Tokayev | empty Hostname |
| E1017 | Leila Suleimenova | empty Department |
| E1018 | Olzhas Baimukhanov | impossible HireDate '2023-02-30'; no machine report (ALM-FIN-05) |

"Needs attention" (< 10 GB free or > 30 days uptime), from the inventory: ALM-IT-04, ALM-IT-05, ALM-IT-06, ALM-FIN-02, ALM-HR-02, ALM-LOG-01, ALM-OLD-07. My own machine is added if it meets either condition.

## What did not work the first time

- *(fill in what actually happened to you — e.g. "ran it from `$HOME` and got Cannot find path..." or "`'7.8' -lt 10` was False until I cast to `[double]`")*
