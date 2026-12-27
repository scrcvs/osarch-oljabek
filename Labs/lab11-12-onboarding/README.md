# Labs 11 + 12 — One tool, two shells, one new employee

One small admin tool written twice: `scripts/tool.sh` (bash) and `scripts/tool.ps1` (PowerShell). It shows the state of the machine and onboards a new employee.

## How to run it

| # | Entry | bash | PowerShell |
|---|---|---|---|
| – | Menu | `./tool.sh` | `.\tool.ps1` |
| 1 | Disk usage | `./tool.sh disk` | `.\tool.ps1 -Action Disk` |
| 2 | Who is logged on | `./tool.sh users` | `.\tool.ps1 -Action Users` |
| 3 | Show one account and its groups | `./tool.sh check dabenova` | `.\tool.ps1 -Action Check -UserName dabenova` |
| 4 | Onboard a new employee | `sudo ./tool.sh newuser dabenova` | `.\tool.ps1 -Action NewUser -UserName dabenova` (as Administrator) |
| – | Help | `./tool.sh -h` | `Get-Help .\tool.ps1 -Examples` |

Exit codes, the same in both: `0` ok, `1` could not do it (no such account, no admin rights), `2` wrong call, `3` the account already exists.

The files in `evidence/` are recorded by `scripts/record-linux.sh` and `scripts/record-windows.ps1`. They run the commands from the brief one after another and save the real output. The passwords are typed by hand and are not recorded.

## End state

What the account must look like when entry 4 is done:

| Item | Linux | Windows | Why |
|---|---|---|---|
| Account | `dabenova` | `dabenova` | One personal account per employee, with the same name on both systems, so every action in the logs belongs to one person |
| Groups | its own group `dabenova` + `staff` | `Users` + `staff` | **own group**: new files belong to her alone and not to a shared group. **`Users`**: needed to log on to the PC and run installed programs; `New-LocalUser` does not add it by itself. **`staff`**: opening the files shared by all employees; access is given to the group once, not to each person |
| Administrator rights | not in `sudo` | not in `Administrators` | Least privilege: office work does not need them, and a stolen password then cannot change the whole system |
| Home directory | `/home/dabenova`, mode `750` | — (created at first logon) | The owner can do everything, her own group can read, everybody else sees nothing |
| Password | set by the admin, must be changed at first login | the same | The admin knows the first password, so it must stop working as soon as she logs in |

## Which shell was easier

1. **Disk usage: bash.** `df -h` already prints sizes in GB and a use percentage. `Get-PSDrive` returns plain bytes in `Used` and `Free`, so I had to divide by `1GB` and format the columns myself.
2. **Who is logged on: bash.** `who` is there on every Linux, and the only extra case is an empty result. `quser` does not exist on Windows Home and is an old `.exe` that returns text, not objects, so the script has to check for it first and turn its error output into normal lines.
3. **Show one account: bash.** `id` prints the user and all groups on one line and gives a clear exit code. `net user` prints about 25 lines, and the groups have to be found near the bottom. It does show one thing `id` does not: when the password was last set.
4. **Onboarding: bash for creating the account, PowerShell for errors.** `useradd -m -s /bin/bash -G staff` makes the account, home directory and group membership in one command; PowerShell needs `New-LocalUser` and two `Add-LocalGroupMember` calls. But one `try/catch` in PowerShell handles a failure in any of these steps, while in bash the `passwd` failure needed its own loop.

For bad input, bash was also easier: a `case` with `*)` catches a wrong entry. The PowerShell `ValidateSet` needed a workaround (below).

## What did not work the first time

- **`ValidateSet` gave the wrong kind of error.** On the script's own `param()`, `-Action Dsk` is rejected before the first line of the script runs: a long red error and exit code 1, not one line and exit code 2. Fix: `ValidateSet` is on a small function, `Resolve-Entry`, and the script catches its error.
- **The bash `trap` was silent inside functions.** With only the three required lines, a command that fails inside a function stops the script without any message, because functions do not inherit the `ERR` trap. Fix: `set -o errtrace` on line 4.
- **`passwd` could leave a half-made account.** If the two passwords do not match, `passwd` fails and `set -e` stops the script after `useradd`. The next run then refuses, because the account exists. Fix: three attempts, then a message with the commands that finish the job.
- **`Permission denied` when starting the script.** The execute bit was lost when the folder was copied. Fix: `chmod +x scripts/tool.sh`.
