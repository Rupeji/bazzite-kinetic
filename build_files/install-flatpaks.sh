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

# 2. Esperar hasta 5 minutos a que Flathub sea accesible tras el arranque
MAX_INTENTOS=60
INTENTO=0
until curl -fsSLI --max-time 5 https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1; do
    INTENTO=$((INTENTO + 1))
    if [ "$INTENTO" -ge "$MAX_INTENTOS" ]; then
        echo "Flathub no accesible tras ${MAX_INTENTOS} intentos. Se reintentará en el próximo arranque."
        exit 0
    fi
    sleep 5
done

# 3. Instalar tus Flatpaks (con reintentos y comprobación real de éxito)
flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

APPS=(
    com.discordapp.Discord
    com.bambulab.BambuStudio
    net.davidotek.pupgui2
    it.mijorus.gearlever
)

ALL_OK=true
for app in "${APPS[@]}"; do
    if flatpak info --system "$app" >/dev/null 2>&1; then
        continue
    fi

    INSTALLED=false
    for _ in 1 2 3; do
        if flatpak install -y --system --noninteractive flathub "$app"; then
            INSTALLED=true
            break
        fi
        flatpak repair --system >/dev/null 2>&1 || true
        sleep 5
    done

    if [ "$INSTALLED" != true ]; then
        echo "Error: no se pudo instalar $app tras 3 intentos." >&2
        ALL_OK=false
    fi
done

flatpak update -y --system --noninteractive || true

if [ "$ALL_OK" = true ]; then
    touch "$FLAG_FILE"
    echo "Flatpaks configurados correctamente."
else
    echo "Quedaron Flatpaks pendientes; se reintentará en el próximo arranque." >&2
fi
