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

# 2. Esperar hasta que Flathub sea accesible tras el arranque (ej. mientras se configura el Wi-Fi)
until curl -fsSLI --max-time 5 https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1; do
    sleep 5
done

# 3. Instalar tus Flatpaks (de forma individual con reintentos para resistir cortes de Flathub)
flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

APPS=(
    com.bambulab.BambuStudio
    net.davidotek.pupgui2
    com.discordapp.Discord
    it.mijorus.gearlever
)

for app in "${APPS[@]}"; do
    for _ in 1 2 3; do
        if flatpak install -y --system --noninteractive flathub "$app"; then
            break
        fi
        flatpak repair --system >/dev/null 2>&1 || true
        sleep 5
    done
done

flatpak update -y --system --noninteractive

touch "$FLAG_FILE"
echo "Flatpaks configurados correctamente."
