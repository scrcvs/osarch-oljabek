Q1 :



Answer : Stop-Service -Force

Path: Get-Command service -> Get-Help Stop-Service -Examples -> Get-Help Stop-Service -Parameter Force



Q2 :



Answer : Get-Command -Noun Process

Path : Get-Help Get-Command -Full -> Get-Command -Noun \* -> Get-Command -Noun \* | Select-Object Noun -Unique -> Get-Command -Noun Process



Q3 :



Answer: -Recurse (goes into subfolders) and -Depth (limits how many levels deep).

Path : Get-Help Get-ChildItem -Parameter \* -> Get-ChildItem -Path "C:\\Users" -Recurse -Depth 2



Q4 :

&#x20;

Answer: Get-ChildItem -Hidden -File

Path: Get-Help Get-ChildItem -Full -> Get-ChildItem -Hidden -> Get-ChildItem -Hidden -File



Q5 :



Answer: Get-Alias ?, %, sort

Path: Get-Command \*alias\* -> Get-Alias ?, %, sort



Q6 :

Answer: Get-Content with -Tail 10

Path: Get-Help Get-Content -Full -> Get-Content "file.txt" -Tail 10



Q7 :



Answer: about\_Comparison\_Operators and -ceq

Path: Get-Help about\_\* -> Get-Help about\_Comparison\_Operators



Q8 :



Answer: WorkingSet (or WS / WorkingSet64)

Path: Get-Process | Select-Object -First 1 -> Get-Process | Select-Object -First 1 | Format-List \*



Q9 :



Answer: Get-Process | Sort-Object -Property CPU -Descending | Select-Object -First 5 -Property Name, CPU

Path: Get-Help Get-Process -> Get-Help Sort-Object -Full -> Get-Help Select-Object -Full



Q10 :

Answer: Test-NetConnection with -Port

Path: Get-Help Test-NetConnection -Full -> Get-Help Test-NetConnection -Parameter Port -> Get-Command Test-NetConnection -Syntax



Q11 :

Answer: Import-Csv with -Delimiter ";"

Path: Get-Help Import-Csv -> Get-Help Import-Csv -Parameter Delimiter -> Get-Command Import-Csv -Syntax



Q12 :



Answer: \[Paste your Get-ExecutionPolicy -List output here] and about\_Execution\_Policies

Path: Get-Help Get-ExecutionPolicy -Full -> Get-Help about\_Execution\_Policies -> Get-ExecutionPolicy -List



q13 :



Answer: Get-WinEvent -LogName System -MaxEvents 20

Path: Get-Help Get-WinEvent -Full -> Get-Help Get-WinEvent -Parameter LogName -> Get-Help Get-WinEvent -Parameter MaxEvents -> Get-WinEvent -LogName System -MaxEvents 20



Q14 :



Answer: System.DateTime and .AddDays(30) (e.g., (Get-Date).AddDays(30))

Path: Get-Help Get-Date -Full -> Get-Date | Get-Member -> Get-Date | Get-Member -MemberType Method -> (Get-Date).AddDays(30)



Q15 :



Answer: -WhatIf, documented in about\_CommonParameters

Path: Get-Help about\_CommonParameters -> Get-Help about\_CommonParameters -Full -> Get-Help about\_CommonParameters -Examples









CMD Comparison



Q1 (Stop a service + force)

\- \*\*CMD command:\*\* `sc stop <ServiceName>` (no `-Force` equivalent for dependent services; `sc` only provides `EnumDepend` to list dependencies).

\- \*\*Path:\*\* `help` -> `sc /?`



Q3 (Subfolders + depth limit)

\- \*\*CMD command:\*\* `dir /S` (goes into subfolders; no equivalent exists in CMD to limit recursion depth, confirmed by checking all switches in `dir /?`).

\- \*\*Path:\*\* `help` -> `dir /?`



Q4 (Hidden files only)

\- \*\*CMD command:\*\* `dir /A:H-D` (`H` selects hidden items and `-D` excludes directories).

\- \*\*Path:\*\* `help` -> `dir /?`



Closing Paragraph

CMD was noticeably harder to get answers out of than PowerShell, especially on Q1, Q3, and Q4. For Q1, running `sc /?` didn't even parse cleanly—it printed an unrecognized command error before dumping a long list of subcommands without showing any equivalent to PowerShell's `-Force` parameter, whereas `Get-Help Stop-Service -Parameter Force` confirmed the exact behavior immediately. On Q3 and Q4, `dir /?` gave a dense screen of single-letter switches (`/S`, `/A:H-D`) with no usage examples and no mention of depth limits, so I had to read every flag just to confirm CMD has no equivalent to `-Depth`, while `Get-Help Get-ChildItem -Full` laid out every parameter clearly with examples.

