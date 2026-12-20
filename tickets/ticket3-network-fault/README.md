# Ticket 3 — "The intern cannot see the shared folder"

**From:** Madina S. (Accounts) **Date:** 20.12.2026

> **Note on the setup:** no pre-broken VMs were available, so the faults were injected with `tools/break-linux.sh` and `tools/break-windows.bat`. Each picks one of five faults at random and hides which one, so the diagnosis was done blind. The saved answer was checked only after each machine was fixed (last row of each transcript).

---

## 1. Request summary

Madina reported that the intern cannot open the shared folder and that "the internet is broken" on both new machines (one Windows, one Linux). Her own machine works, the new ones worked on Friday, and she needs them fixed today for reporting.

## 2. The real request

**What the request left out**
- *Which* machines: no hostnames or IP addresses, and not even which one the intern uses.
- *Where* the shared folder lives: no server name or path, so "cannot open the shared folder" could not be tested directly.
- *What changed* since Friday. That turned out to be the key question: on Linux a new config file dated Dec 20 (`/etc/netplan/60-office.yaml`) was the whole cause.

**What I assumed instead**
- That the new machines belong on the same network as a working machine: the VMware NAT network 192.168.192.0/24, gateway and DNS 192.168.192.2, addresses from DHCP. I took this from my healthy Lab 1 VM, which I checked first by mistake and then kept as the baseline.
- That the shared folder fails for the same reason as the internet. There is no file server in my lab, so I verified general connectivity (gateway, 8.8.8.8, google.com) instead of the folder itself.
- That the fix must survive a reboot, so I fixed the saved configuration, not only the running system, and restarted both machines to check.

**Where the request itself was wrong**
- **"The internet is broken"** — it wasn't. Madina's machine worked, and the Windows VM could reach 8.8.8.8 by IP the whole time before the adapter was switched off. The faults were on the new machines themselves.
- **"Both new computers have the problem"** suggests one shared fault. In fact there were **three different faults on two machines**: Linux had a static IP in the wrong network; Windows had its network adapter disabled *and* a hosts file that sent google.com to a fake address. One fix would not have solved the other machine.
- On Linux the error the user would see ("Temporary failure in name resolution") points at DNS, but DNS was fine — it only failed because nothing could leave the machine.

## 3. Solution and verification

| Machine | Fault | Fix (command line only) | Survives restart |
|---|---|---|---|
| Linux (bash) | `/etc/netplan/60-office.yaml` overrode DHCP with `192.168.50.10/24`, gateway `192.168.50.1` — a network that doesn't exist | `sudo mv /etc/netplan/60-office.yaml ~/60-office.yaml.broken` → `sudo netplan apply` | yes — no boot hang, 192.168.192.130, `ping google.com` OK |
| Windows (CMD) | Ethernet0 disabled | `netsh interface set interface name="Ethernet0" admin=enabled` | yes |
| Windows (CMD) | hosts file: `10.10.10.10 google.com` / `www.google.com` | `findstr /v /c:"10.10.10.10" …\hosts > %TEMP%\hosts.new` → `copy /y` back → `ipconfig /flushdns` | yes — hosts still clean, `ping google.com` OK |

Step-by-step tables with every dead end: `transcript-linux.md`, `transcript-windows.md`. Evidence: `evidence/INDEX.md`.

**How someone else can reproduce this**
1. On a working Ubuntu VM run `sudo bash tools/break-linux.sh` and reboot; on a working Windows VM run `tools\break-windows.bat` from an Administrator CMD and restart.
2. Diagnose bottom-up: adapter → address → route → ping gateway → ping 8.8.8.8 → ping a name → config files (`/etc/netplan/*.yaml`, `hosts`).
3. Fix in the saved config as in the table above, restart, and check `ping google.com`.
4. Only then compare with the saved answer (`sudo cat /root/.t3/answer`, `type C:\ProgramData\t3\answer.txt`).

**Peer check:** *(pending — to be done by a classmate on their own VMs, result in `evidence/peer-check.txt`)*

## 4. Decisions and shell comparison

- **Fix the saved config vs. patch the running system (Linux).** I could have changed the address and route live with `ip addr` / `ip route` — faster, but it disappears at the next reboot and the machine breaks again tomorrow. I fixed the netplan configuration instead and rebooted to prove it.
- **Move the bad file vs. edit or delete it (Linux).** Deleting `60-office.yaml` would be cleanest, and editing it would keep someone's intended static setup. I moved it out to `~/60-office.yaml.broken`: it can be put back in one command if someone really needed that static address, and it stays as evidence. The trade-off is a leftover file in the home folder that someone has to clean up later.
- **Stay on DHCP vs. set a correct static address.** DHCP is what worked on Friday and gives the right gateway and DNS automatically; a static address would need to be kept in step with the network by hand. I kept DHCP on both machines.
- **`findstr /v` vs. editing hosts in Notepad (Windows).** Notepad is easier to read, but the brief requires the command line and a filter command is repeatable and shows exactly what was removed. The trade-off: it drops *every* line containing 10.10.10.10, so I checked the file with `type` afterwards to make sure nothing else was lost.
- **Not chasing DNS on Linux.** The first visible error was a DNS error. I checked routing and the gateway first, because with 8.8.8.8 unreachable, DNS could not work anyway.

**Which shell made the search easier: bash.** The whole Linux network setup is in plain text files, so `sudo ls -l /etc/netplan/` showed a second, newer file and `sudo cat` showed it next to the healthy one. `ip route` printed `proto static` instead of `proto dhcp`, which pointed straight at the cause, and `script` recorded the session as text evidence. On Windows the same information is spread over `ipconfig`, `netsh`, `route print` and the hosts file; a disabled adapter simply **disappears** from `ipconfig` with no message, and `nslookup` then reported 127.0.0.1, which sent me the wrong way for a few minutes. CMD also has no session recorder, so I had to take screenshots and transcribe them. To be fair, `netsh interface show interface` said "Disabled" very clearly once I asked it.

## 5. What I would do differently

- **Run the fault script once, from the right shell.** I ran `break-windows.bat` twice (once from a normal CMD, once as Administrator), assumed the first run did nothing, and ended up with two Windows faults. The second one made `nslookup` show 127.0.0.1 and cost me time.
- **Check which machine I'm on first.** I diagnosed my healthy Lab 1 VM for about 5 minutes before realising it wasn't broken.
- **Record text from the first command on Windows** (`command >> log.txt`) instead of screenshots, so the evidence is text without transcribing.
- **Check `netsh interface show interface` again whenever `ipconfig` output changes** — the adapter vanishing was the clue, and I only checked its state at the end.
- **Test the real shared folder** (`net use` / `smbclient`) if a file server is available — I could only test general connectivity.
