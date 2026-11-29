# Lab 7 — CLI dojo: prep sheet

Run everything in **cmd** inside the Windows guest, from the lab folder, so the
relative `evidence\` path works:

```
cd /d <your repo>\Labs\lab07-cli-dojo
mkdir evidence\screenshots
```

Logging pattern for each challenge (`>>`, never `>`):

```
echo ===== #NN ===== >> evidence\output-all-challenges.txt
<command> >> evidence\output-all-challenges.txt 2>&1
```

> **Encoding trap (lab 5 again):** PowerShell 5.1's `>>` writes UTF-16, cmd writes
> OEM/ANSI — mixing them in one file gives garbage. If you need PowerShell, call it
> *from cmd*: `powershell -NoProfile -Command "..." >> evidence\output-all-challenges.txt 2>&1`

---

## Warm-up

| # | Command | Notes |
|---|---------|-------|
| 1 | `cd` | `cd` with no argument prints the current directory (PowerShell: `pwd`). |
| 2 | `hostname & whoami` | `whoami` alone already prints `COMPUTER\user`. Logged: `(hostname & whoami) >> evidence\output-all-challenges.txt 2>&1` |
| 3 | `mkdir C:\dojo\logs\old C:\dojo\backup` | cmd `mkdir` takes several paths and creates missing parents. |
| 4 | `(echo dojo started& echo %time%) > C:\dojo\notes.txt` | No space before `&`, or line 1 gets a trailing space. Show it with `type C:\dojo\notes.txt`. |
| 5 | `where ping` | → `C:\Windows\System32\PING.EXE` |

## Pipes and files

| # | Command | Notes |
|---|---------|-------|
| 6 | `ipconfig /all \| findstr /c:"IPv4" /c:"Default Gateway" /c:"DNS Servers"` | Plain `ipconfig` has no DNS line, so you need `/all`. A second DNS server sits on an unlabelled line and won't show up. |
| 7 | `tasklist > C:\dojo\procs.txt & type C:\dojo\procs.txt \| find /c /v ""` | `find /c /v ""` counts every line. |
| 8 | `start notepad`<br>`tasklist /fi "imagename eq notepad.exe"`<br>`taskkill /pid <PID>` | Three commands. Copy the PID from the tasklist output. |
| 9 | `findstr "ERROR" C:\dojo\logs\app.log` | 7 lines. |
| 10 | `type C:\dojo\logs\app.log \| find /v /c "INFO"` | **11** (7 ERROR + 4 WARN). Piping through `type` drops the `---- APP.LOG:` header. |
| 11 | `copy C:\dojo\logs\app.log C:\dojo\backup\`<br>`dir /s C:\dojo\app.log` | `dir /s` with a file name finds both copies in one command. Both should be **1,041 bytes**. |

## Streams, exit codes, network

| # | Command | Notes |
|---|---------|-------|
| 12 | `dir C:\nothing-here > nul 2> C:\dojo\errors.txt` | You need **both** redirects, because `dir` prints the "Volume in drive C…" header to stdout even when the path doesn't exist. Prove it with `type C:\dojo\errors.txt` → `File Not Found`. |
| 13 | `ping -n 1 <gateway> \| find "TTL=" > nul && echo gateway OK \|\| echo gateway DOWN` | Take the gateway from #6 (VirtualBox NAT is usually `10.0.2.2`). Check for `TTL=` instead of trusting ping's exit code, because ping returns 0 on "Destination host unreachable". |
| 14 | `findstr /n /i "user1" C:\dojo\logs\app.log` | **13 lines.** `user1` is a substring of `user10`–`user19`, so it matches 11 INFO lines (user1, user10–19) + ERROR user1 + WARN user1. Exact match: `findstr /n /i /r "user1\>" C:\dojo\logs\app.log` (`\>` = end of word) → 3 lines. |
| 15 | `sort /r C:\dojo\scores.txt` | 95 aidos, 88 dana, 79 timur, 72 zarina, 61 bekzat. This is a text sort, and it only comes out right because every score has two digits. For a numeric sort: `powershell -c "gc C:\dojo\scores.txt \| sort {[int]($_ -split ' ')[0]} -Desc"` |
| 16 | `tasklist /fi "memusage gt 51200"` | **Read-the-docs one** (`tasklist /?`): the filter is in **KB**, so 50 MB = 51200. PowerShell: `Get-Process \| Where-Object WorkingSet -gt 50MB` |
| 17 | `netstat -ano \| findstr ":135 "`<br>`tasklist /svc /fi "pid eq <PID>"` | The name is **svchost.exe**, which hosts the **RpcSs / RpcEptMapper** services (RPC endpoint mapper). One-liner: `powershell -c "Get-Process -Id (Get-NetTCPConnection -LocalPort 135 -State Listen).OwningProcess"` |

## Boss level

### 18 — hosts file (elevated)

Open an elevated cmd from the shell. Clicking the UAC box is the one allowed click:

```
powershell -Command "Start-Process cmd -Verb RunAs"
```

The new window starts in `C:\Windows\System32`, so **`cd /d` back to the lab folder** before logging.

```
copy C:\Windows\System32\drivers\etc\hosts C:\dojo\hosts.bak
(echo.& echo 127.0.0.1 dojo.test)>> C:\Windows\System32\drivers\etc\hosts
ipconfig /flushdns
ping -n 1 dojo.test
```
→ `Pinging dojo.test [127.0.0.1]`. The `echo.` prevents the entry from being glued to the last line if the file doesn't end in a newline.

Undo:
```
findstr /v /c:"dojo.test" C:\Windows\System32\drivers\etc\hosts > C:\dojo\hosts.new
copy /y C:\dojo\hosts.new C:\Windows\System32\drivers\etc\hosts
ipconfig /flushdns
ping -n 1 dojo.test
```
→ `Ping request could not find host dojo.test.` (`.test` is a reserved TLD, so real DNS will never answer it.)

### 19 — every file with path and size

```
for /r C:\dojo %f in (*) do @echo %~ff %~zf
```
`%~f` = full path, `%~z` = size in bytes, and `(*)` matches files only. **Inside a .bat, write `%%f`.**
Alternatives: `forfiles /p C:\dojo /s /c "cmd /c if @isdir==FALSE echo @path @fsize"` or
`powershell -c "gci C:\dojo -Recurse -File | select FullName,Length"`.

### 20 — robocopy mirror + exit codes (read-the-docs one: `robocopy /?`)

Put each `echo %errorlevel%` on its **own line**. In `a & echo %errorlevel%` the `%errorlevel%` is expanded before robocopy runs.

```
robocopy C:\dojo\logs C:\dojo\backup\logs /mir /log+:C:\dojo\robocopy.log /tee
echo %errorlevel%
echo new> C:\dojo\logs\new.txt
robocopy C:\dojo\logs C:\dojo\backup\logs /mir /log+:C:\dojo\robocopy.log /tee
echo %errorlevel%
del C:\dojo\logs\new.txt
robocopy C:\dojo\logs C:\dojo\backup\logs /mir /log+:C:\dojo\robocopy.log /tee
echo %errorlevel%
robocopy C:\dojo\logs C:\dojo\backup\logs /mir /log+:C:\dojo\robocopy.log /tee
echo %errorlevel%
```

| Run | Expected | Why |
|-----|----------|-----|
| first mirror | **1** | Files were copied (app.log, plus the `old` dir created). |
| after adding new.txt | **1** | One new file copied. |
| after deleting it | **2** | Extra file found in the destination; `/mir` purged it. |
| once more | **0** | Already in sync, nothing done. |

robocopy's code is a bitmask: 1 = copied, 2 = extras, 4 = mismatches, 8 = failures, 16 = fatal. **Anything below 8 is success.**
`/log+` appends so all four runs stay in the log. `/tee` keeps the output on screen as well (plain `/log` hides it).

---

## Before you push
- One `chNN.png` per solved challenge, showing the terminal + clock.
- Your repo uses `Labs/` (capital L), but the brief says `labs/lab07-cli-dojo`. GitHub paths are case-sensitive, so keep it consistent with your earlier labs (or ask your instructor).
- `git add Labs/lab07-cli-dojo && git commit -m "Lab 7: CLI dojo" && git push`
