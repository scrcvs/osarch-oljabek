# Transcript — Linux VM

Shell: bash
Date: 20.12.2026
VM: ubuntu-lab1 (Ubuntu 26.04.1 LTS, VMware NAT network 192.168.192.0/24)
Session log: `evidence/linux-01-session.txt` (recorded with `script -a`)

Rows are written while working, in the order the commands were run. Dead ends stay in.

## Part A — 21:43, checked the wrong machine first

| Command | What I expected | What I got | What I concluded |
|---|---|---|---|
| `ip -br link` | ens33 DOWN if this is the broken VM | ens33 UP, LOWER_UP | adapter fine |
| `ip -br addr` | no address or a wrong one | 192.168.192.130/24 | normal DHCP address from VMware NAT |
| `ip route` | missing default route | default via 192.168.192.2 dev ens33 proto dhcp | routing fine |
| `cat /etc/netplan/*.yaml` | the network config | Permission denied | dead end: netplan files are root-only, need `sudo` |
| `sudo cat /etc/netplan/*.yaml` (with the next 9 commands pasted in one go) | the config | the pasted commands went into the sudo password prompt → "Authentication failed" ×3, "maximum 3 incorrect attempts" | dead end: pasted a whole block at once, so the other commands were typed as my password. Run commands one at a time when sudo asks for a password |
| `ping -c3 8.8.8.8` | reply | 3 received, 0% loss, ~103 ms | this machine reaches the internet by IP |
| `ping -c3 google.com` | failure if this VM is the broken one | 3 received, 0% loss, ~93 ms | **this VM has full internet — wrong machine.** It is my Lab 1 VM, not a broken one. Dead end, about 5 minutes lost |
| `cat /etc/resolv.conf` / `resolvectl status` | a DNS server | 127.0.0.53 stub → 192.168.192.2 | DNS fine (kept as the "healthy" baseline to compare with later) |
| `sudo ufw status verbose` | maybe a firewall rule | Status: inactive | no firewall |

No pre-broken VMs were available, so a fault was injected with `tools/break-linux.sh` (random, hidden choice). Part A turned out useful: it is the record of what this VM looks like when it works.

## Part B — 22:09, the broken VM

| Command | What I expected | What I got | What I concluded |
|---|---|---|---|
| (boot) | normal boot | hangs on `systemd-networkd-wait-online.service … (24s / no limit)` for ~2 min | the network never became ready at boot — the fault is in the saved config, not a one-off glitch |
| `ip -br link` | ens33 UP | UP, LOWER_UP | adapter fine, layers 1–2 OK |
| `ip -br addr` | 192.168.192.x from DHCP (as in Part A) | 192.168.50.10/24 | **wrong subnet** — not the address DHCP gave before |
| `ip route` | default via 192.168.192.2 | default via 192.168.50.1 dev ens33 **proto static** | someone set a static IP and gateway by hand |
| `ping -c3 8.8.8.8` | reply | Destination Host Unreachable ×3, 100% loss | nothing leaves the machine — the gateway can't be found |
| `ping -c3 google.com` | reply | Temporary failure in name resolution | looks like DNS, but it's a side effect: with no route out, DNS can't work either. Did not chase DNS this time (learned from the example) |
| `ping -c3 192.168.50.1` | no reply (if the gateway is fake) | Destination Host Unreachable ×3, 100% loss | confirmed: the gateway 192.168.50.1 does not exist on this network |
| `sudo ls -l /etc/netplan/` | one file, `00-installer-config.yaml` | two files: `00-installer-config.yaml` (Oct 18) and **`60-office.yaml` (Dec 20 17:08 UTC)** | a second, newer config file appeared — that's the change since "it worked on Friday" |
| `sudo cat /etc/netplan/*.yaml` | dhcp4: true | 00-installer: `dhcp4: true`; 60-office: `dhcp4: false`, `addresses: [192.168.50.10/24]`, `routes: default via 192.168.50.1` | **the actual cause.** Netplan reads files in order and the later one wins, so 60-office.yaml turns DHCP off and forces the wrong static address and gateway |
| `sudo mv /etc/netplan/60-office.yaml ~/60-office.yaml.broken` | file moved out (kept as evidence, not deleted) | no output | the bad config is out of the way |
| `sudo netplan apply` | config reloaded | no output, no errors | — |
| `ip -br addr` | 192.168.192.x from DHCP | 192.168.192.130/24 | DHCP is back, same address as in Part A |
| `ip route` | default via 192.168.192.2 | default via 192.168.192.2 dev ens33 proto dhcp | correct gateway again |
| `ping -c3 8.8.8.8` | reply | 3 received, 0% loss, ~104 ms | traffic leaves the machine |
| `ping -c3 google.com` | reply | 142.251.20.101, 3 received, 0% loss, ~95 ms | DNS works too — confirms the DNS error was only a side effect. Fixed in the config file, so it should survive a reboot (checked next) |
| `sudo reboot` | boots without hanging, network up | boot did **not** hang on `wait-online` this time; login banner shows "IPv4 address for ens33: 192.168.192.130" | the fix is in the config file, so it is permanent |
| `ip -br addr` (after reboot) | 192.168.192.130 | 192.168.192.130/24 | DHCP still in use after reboot |
| `ping -c3 google.com` (after reboot) | reply | 3 received, 0% loss, ~93 ms | **fixed, and it survives a reboot** |
| `sudo cat /root/.t3/answer` | 3 (the wrong-subnet static IP fault) | 3 | the injector's saved answer matches my diagnosis — checked only now, after the fix |
| `cp ~/ticket3-linux.log /mnt/hgfs/Downloads/` | log copied to the host | Not a directory | dead end: wrong share name, mine is called Lab4Share |
| `cp ~/ticket3-linux.log /mnt/hgfs/Lab4Share/` | copied | Not a directory (twice) | the shared folder wasn't mounted after the reboot |
| `sudo vmhgfs-fuse .host:/ /mnt/hgfs -o allow_other`, then `cp` again | copied | no error | log copied out → `evidence/linux-01-session.txt` |
