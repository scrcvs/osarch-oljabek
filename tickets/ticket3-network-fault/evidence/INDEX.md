# Evidence index

Text first; screenshots are kept only as the originals of the Windows text files (CMD has no session recorder like `script`).

| File | What it proves |
|---|---|
| `linux-01-session.txt` | Full recorded Linux session: wrong machine checked first, then the broken VM — static IP 192.168.50.10 in the wrong subnet, `60-office.yaml` as the cause, fix with `netplan apply`, working pings |
| `linux-02-after-reboot.txt` | Linux fix survives a reboot; fault script's answer (3) matches the diagnosis |
| `windows-01-first-look.txt` | Windows IP, gateway, DNS, adapter and route were normal at first; 8.8.8.8 answered; typo dead end |
| `windows-02-name-resolution.txt` | Names failed, nslookup used 127.0.0.1, hosts file poisoned (google.com → 10.10.10.10), firewall not the cause |
| `windows-03-adapter-gone.txt` | Second fault: Ethernet0 disabled and missing from ipconfig/netsh |
| `windows-04-fix.txt` | Adapter re-enabled, hosts cleaned, google.com resolves to its real IP |
| `windows-05-after-restart.txt` | Windows fixes survive a restart; fault script's answer (5) |
| `screenshots/windows-01…09.png` | Original screenshots the Windows text files were transcribed from |
| `screenshots/linux-01…04.png` | Screenshots of the broken Linux VM (same commands as in `linux-01-session.txt`, plus the after-reboot check) |
| `peer-check.txt` | *(pending)* another person following `README.md` section 3 on their own VMs |
