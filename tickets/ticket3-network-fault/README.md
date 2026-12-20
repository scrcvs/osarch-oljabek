# Ticket 3 — "The intern cannot see the shared folder"

**From:** Madina S. (Accounts) **Date:** 20.12.2026

---

## 1. What was asked

> **Note on the setup:** no pre-broken VMs were available, so the faults were injected with `tools/break-linux.sh` and `tools/break-windows.bat`. Each picks one of five faults at random and hides which one, so the diagnosis was done blind. The saved answer was checked only after the transcript was finished (last row of each transcript).

Madina reported that "the internet is broken" on both new machines and that the intern cannot open the shared folder. It worked on Friday, and her own machine is fine. So the fault is on the two new machines, not on the office network.

## 2. What was actually wrong

### Windows VM

Two faults, because the fault script was run twice (once from a normal CMD that I wrongly assumed did nothing, once as Administrator):

1. **The network adapter was disabled** (`netsh interface show interface` → Ethernet0: Disabled, Disconnected). With no adapter, Windows had no DNS server at all, which is why `nslookup` fell back to 127.0.0.1. **Fix:** `netsh interface set interface name="Ethernet0" admin=enabled`.
2. **The hosts file was poisoned**: two added lines sent `google.com` and `www.google.com` to the fake address 10.10.10.10. **Fix:** removed them with `findstr /v`, copied the clean file back, and ran `ipconfig /flushdns`.

After a restart the adapter stayed enabled, the hosts file stayed clean and `ping google.com` worked (142.251.20.101). The saved answer was 5 (adapter disabled); that file keeps only the last run, so the hosts fault came from the other run.

### Linux VM

The interface was up, but it had a **static address in the wrong network**: 192.168.50.10 with gateway 192.168.50.1. The VMware network is 192.168.192.0/24 with gateway 192.168.192.2, so the "gateway" does not exist and no traffic can leave. The name-resolution error is a side effect of that, not a separate DNS fault.

The cause was an extra netplan file, `/etc/netplan/60-office.yaml` (dated Dec 20), which overrides the installer's `dhcp4: true` with `dhcp4: false` and the wrong static address. **Fix:** moved that file out (`~/60-office.yaml.broken`, kept as evidence) and ran `sudo netplan apply`. DHCP returned 192.168.192.130 with gateway 192.168.192.2, and both `ping 8.8.8.8` and `ping google.com` work. After a reboot the boot no longer hangs and the network still works, so the fix is permanent. The injector's saved answer (3 = wrong-subnet static IP) was checked only at the end and matched.

## 3. What I did

Full step-by-step tables are in `transcript-linux.md` and `transcript-windows.md`. In short, on both machines I went up the layers in the same order: adapter → IP address → route → ping by IP → ping by name → config files. Then I fixed the cause in the saved configuration, not only in the running system, and restarted to prove the fix stays.

| Machine | Time | Found | Fixed | Survives restart |
|---|---|---|---|---|
| Linux | 22:09–22:25 | static IP in the wrong subnet, set in `/etc/netplan/60-office.yaml` | moved the file out, `netplan apply` | yes |
| Windows | 22:46–23:06 | adapter disabled + fake google.com lines in `hosts` | `netsh … admin=enabled`, cleaned `hosts`, `flushdns` | yes |

Dead ends I kept in the transcripts: checking a healthy VM first (Linux, about 5 minutes), pasting a block of commands into a sudo password prompt, the wrong shared-folder name, a typo (`google.coms`), and assuming one of the two fault-script runs did nothing.

## 4. Evidence

- `evidence/ticket3-linux.log` — full recorded terminal session of the Linux VM (`script -a`), both the wrong-machine check and the real diagnosis and fix
- `evidence/windows-01.png` … `windows-09.png` — screenshots of every CMD step on the Windows VM, in order (CMD has no built-in session recorder like `script`)
- `evidence/linux-01.png` … `linux-04.png` — screenshots of the broken Linux VM: diagnosis, netplan files, fix, reboot test

## 5. Which shell made the search easier, and why

**Bash made the search easier.** The whole network setup on Linux is in plain text files, so one command (`sudo cat /etc/netplan/*.yaml`) showed both the healthy file and the bad one side by side, with the date on the bad one. `ip -br addr` and `ip route` are short and show `proto dhcp` vs `proto static`, which pointed straight at the cause. `script` also recorded the whole session as evidence. On Windows the same information is spread over `ipconfig`, `netsh`, `route print` and the hosts file. A disabled adapter simply **disappears** from `ipconfig` without any message, and `nslookup` then reported 127.0.0.1, which sent me in the wrong direction for a few minutes. To be fair to CMD, `netsh interface show interface` stated "Disabled" very clearly once I asked the right question.
