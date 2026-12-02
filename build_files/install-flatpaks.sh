#!/usr/bin/env bash
set -euo pipefail

FLAG_FILE="/var/.kineticos-flatpaks-installed"

if [ -f "$FLAG_FILE" ]; then
    echo "Los Flatpaks ya fueron configurados. Omitiendo..."
    exit 0
fi

# 1. Eliminar Flatpaks preinstalados de Bazzite (apps KDE y Firefox duplicado)
for app in \
    io.github.DenysMb.Kontainer \
    org.kde.kcalc \
    org.kde.okular \
    org.mozilla.firefox \
    org.kde.haruna \
    org.kde.gwenview \
    org.gnome.Firmware
do
    flatpak uninstall -y --system --noninteractive "$app" >/dev/null 2>&1 || true
done

# 2. Esperar brevemente a que Flathub sea accesible tras el arranque
for _ in $(seq 1 10); do
    if curl -fsSLI https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1; then
        break
    fi
    sleep 3
done

# 3. Instalar tus Flatpaks
flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

flatpak install -y --system --noninteractive flathub \
    com.discordapp.Discord \
    com.bambulab.BambuStudio \
    net.davidotek.pupgui2

flatpak update -y --system --noninteractive

touch "$FLAG_FILE"
echo "Flatpaks configurados correctamente."
