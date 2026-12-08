#!/bin/sh
# Mostra la IP de la VPN (tun0) si està connectada

IP=$(ip -4 -o addr show dev tun0 2>/dev/null | awk '{split($4, a, "/"); print a[1]; exit}')

if [ -n "$IP" ]; then
    echo "%{F#1bbf3e}󰆧 %{F#ffffff}$IP%{u-}"
else
    echo "%{F#1bbf3e}󰆧 %{u-} Disconnected"
fi
