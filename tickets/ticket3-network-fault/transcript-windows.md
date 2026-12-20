# Transcript — Windows VM

Shell: CMD
Date: 20.12.2026
VM: Ticket1-Windows11 (DESKTOP-MITQ35D, Windows 11 LTSC, VMware NAT network 192.168.192.0/24)

Fault injected with `tools/break-windows.bat` (random, hidden choice), then the VM was restarted.
Rows are written while working, in the order the commands were run. Dead ends stay in.

| Command | What I expected | What I got | What I concluded |
|---|---|---|---|
| `ipconfig /all` | something wrong: 169.254.x.x, a static IP, or a strange DNS server | DHCP Enabled: Yes, IPv4 192.168.192.132/24, gateway 192.168.192.2, DNS 192.168.192.2 | address, mask, gateway and DNS server all look normal for the VMware NAT network — the fault is not in the IP settings |
| `netsh interface show interface` | adapter disabled | Ethernet0: Enabled, Connected | adapter is on |
| `route print` | missing 0.0.0.0 route | 0.0.0.0 → 192.168.192.2, no persistent routes | routing fine |
| `ping 8.8.8.8` | maybe a timeout | 4 received, 0% loss, 103 ms | traffic leaves the machine by IP, so it's not the adapter, routing or a firewall blocking all traffic |
| `ping google.coms` | reply or a DNS error | "could not find host google.coms" | dead end: typo (`.coms`), so this tells me nothing. Retyping it correctly |
| *(reopened CMD as Administrator — the first window was not elevated)* | | | |
| `ping google.com` | reply (8.8.8.8 works) | "could not find host google.com" | the fault is in **name resolution**: IP works, names don't |
| `nslookup google.com` | answer from 192.168.192.2 | "Default servers are not available", Server: UnKnown, Address: **127.0.0.1**, no response | Windows is asking 127.0.0.1 (itself) for names, not 192.168.192.2 as `ipconfig` showed earlier — something changed the DNS server |
| `type C:\Windows\System32\drivers\etc\hosts` | only comments | two extra lines at the end: `10.10.10.10 google.com`, `10.10.10.10 www.google.com` | hosts file has been tampered with: google.com is sent to a fake address |
| `netsh advfirewall show allprofiles` | maybe BlockOutbound | all profiles ON, BlockInbound,AllowOutbound | firewall is at default, not the cause |
| (ran break-windows.bat twice) | — | first run from a normal CMD, second as Administrator | assumed the normal-CMD run did nothing because the script quits without admin rights — the next rows show this was wrong |
| `ipconfig /all \| findstr /i "DNS DHCP"` | DHCP Enabled: Yes, DNS Servers: 192.168.192.2 | only "Primary Dns Suffix" — **no Ethernet0 lines at all** | the Ethernet adapter has disappeared from ipconfig since my first check |
| `netsh interface ipv4 show dnsservers` | Ethernet0 → 192.168.192.2 | only "Loopback Pseudo-Interface 1", no Ethernet0 | Windows has no working network adapter now. That's why nslookup used 127.0.0.1: there is no real DNS server left |
| `ping www.google.com` | 10.10.10.10 from hosts, or a reply | "could not find host" | consistent with no adapter |
| `nslookup google.com 192.168.192.2` | answer from the real DNS server | No response from server | can't reach the DNS server at all — not a DNS problem, the machine is offline. **Two faults, not one**: the hosts file, plus a second change made by the other run |
| `netsh interface show interface` | Ethernet0 Disabled | Ethernet0: **Disabled, Disconnected** | second fault confirmed: the adapter was switched off (admin state Disabled, not a cable problem) |
| `netsh interface set interface name="Ethernet0" admin=enabled` | adapter turns on | no output | — |
| `ipconfig /all` | Ethernet0 back with a DHCP address | Ethernet0 back: DHCP Yes, 192.168.192.132, gateway and DNS 192.168.192.2, new lease 11:58:48 PM | adapter fixed. This setting is stored, so it should survive a restart (checked later) |
| `ping 8.8.8.8` | reply | 4 received, 0% loss, 103 ms | connectivity by IP is back. Names still need the hosts fix |
| `findstr /v /c:"10.10.10.10" …\hosts > %TEMP%\hosts.new` | a copy of hosts without the fake lines | no output | — |
| `copy /y %TEMP%\hosts.new …\hosts` | hosts replaced | 1 file(s) copied | — |
| `ipconfig /flushdns` | cache cleared, so Windows forgets the old fake answer | Successfully flushed the DNS Resolver Cache | — |
| `type …\hosts` | only the comments | only the default comments, the two 10.10.10.10 lines are gone | hosts file is clean |
| `ping google.com` | a real Google IP, not 10.10.10.10 | [142.251.20.101], 4 received, 0% loss, ~92 ms | names work again — both faults fixed |
| `nslookup google.com` | answer from 192.168.192.2 | first try "DNS request timed out", then google.com(.localdomain) → 142.251.20.101 | DNS server answers. The first timeout and the `.localdomain` suffix are normal quirks of VMware's NAT DNS, not part of the fault — not chasing them |
| `shutdown /r /t 0`, then `ping google.com` | reply after restart | replies, average 92 ms | **both fixes survive a restart** |
| `type …\hosts` (after restart) | still clean | only the default comments | hosts fix is permanent |
| `type C:\ProgramData\t3\answer.txt` | the fault number, checked only now | **5** (adapter disabled) | matches what I found. The file only keeps the **last** run's answer, so the hosts fault (no. 4) came from the earlier run — that confirms the two-faults conclusion |
