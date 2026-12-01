#!/usr/bin/env bash
set -euo pipefail

FLAG_FILE="/var/.kineticos-flatpaks-installed"

if [ -f "$FLAG_FILE" ]; then
    echo "Los Flatpaks ya fueron instalados. Omitiendo..."
    exit 0
fi

# Esperar brevemente a que Flathub sea accesible tras el arranque
for _ in $(seq 1 10); do
    if curl -fsSLI https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1; then
        break
    fi
    sleep 3
done

flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

flatpak install -y --system --noninteractive flathub \
    com.discordapp.Discord \
    com.bambulab.BambuStudio \
    net.davidotek.pupgui2

flatpak update -y --system --noninteractive

touch "$FLAG_FILE"
echo "Flatpaks instalados correctamente."
