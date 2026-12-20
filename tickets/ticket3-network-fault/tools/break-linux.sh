#!/usr/bin/env bash
# Ticket 3 fault injector (Linux).
# No ticket VMs were provided, so this script picks ONE of five network faults
# at random and does NOT say which. The answer is saved in /root/.t3/answer:
# only check it AFTER the diagnosis is finished, as the last verification row.
set -e
[ "$EUID" -eq 0 ] || { echo "Run it with sudo."; exit 1; }
IF=$(ip route | awk '/^default/{print $5; exit}')
[ -n "$IF" ] || { echo "No default route - VM already broken? Stopping."; exit 1; }

B=/root/.t3; mkdir -p "$B"; chmod 700 "$B"
cp -a /etc/netplan "$B/netplan.bak"; cp -a /etc/hosts "$B/hosts.bak"

F=/etc/netplan/60-office.yaml
N=$(( RANDOM % 5 + 1 ))
case $N in
1) cat > "$F" <<EOF
network:
  version: 2
  ethernets:
    $IF:
      dhcp4: true
      dhcp4-overrides:
        use-routes: false
EOF
;;
2) cat > "$F" <<EOF
network:
  version: 2
  ethernets:
    $IF:
      dhcp4: true
      dhcp4-overrides:
        use-dns: false
      nameservers:
        addresses: [10.255.255.1]
EOF
;;
3) cat > "$F" <<EOF
network:
  version: 2
  ethernets:
    $IF:
      dhcp4: false
      addresses: [192.168.50.10/24]
      routes:
        - to: default
          via: 192.168.50.1
EOF
;;
4) printf '10.10.10.10 google.com www.google.com\n' >> /etc/hosts ;;
5) ufw --force default deny outgoing >/dev/null; ufw --force enable >/dev/null ;;
esac
[ -f "$F" ] && chmod 600 "$F" && netplan apply 2>/dev/null || true
echo "$N" > "$B/answer"; chmod 600 "$B/answer"
clear; echo "One fault injected. Good luck."
