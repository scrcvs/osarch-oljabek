# Lab 7 — CLI dojo

Windows guest, cmd only, no graphical tools. Evidence: `evidence/output-all-challenges.txt` and `evidence/screenshots/chNN.png`.

| # | Challenge | Command | Time |
|---|-----------|---------|------|
| 1 | Print the full path of the directory you are in. | `cd` | |
| 2 | Show the name of this computer and the account you are logged in as. | `hostname & whoami` | |
| 3 | With one command, create C:\dojo\logs\old and C:\dojo\backup. | `mkdir C:\dojo\logs\old C:\dojo\backup` | |
| 4 | With one line, create C:\dojo\notes.txt containing "dojo started" on the first line and the current time on the second. | `(echo dojo started& echo %time%) > C:\dojo\notes.txt` | |
| 5 | Show the full path of the ping program that runs when you type ping. | `where ping` | |
| 6 | Show your IPv4 address, default gateway and DNS servers — and no other lines of ipconfig's output. | `ipconfig /all \| findstr /c:"IPv4" /c:"Default Gateway" /c:"DNS Servers"` | |
| 7 | Save the list of running processes to C:\dojo\procs.txt, then print how many lines the file has. | `tasklist > C:\dojo\procs.txt & type C:\dojo\procs.txt \| find /c /v ""` | |
| 8 | Start Notepad from the shell, find its PID, and end it by PID. | `start notepad` → `tasklist /fi "imagename eq notepad.exe"` → `taskkill /pid <PID>` | |
| 9 | Print only the ERROR lines of app.log. | `findstr "ERROR" C:\dojo\logs\app.log` | |
| 10 | Print how many lines of app.log are not INFO lines. | `type C:\dojo\logs\app.log \| find /v /c "INFO"` | |
| 11 | Copy app.log into C:\dojo\backup, then show the size of both copies with one dir command. | `copy C:\dojo\logs\app.log C:\dojo\backup\` → `dir /s C:\dojo\app.log` | |
| 12 | Run dir C:\nothing-here so that nothing appears on screen and the error message ends up in C:\dojo\errors.txt. | `dir C:\nothing-here > nul 2> C:\dojo\errors.txt` | |
| 13 | In one line: ping your gateway once and print "gateway OK" if it answers, otherwise "gateway DOWN". | `ping -n 1 <gateway> \| find "TTL=" > nul && echo gateway OK \|\| echo gateway DOWN` | |
| 14 | Print every line of app.log that mentions user1, case-insensitive, with line numbers. Explain why there is more than one. | `findstr /n /i "user1" C:\dojo\logs\app.log` | |
| 15 | Print scores.txt sorted from the highest score to the lowest. | `sort /r C:\dojo\scores.txt` | |
| 16 | List only the processes using more than 50 MB of memory. | `tasklist /fi "memusage gt 51200"` | |
| 17 | Find which process is listening on TCP port 135. Give its name, not just its PID. | `netstat -ano \| findstr ":135 "` → `tasklist /svc /fi "pid eq <PID>"` | |
| 18 | Make dojo.test resolve to 127.0.0.1, prove it with ping, then undo the change and prove that too. | see notes below | |
| 19 | List every file (not directory) under C:\dojo, including subfolders, with its path and size in bytes. | `for /r C:\dojo %f in (*) do @echo %~ff %~zf` | |
| 20 | Mirror C:\dojo\logs to C:\dojo\backup\logs with a log file; add, mirror; delete, mirror; mirror again. Print and explain each exit code. | `robocopy C:\dojo\logs C:\dojo\backup\logs /mir /log+:C:\dojo\robocopy.log /tee` then `echo %errorlevel%` | |

> Fill in **Time** as you solve each one, and replace any command above with the exact one you actually typed.

## Explanations

**#14 — why more than one line:** findstr matches substrings, and `user1` is also the beginning of `user10` … `user19`. That gives 11 INFO lines plus the ERROR and WARN lines for user1, 13 in total. `findstr /r "user1\>"` matches the whole word only and returns 3 lines.

**#17:** port 135 is owned by `svchost.exe` running the RpcSs / RpcEptMapper services (the RPC endpoint mapper).

**#18:** (elevated cmd)
```
(echo.& echo 127.0.0.1 dojo.test)>> C:\Windows\System32\drivers\etc\hosts
ipconfig /flushdns & ping -n 1 dojo.test
findstr /v /c:"dojo.test" C:\Windows\System32\drivers\etc\hosts > C:\dojo\hosts.new
copy /y C:\dojo\hosts.new C:\Windows\System32\drivers\etc\hosts
ipconfig /flushdns & ping -n 1 dojo.test
```

**#20 exit codes:**

| Run | Code | Meaning |
|-----|------|---------|
| 1st mirror | 1 | Files copied. |
| after adding a file | 1 | The new file was copied. |
| after deleting it | 2 | An extra file was found in the destination and purged by /mir. |
| once more | 0 | Nothing to do; source and destination are identical. |

Codes below 8 mean success; 8 and above mean failures.
