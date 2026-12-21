#!/usr/bin/env bash
set -euo pipefail

INTERFACE="macvlan0"
PARENT="eth0"
MACVLAN_IP="192.168.178.200/24"
SAMBA_DNS="192.168.178.50"

# Macvlan-Interface erstellen, falls nicht vorhanden
if ! ip link show "$INTERFACE" >/dev/null 2>&1; then
    sudo ip link add "$INTERFACE" link "$PARENT" type macvlan mode bridge
fi

# IP-Adresse idempotent setzen
sudo ip addr replace "$MACVLAN_IP" dev "$INTERFACE"

# Interface aktivieren
sudo ip link set "$INTERFACE" up

# Route zum Samba-DNS-Server
sudo ip route replace "$SAMBA_DNS/32" dev "$INTERFACE" src "${MACVLAN_IP%/*}"

# Kubernetes Pod-Netzwerke
sudo ip route replace 172.20.210.0/24 via 192.168.178.210 dev "$PARENT"
sudo ip route replace 172.20.213.0/24 via 192.168.178.213 dev "$PARENT"
sudo ip route replace 172.20.214.0/24 via 192.168.178.214 dev "$PARENT"

# Samba DNS testen
nslookup dc.htdom.lan "$SAMBA_DNS"
nslookup -type=SRV _ldap._tcp.htdom.lan "$SAMBA_DNS"
nslookup -type=SRV _kerberos._udp.htdom.lan "$SAMBA_DNS"

