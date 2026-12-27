# Ticket 4 — "HR sent a spreadsheet and it is a disaster"

**From:** Aliya B. (HR)

One script, `Build-StaffReport.ps1`, reads the HR export, cleans it and writes `output/staff-clean.csv` and `output/staff-report.html`. Rows it cannot repair are flagged with a reason and counted, never dropped.

---

## 1. Request summary

Aliya needs the staff list by department with totals. She thinks some people are in it twice, and some names look strange. She will need the same thing every month.

## 2. The real request

**What the request left out**
- *Which totals*: headcount, salary, or both. The report gives both.
- *What makes two rows the same person.* I used the email address, compared after trimming and lower-casing.
- *What to do with incomplete rows.* They stay in the list, marked `FLAGGED` with a reason, because only HR knows the right value.

**What "every month" changes**
- Paths are parameters, a new department spelling is one line in the lookup table, and next month's file may be saved differently. The script accepts commas or semicolons, and stops with a clear message if the file is not UTF-8 or a column is missing.

## 3. How to run it

Works in Windows PowerShell 5.1 and PowerShell 7. From this folder:

```powershell
.\Build-StaffReport.ps1 -InputPath .\input\staff-raw.csv -OutputDir .\output
Get-Help .\Build-StaffReport.ps1 -Full
```

If Windows says that running scripts is disabled, allow it for this window only, then run again:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
```

## 4. Solution and verification

| Problem in the file | Rows | What the script does |
|---|---|---|
| Same person twice | 5 extra rows: 1001, 1005, 1011, 1020, 1033 | keeps the first row, counts the others; if the copies disagreed, the person would be flagged |
| Department spelled several ways | 5 departments, written with capitals, short forms (`I.T.`, `FIN`, `ops`) and stray spaces | lookup table; an unknown department is flagged |
| Names in all capitals, all lower case or with extra spaces | e.g. `  ЕРЛАН   ҚАСЫМОВ `, `дана жұмабаева` | spaces collapsed, capitals fixed |
| Emails with capitals or spaces | e.g. `K.USSENOV@COMPANY.KZ` | trimmed, lower-cased |
| Dates in three formats | `2021-03-15`, `15.03.2021`, `8/19/2024` | all converted to `yyyy-MM-dd` |
| Unclear slash dates | 2: 1003 (`4/12/2022`), 1016 (`12/1/2018`) | read month first, with a note in the output (see section 5) |
| Rows that cannot be repaired | 4, listed below | flagged and counted |

| | Count |
|---|---|
| Rows in | **47** |
| Duplicates removed | **5** |
| Rows flagged | **4** |
| Rows OK | **38** |
| Check: in = OK + flagged + duplicates | 47 = 38 + 4 + 5 ✔ |

| EmployeeID | Issue |
|---|---|
| 1039 | empty Email |
| 1040 | empty Department |
| 1041 | empty FullName |
| 1042 | impossible HireDate `31.02.2023`. The name is `Тест Тестов` and the email `test@company.kz`, so this looks like a test record |

**Evidence**

| File | What it shows |
|---|---|
| `evidence/get-help-output.txt` | `Get-Help` works on the script |
| `evidence/missing-file-error.txt` | a wrong path gives a clear message and exit code 1 |
| `evidence/run-on-another-machine.txt` | full run on my second PC, not the one I wrote it on. My partner was away for winter break, so I ran it myself |

Commands that create them, run from this folder:

```powershell
# on both machines: make sure the folder exists
New-Item -ItemType Directory -Path .\evidence -Force | Out-Null

# on my machine
Get-Help .\Build-StaffReport.ps1 -Full | Out-File .\evidence\get-help-output.txt -Encoding utf8
& { .\Build-StaffReport.ps1 -InputPath .\input\no-such-file.csv -OutputDir .\output; "Exit code: $LASTEXITCODE" } *>&1 |
    Out-File .\evidence\missing-file-error.txt -Encoding utf8

# on the second machine
& { "Computer: $([Environment]::MachineName)"; "PowerShell: $($PSVersionTable.PSVersion)"; "Date: $((Get-Date).ToString('yyyy-MM-dd HH:mm'))"
    .\Build-StaffReport.ps1 -InputPath .\input\staff-raw.csv -OutputDir .\output; "Exit code: $LASTEXITCODE" } *>&1 |
    Out-File .\evidence\run-on-another-machine.txt -Encoding utf8
```

## 5. Decisions

- **Unclear slash dates: convert or flag.** `4/12/2022` could be 12 April or 4 December. Every slash date in this file that proves an order is month first (`8/19/2024`, `2/14/2021`, `7/14/2023`, `9/30/2016`), and 1020's duplicate row confirms it with `2016-09-30`. So the script reads the unclear ones the same way and adds a note. The trade-off is a small chance of a wrong date, so the report lists them for HR. If a file gives no such proof, or mixed proof, the dates are flagged instead.
- **Flagged rows count in the department totals.** They are probably real employees, so leaving them out would make the totals too low. The trade-off is that the test record 1042 adds 400 000 to Finance until HR removes it, so the table shows the flagged part separately.
- **Email as the key, not EmployeeID.** The email identifies the person. If two different emails share an EmployeeID, both rows are flagged.
- **`Write-Host` for errors instead of `Write-Error`.** The sample header uses `Write-Error`, but it can print line numbers and code around the message, which looks like a stack trace. A plain red line plus `exit 1` is clearer. The trade-off is that the message does not go to the error stream, so other scripts should check the exit code.
- **PowerShell 5.1 as the minimum.** Version 7 is nicer to write for, but a colleague's Windows PC may only have 5.1. This is why the script contains no Cyrillic text: 5.1 misreads it in a file without a BOM.
- **CSV written with a BOM.** Without it, Excel can show Cyrillic names as garbage, which may be the "strange names" in the request.

## 6. Questions for HR

- What are the missing values for 1039, 1040 and 1041?
- Can 1042 be deleted?
- Are the hire dates for 1003 (2022-04-12) and 1016 (2018-12-01) right?

## 7. What I would do differently

- **Fix the export, not only the file.** A department drop-down and one date format in the HR system would remove most of this work.
- **Protect the outputs.** Both files contain salaries, so on a real job they should not go to a shared folder or a public repository.
