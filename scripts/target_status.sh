#!/bin/sh
# Mostra l'objectiu definit amb "settarget <ip> <nom>" a la zsh

TARGET_FILE="$HOME/.config/bin/target"
ip_address=""
machine_name=""
[ -r "$TARGET_FILE" ] && read -r ip_address machine_name < "$TARGET_FILE"

if [ -n "$ip_address" ] && [ -n "$machine_name" ]; then
    echo "%{F#e51d0b}󰓾 %{F#ffffff}$ip_address%{u-} - $machine_name"
else
    echo "%{F#e51d0b}󰓾 %{u-}%{F#ffffff} No target"
fi
