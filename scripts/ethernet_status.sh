#!/bin/sh
# Mostra la IP de la interfície de la ruta per defecte (cable o wifi, sense la VPN)

IFACE=$(ip route show default 2>/dev/null | awk '$5 !~ /^tun/ {print $5; exit}')
IP=""
[ -n "$IFACE" ] && IP=$(ip -4 -o addr show dev "$IFACE" 2>/dev/null | awk '{split($4, a, "/"); print a[1]; exit}')

if [ -n "$IP" ]; then
    echo "%{F#2495e7}󰈀 %{F#ffffff}$IP%{u-}"
else
    echo "%{F#2495e7}󰈀 %{F#ffffff}Offline%{u-}"
fi
