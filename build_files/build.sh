#!/usr/bin/env bash
set -ouex pipefail

# Detectar hardware/edición de la imagen base
IS_NVIDIA=false
if [ -e /usr/bin/nvidia-smi ] || compgen -G "/usr/share/nvidia/nvidia-application-profiles-*-rc" > /dev/null; then
    IS_NVIDIA=true
fi

IS_DECK=false
if [ -x /usr/bin/gamescope-session-plus ] || [ -f /usr/lib/sddm/sddm.conf.d/holo.conf ]; then
    IS_DECK=true
fi
echo "==> Variante detectada: IS_NVIDIA=${IS_NVIDIA}, IS_DECK=${IS_DECK}"

# 1. Repositorios COPR (KineticWE y Luciole) y caché única
dnf5 copr enable -y theblackdon/kwee
dnf5 copr enable -y lemmy/favorites
dnf5 makecache --refresh

# Instalar paquetes de idioma antes de purgar glibc-all-langpacks
dnf5 install -y --allowerasing glibc-langpack-es glibc-langpack-en

# 2. Purga de Homebrew
echo "==> Purgando ecosistema de Homebrew..."
systemctl disable brew-setup.service brew-update.timer brew-upgrade.timer || true
rm -rf /usr/share/ublue-os/homebrew /usr/share/homebrew
rm -f /usr/share/homebrew.tar.zst \
      /usr/lib/systemd/system/brew-* \
      /usr/lib/systemd/system-preset/01-homebrew.preset \
      /usr/lib/tmpfiles.d/homebrew.conf \
      /etc/profile.d/brew* \
      /usr/share/fish/vendor_conf.d/ublue-brew.fish \
      /usr/share/fish/completions/brew.fish \
      /usr/share/applications/bbrew.desktop \
      /usr/bin/bbrew-helper \
      /usr/share/ublue-os/bbrew.png \
      /usr/share/ublue-os/announcements/sunshine-brew.msg.json \
      /etc/security/limits.d/30-brew-limits.conf

# 2.1 Limpiezas previas y purga desde removals.yaml
rm -f /usr/share/fish/vendor_conf.d/bazzite-verify-image.fish /usr/share/fish/vendor_conf.d/*motd*.fish /etc/profile.d/*motd*.sh /usr/libexec/ublue-motd #Quita el mensaje ese feo de Bazzite con comandos y tal
rm -rf /usr/share/applications/Waydroid
rm -f /usr/share/applications/waydroid-* \
      /usr/libexec/waydroid-container-restart \
      /usr/libexec/waydroid-container-start \
      /usr/libexec/waydroid-container-stop \
      /usr/libexec/waydroid-fix-controllers \
      /usr/share/applications/discourse.desktop \
      /usr/share/applications/bazzite-documentation.desktop \
      /usr/share/applications/system-update.desktop \
      /usr/share/applications/steamos-nested-desktop.desktop \
      /usr/bin/steamos-nested-desktop


PAQUETES_BORRAR=$(python3 -c "
pkgs = []
in_remove = False
with open('/ctx/removals.yaml', 'r') as f:
    for line in f:
        s = line.strip()
        if s.startswith('remove:'):
            in_remove = True
            continue
        if in_remove:
            if s.startswith('- '):
                pkg = s[2:].split('#')[0].strip()
                if pkg:
                    pkgs.append(pkg)
            elif s and not s.startswith('#'):
                break
print(' '.join(pkgs))
")

if [ -n "${PAQUETES_BORRAR// /}" ]; then
    dnf5 -y remove $PAQUETES_BORRAR
fi


# 3. Instalación consolidada (paquetes + gSlapper local)
# Habilitar fedora-cisco-openh264 para resolver libheif (loupe) y mozilla-openh264 (firefox) en Fedora 45
dnf5 config-manager setopt fedora-cisco-openh264.enabled=1 || true
dnf5 makecache --refresh --repo=fedora-cisco-openh264 || true

PAQUETES_INSTALAR=$(grep -vE '^[[:space:]]*(#|$)' /ctx/paquetes_a_instalar.txt | tr '\n' ' ')
if [ -n "${PAQUETES_INSTALAR// /}" ]; then
    dnf5 -y install --allow-downgrade --allowerasing --enablerepo=fedora-cisco-openh264 \
        mozilla-openh264 $PAQUETES_INSTALAR /ctx/recursos/gslapper.rpm
elif [ -f /ctx/recursos/gslapper.rpm ]; then
    dnf5 -y install /ctx/recursos/gslapper.rpm
fi


# 4. Terminal, fuentes, temas y dotfiles
bash /ctx/terminal.sh

# 5. Servicio de primer arranque para Flatpaks
cp /ctx/install-flatpaks.sh /usr/libexec/kineticos-install-flatpaks
chmod 755 /usr/libexec/kineticos-install-flatpaks

cat << 'EOF' > /usr/lib/systemd/system/kineticos-flatpak-installations.service
[Unit]
Description=Instalar Flatpaks del sistema declarados por el usuario
After=graphical.target network-online.target
Wants=network-online.target
ConditionPathExists=/usr/bin/flatpak
ConditionPathExists=!/var/.kineticos-flatpaks-installed

[Service]
Type=simple
ExecStart=/usr/libexec/kineticos-install-flatpaks

[Install]
WantedBy=graphical.target
EOF

mkdir -p /etc/systemd/system/graphical.target.wants
ln -sf /usr/lib/systemd/system/kineticos-flatpak-installations.service \
       /etc/systemd/system/graphical.target.wants/kineticos-flatpak-installations.service

# 6. Shell, servicios, Luciole por defecto, idioma, teclado y hostname
sed -i 's|^SHELL=.*|SHELL=/usr/bin/fish|' /etc/default/useradd
if [ -f /usr/lib/systemd/system/podman.socket ]; then
    mkdir -p /etc/systemd/system/sockets.target.wants
    ln -sf /usr/lib/systemd/system/podman.socket /etc/systemd/system/sockets.target.wants/podman.socket
else
    echo "AVISO: podman.socket no encontrado en la imagen base." >&2
fi

# Asociar carpetas (inode/directory) a Luciole por defecto en todo el sistema
mkdir -p /etc/xdg
cat << 'EOF' > /etc/xdg/mimeapps.list
[Default Applications]
inode/directory=dev.noctalia.luciole.desktop
EOF
chmod 644 /etc/xdg/mimeapps.list

echo 'LANG=es_ES.UTF-8' > /etc/locale.conf
chmod 644 /etc/locale.conf

mkdir -p /etc/X11/xorg.conf.d
cat << 'EOF' > /etc/X11/xorg.conf.d/00-keyboard.conf
Section "InputClass"
    Identifier "system-keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "es"
EndSection
EOF

# Detectar si es NVIDIA Open vs Legacy
IS_NVIDIA_OPEN=false
if [ "$IS_NVIDIA" = true ]; then
    if modinfo -F license nvidia 2>/dev/null | grep -qiE 'MIT|GPL' || grep -qi 'nvidia-open' /usr/share/ublue-os/image-info.json 2>/dev/null; then
        IS_NVIDIA_OPEN=true
    fi
fi

if [ "$IS_DECK" = true ] && [ "$IS_NVIDIA" = true ]; then
    SYS_HOSTNAME="kineticos-deck-nv"
    PRETTY_NAME_STR="KineticOS Deck NVIDIA"
elif [ "$IS_DECK" = true ]; then
    SYS_HOSTNAME="kineticos-deck"
    PRETTY_NAME_STR="KineticOS Deck"
elif [ "$IS_NVIDIA_OPEN" = true ]; then
    SYS_HOSTNAME="kineticos-nv-op"
    PRETTY_NAME_STR="KineticOS NVIDIA Open"
elif [ "$IS_NVIDIA" = true ]; then
    SYS_HOSTNAME="kineticos-nv-le"
    PRETTY_NAME_STR="KineticOS NVIDIA Legacy"
else
    SYS_HOSTNAME="kineticos"
    PRETTY_NAME_STR="KineticOS Desktop"
fi

echo "${SYS_HOSTNAME}" > /etc/hostname
chmod 644 /etc/hostname

cat << EOF > /etc/machine-info
PRETTY_HOSTNAME="${PRETTY_NAME_STR}"
DEPLOYMENT="production"
EOF
chmod 644 /etc/machine-info

# Actualizar PRETTY_NAME y DEFAULT_HOSTNAME en /usr/lib/os-release (para Fastfetch y Ajustes)
if [ -f /usr/lib/os-release ]; then
    sed -i "s|^PRETTY_NAME=.*|PRETTY_NAME=\"${PRETTY_NAME_STR}\"|" /usr/lib/os-release
    sed -i "s|^DEFAULT_HOSTNAME=.*|DEFAULT_HOSTNAME=${SYS_HOSTNAME}|" /usr/lib/os-release
fi


# =====================================================================
# 6.1 Optimizaciones Gaming Universales (AMD / NVIDIA / Cualquier RAM)
# =====================================================================
echo "Aplicando optimizaciones gaming universales compatibles con Bazzite..."

# Red (BBR + FQ) y Watchdog desactivado (sin pisar sysctls nativos de Bazzite)
mkdir -p /etc/sysctl.d
cat << 'EOF' > /etc/sysctl.d/99-gaming-kinetic.conf
kernel.nmi_watchdog = 0
net.core.default_qdisc = fq
net.core.netdev_max_backlog = 16384
net.ipv4.tcp_fastopen = 3
EOF


# Caché de shaders ampliada según GPU (AMD/Intel vs NVIDIA)
mkdir -p /etc/environment.d
if [ "$IS_NVIDIA" = true ]; then
    cat << 'EOF' > /etc/environment.d/90-gaming-shaders.conf
__GL_SHADER_DISK_CACHE=1
__GL_SHADER_DISK_CACHE_SIZE=10737418240
__GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1
MESA_SHADER_CACHE_MAX_SIZE=12G
EOF
else
    cat << 'EOF' > /etc/environment.d/90-gaming-shaders.conf
MESA_SHADER_CACHE_MAX_SIZE=12G
EOF
fi

# Desactivar ahorro de energía en Wi-Fi solo en escritorio (en Deck ahorra batería)
if [ "$IS_DECK" = false ]; then
    mkdir -p /etc/NetworkManager/conf.d
    cat << 'EOF' > /etc/NetworkManager/conf.d/99-wifi-powersave.conf
[connection]
wifi.powersave = 2
EOF
fi

# THP en modo madvise (beneficia juegos pesados y emuladores en cualquier hardware)
cat << 'EOF' > /usr/lib/systemd/system/thp-tweaks.service
[Unit]
Description=Transparent Hugepage tweaks (madvise mode)
DefaultDependencies=no
After=sysinit.target local-fs.target

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo madvise > /sys/kernel/mm/transparent_hugepage/enabled'
ExecStart=/bin/sh -c 'echo defer+madvise > /sys/kernel/mm/transparent_hugepage/defrag'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
systemctl enable thp-tweaks.service

# Scheduler sched_ext preparado (desactivado por defecto como en Bazzite)
mkdir -p /etc/scx_loader
cat << 'EOF' > /etc/scx_loader/config.toml
default_sched = "scx_lavd"
default_mode = "Gaming"
EOF

# Audio sin chasquidos (desactivar powersave HDA) y prioridad en tiempo real (estilo CachyOS)
mkdir -p /etc/modprobe.d /etc/security/limits.d
cat << 'EOF' > /etc/modprobe.d/99-audio-powersave.conf
options snd_hda_intel power_save=0
EOF

cat << 'EOF' > /etc/security/limits.d/99-realtime-privileges.conf
@audio   -  rtprio     98
@audio   -  memlock    unlimited
@wheel   -  rtprio     98
@wheel   -  memlock    unlimited
EOF

# Helper universal para Steam/Lutris/Heroic: game-perf %command%
cat << 'EOF' > /usr/bin/game-perf
#!/usr/bin/env python3
import glob
import os
import shutil
import signal
import struct
import subprocess
import sys


def hold_power_profile():
    try:
        from gi.repository import Gio, GLib

        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        for name, path in (
            ("org.freedesktop.UPower.PowerProfiles", "/org/freedesktop/UPower/PowerProfiles"),
            ("net.hadess.PowerProfiles", "/net/hadess/PowerProfiles"),
        ):
            try:
                res = bus.call_sync(
                    name,
                    path,
                    name,
                    "HoldProfile",
                    GLib.Variant("(sss)", ("performance", "Gaming via game-perf", "game-perf")),
                    GLib.VariantType("(u)"),
                    Gio.DBusCallFlags.NONE,
                    2000,
                    None,
                )
                cookie = res.unpack()[0]
                return bus, name, path, cookie
            except Exception:
                continue
    except Exception:
        pass
    return None


def release_power_profile(hold):
    if not hold:
        return
    bus, name, path, cookie = hold
    try:
        from gi.repository import Gio, GLib

        bus.call_sync(
            name,
            path,
            name,
            "ReleaseProfile",
            GLib.Variant("(u)", (cookie,)),
            None,
            Gio.DBusCallFlags.NONE,
            2000,
            None,
        )
    except Exception:
        pass


def on_battery():
    try:
        for p in glob.glob("/sys/class/power_supply/*/status"):
            with open(p, "r") as f:
                if f.read().strip() == "Discharging":
                    return True
    except OSError:
        pass
    return False


def open_dma_latency():
    dma_env = os.environ.get("GAME_PERF_DMA")
    if dma_env == "0" or (dma_env != "1" and on_battery()):
        return None
    try:
        fd = os.open("/dev/cpu_dma_latency", os.O_WRONLY)
        os.write(fd, struct.pack("i", 0))
        return fd
    except OSError:
        return None


def main():
    if len(sys.argv) < 2:
        print("Uso: game-perf <comando> [args...]", file=sys.stderr)
        sys.exit(1)

    cmd = sys.argv[1:]
    if shutil.which("gamemoderun"):
        cmd = ["gamemoderun", *cmd]

    hold = hold_power_profile()
    dma_fd = open_dma_latency()
    proc = None

    def handle_signal(signum, _frame):
        if proc and proc.poll() is None:
            proc.send_signal(signum)

    signal.signal(signal.SIGTERM, handle_signal)
    signal.signal(signal.SIGHUP, handle_signal)

    try:
        proc = subprocess.Popen(cmd)
        sys.exit(proc.wait())
    finally:
        if dma_fd is not None:
            try:
                os.close(dma_fd)
            except OSError:
                pass
        release_power_profile(hold)

if __name__ == "__main__":
    main()
EOF
chmod 755 /usr/bin/game-perf

# Permitir a sesiones locales activas (uaccess) y grupo wheel usar /dev/cpu_dma_latency en game-perf
cat << 'EOF' > /etc/udev/rules.d/65-cpu-dma-latency.rules
KERNEL=="cpu_dma_latency", SUBSYSTEM=="misc", GROUP="wheel", MODE="0660", TAG+="uaccess"
EOF

# Deshabilitar servicios innecesarios (avahi se mantiene activo para Bambu Studio en LAN)
systemctl disable iscsi-onboot.service iscsi-starter.service 2>/dev/null || true
systemctl disable NetworkManager-wait-online.service 2>/dev/null || true
systemctl disable ublue-update.timer ublue-update.service 2>/dev/null || true

# Hacer que el actualizador integrado de Steam/Bazzite actualice nuestra imagen bootc en lugar de hacer rebase
for updater in /usr/bin/ublue-update /usr/libexec/bazzite-update; do
    if [ -f "$updater" ]; then
        cat << 'EOF' > "$updater"
#!/usr/bin/env bash
exec /usr/bin/bootc upgrade
EOF
        chmod 755 "$updater"
    fi
done

cat << 'EOF' > /etc/polkit-1/rules.d/50-kineticos-bootc-upgrade.rules
polkit.addRule(function(action, subject) {
    if (action.id == "org.projectatomic.rpmostree1.upgrade" &&
        subject.isInGroup("wheel")) {
        return polkit.Result.YES;
    }
});
EOF

# Redirigir 'ujust update' para que nunca haga rebase a Bazzite oficial
if [ -d /usr/share/ublue-os/just ]; then
    sed -i 's|^update:|_disabled_bazzite_update:|g' /usr/share/ublue-os/just/*.just 2>/dev/null || true
    cat << 'EOF' >> /usr/share/ublue-os/just/60-custom.just

# Receta segura de Bazzite KineticWE
update:
    sudo bootc upgrade
    flatpak update -y
EOF
fi
# =====================================================================
# Adaptar rutas de dotfiles (/home/inhumano -> $HOME real) por usuario
# =====================================================================
cat << 'EOF' > /usr/libexec/bazzite-kinetic-user-init
#!/usr/bin/env bash
set -euo pipefail

MARKER="$HOME/.local/state/bazzite-kinetic-user-init.done"
[ -f "$MARKER" ] && exit 0

for cfg in \
    "$HOME/.config/noctalia-kwe/noctalia-config.toml" \
    "$HOME/.config/noctalia-kwe/templates.toml" \
    "$HOME/.config/qt5ct/qt5ct.conf" \
    "$HOME/.config/qt6ct/qt6ct.conf"; do
    if [ -f "$cfg" ]; then
        sed -i "s|/home/inhumano|$HOME|g" "$cfg"
    fi
done

mkdir -p "$(dirname "$MARKER")"
touch "$MARKER"
EOF
chmod 755 /usr/libexec/bazzite-kinetic-user-init

mkdir -p /usr/lib/systemd/user /etc/systemd/user/default.target.wants
cat << 'EOF' > /usr/lib/systemd/user/bazzite-kinetic-user-init.service
[Unit]
Description=Adaptar rutas de dotfiles de Bazzite Kinetic al usuario actual
ConditionPathExists=!%h/.local/state/bazzite-kinetic-user-init.done
Before=graphical-session-pre.target

[Service]
Type=oneshot
ExecStart=/usr/libexec/bazzite-kinetic-user-init
RemainAfterExit=yes

[Install]
WantedBy=default.target
EOF

ln -sf /usr/lib/systemd/user/bazzite-kinetic-user-init.service \
       /etc/systemd/user/default.target.wants/bazzite-kinetic-user-init.service

# 7. Greeter (greetd + noctalia-greeter), Plymouth off y perfil NVIDIA Wayland
mkdir -p /usr/lib/bootc/kargs.d
cat << 'EOF' > /usr/lib/bootc/kargs.d/00-kinetic.toml
kargs = [
  "plymouth.enable=0"
]
EOF

# Aplicar perfil de NVIDIA solo si el driver NVIDIA está presente en la imagen base
if compgen -G "/usr/share/nvidia/nvidia-application-profiles-*-rc" > /dev/null; then
    echo "==> Detectada base NVIDIA: aplicando perfiles Wayland para KineticWE y Noctalia..."
    mkdir -p /etc/nvidia/nvidia-application-profiles-rc.d
    cat << 'EOF' > /etc/nvidia/nvidia-application-profiles-rc.d/50-limit-free-buffer-pool-in-wayland-compositors.json
{
    "rules": [
        {
            "pattern": {
                "feature": "procname",
                "matches": "kinetic-we"
            },
            "profile": "KineticWE Compositor Profile"
        },
        {
            "pattern": {
                "feature": "procname",
                "matches": "noctalia-kwe"
            },
            "profile": "Limit Free Buffer Pool On Wayland Compositors"
        }
    ],
    "profiles": [
        {
            "name": "KineticWE Compositor Profile",
            "settings": [
                {
                    "key": "GLVidHeapReuseRatio",
                    "value": 0
                },
                {
                    "key": "HWSTATE_PER_CTX",
                    "value": 2
                }
            ]
        },
        {
            "name": "Limit Free Buffer Pool On Wayland Compositors",
            "settings": [
                {
                    "key": "GLVidHeapReuseRatio",
                    "value": 0
                }
            ]
        }
    ]
}
EOF
    chmod 644 /etc/nvidia/nvidia-application-profiles-rc.d/50-limit-free-buffer-pool-in-wayland-compositors.json
fi

# Configuración común de noctalia-greeter para ambas ediciones
mkdir -p /usr/share/kineticos
cat << 'EOF' > /usr/share/kineticos/greeter.toml
[appearance]
scheme = "Noctalia"
EOF

install -Dm644 /ctx/bazzite-kinetic-tmpfiles.conf /usr/lib/tmpfiles.d/bazzite-kinetic-tmpfiles.conf
if ! command -v semanage >/dev/null 2>&1; then
    dnf5 -y install policycoreutils-python-utils
fi
if ! semanage fcontext -a -t xdm_var_lib_t '/var/lib/noctalia-greeter(/.*)?'; then
    echo "AVISO: semanage fcontext no pudo aplicarse durante el build (normal si el runner no usa SELinux)." >&2
fi


cat << 'EOF' > /usr/libexec/kineticos-export-xwayland
#!/usr/bin/env bash
for _ in $(seq 1 40); do
    # Si KineticWE ya exportó DISPLAY al entorno, propagarlo a D-Bus y systemd --user
    if [ -n "${DISPLAY:-}" ]; then
        systemctl --user import-environment DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP 2>/dev/null || true
        dbus-update-activation-environment --systemd DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP 2>/dev/null || true
        exit 0
    fi
    # Si no está en el entorno aún, buscar el socket X11 activo creado por XWayland
    sock=$(ls -1t /tmp/.X11-unix/X* 2>/dev/null | head -n 1 || true)
    if [ -n "$sock" ]; then
        export DISPLAY=":${sock##*X}"
        systemctl --user import-environment DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP 2>/dev/null || true
        dbus-update-activation-environment --systemd DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP 2>/dev/null || true
        exit 0
    fi
    sleep 0.2
done
EOF
chmod 755 /usr/libexec/kineticos-export-xwayland

cat << 'EOF' > /etc/xdg/autostart/00-kineticos-xwayland-env.desktop
[Desktop Entry]
Type=Application
Name=KineticOS XWayland Environment
Exec=/usr/libexec/kineticos-export-xwayland
NoDisplay=true
EOF

if [ "$IS_DECK" = true ]; then
    # Permitir a los usuarios del grupo wheel abrir sesión en greetd sin contraseña (necesario para autologin IPC)
    if [ -f /usr/lib/pam.d/greetd ]; then
        sed -i '1i auth       sufficient   pam_succeed_if.so user ingroup wheel' /usr/lib/pam.d/greetd
        cp /usr/lib/pam.d/greetd /etc/pam.d/greetd
    fi

# Greeter automático silencioso: abre sesión PAM gráfica completa vía IPC de greetd sin mostrar UI ni pedir clave
    cat << 'EOF' > /usr/libexec/kineticos-autologin-greeter
#!/usr/bin/env python3
import json
import os
import pwd
import socket
import struct
import sys

DECK_USER = ""
if os.path.exists("/etc/kineticos/deck-session.env"):
    with open("/etc/kineticos/deck-session.env", "r") as f:
        for line in f:
            if line.startswith("DECK_USER="):
                DECK_USER = line.split("=", 1)[1].strip().strip('"').strip("'")
                break

if not DECK_USER:
    for entry in sorted(pwd.getpwall(), key=lambda u: u.pw_uid):
        if 1000 <= entry.pw_uid < 60000 and not entry.pw_shell.endswith(("nologin", "false")):
            DECK_USER = entry.pw_name
            break

if not DECK_USER:
    sys.stderr.write("kineticos-autologin-greeter: no se encontró ningún usuario humano (UID 1000-59999).\n")
    sys.exit(1)

def send(sock, msg):
    payload = json.dumps(msg).encode("utf-8")
    sock.sendall(struct.pack("=I", len(payload)) + payload)
    raw_len = sock.recv(4)
    if not raw_len:
        return {}
    length = struct.unpack("=I", raw_len)[0]
    return json.loads(sock.recv(length).decode("utf-8"))

s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.connect(os.environ["GREETD_SOCK"])
res = send(s, {"type": "create_session", "username": DECK_USER})
while res.get("type") == "auth_message":
    res = send(s, {"type": "post_auth_message_response"})
send(s, {"type": "start_session", "cmd": ["/usr/libexec/kineticos-session-launcher"], "env": ["XDG_SESSION_CLASS=user", "XDG_SESSION_TYPE=wayland"]})
EOF
    chmod 755 /usr/libexec/kineticos-autologin-greeter

# Script que detecta el usuario real creado en Anaconda y configura greetd en VT2
    cat << 'EOF' > /usr/libexec/kineticos-deck-autologin
#!/usr/bin/env bash
set -euo pipefail

# Buscar el primer usuario humano (UID >= 1000 y < 60000) con shell interactiva
DECK_USER=$(awk -F: '$3 >= 1000 && $3 < 60000 && $7 !~ /(nologin|false)$/ {print $1; exit}' /etc/passwd)
if [ -z "$DECK_USER" ]; then
    exit 0
fi

# Detectar si la imagen base usa OpenGamepadUI (ogui-steam) o el clásico (steam)
SESSION_ARG="steam"
if [ -f /usr/share/wayland-sessions/gamescope-session-ogui-steam.desktop ]; then
    SESSION_ARG="ogui-steam"
fi

# Guardar variables para el lanzador automático de sesión
mkdir -p /etc/kineticos
cat << STATE_EOF > /etc/kineticos/deck-session.env
DECK_USER="${DECK_USER}"
SESSION_ARG="${SESSION_ARG}"
STATE_EOF

# Configurar greetd con nuestro greeter IPC silencioso en VT2
cat << GREETD_EOF > /etc/greetd/config.toml
[terminal]
vt = 2

[default_session]
command = "/usr/libexec/kineticos-autologin-greeter"
user = "greetd"
GREETD_EOF
EOF
    chmod 755 /usr/libexec/kineticos-deck-autologin

    # Lanzador automático: entra en Modo Juego y, al salir de Steam, pasa directo a KineticWE sin contraseña
    cat << 'EOF' > /usr/libexec/kineticos-session-launcher
#!/usr/bin/env bash
set -euo pipefail

SESSION_ARG="steam"
if [ -f /etc/kineticos/deck-session.env ]; then
    # shellcheck source=/dev/null
    source /etc/kineticos/deck-session.env
fi

# Esperar a que la GPU (DRM) y la sesión de usuario estén listas (vital en el primer arranque)
for _ in $(seq 1 50); do
    if { [ -e /dev/dri/card0 ] || [ -e /dev/dri/card1 ]; } && [ -S "/run/user/$(id -u)/bus" ]; then
        break
    fi
    sleep 0.1
done

# 1. Limpiar restos y variables de sesión gráfica anterior antes de arrancar Gamescope
systemctl --user stop xdg-desktop-portal-kwe.service kineticwe-shell.service gamescope-session-plus@steam.service gamescope-session-plus@ogui-steam.service 2>/dev/null || true
systemctl --user reset-failed xdg-desktop-portal-kwe.service kineticwe-shell.service gamescope-session-plus@steam.service gamescope-session-plus@ogui-steam.service 2>/dev/null || true
systemctl --user unset-environment WAYLAND_DISPLAY DISPLAY 2>/dev/null || true

# 2. Arranca Steam Gaming Mode; al darle a "Salir al escritorio" este comando termina limpiamente
/usr/bin/gamescope-session-plus "${SESSION_ARG}" || true

# 3. Limpiar variables y sockets X11 huérfanos de Gamescope antes de abrir KineticWE
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY STEAM_GAMEPADUI GAMESCOPE_WAYLAND_DISPLAY
export XDG_CURRENT_DESKTOP=KineticWE
export XDG_SESSION_DESKTOP=KineticWE
systemctl --user unset-environment DISPLAY WAYLAND_DISPLAY XAUTHORITY STEAM_GAMEPADUI GAMESCOPE_WAYLAND_DISPLAY 2>/dev/null || true

for _ in $(seq 1 20); do
    pgrep -x gamescope >/dev/null || break
    sleep 0.1
done

# Eliminar sockets X11 muertos dejados por Gamescope para que start-kineticwe detecte el nuevo XWayland (:0)
rm -f /tmp/.X11-unix/X* /tmp/.X*-lock 2>/dev/null || true

# 4. Entra directo al escritorio KineticWE sin pasar por login ni greeter
exec /usr/bin/start-kineticwe
EOF
    chmod 755 /usr/libexec/kineticos-session-launcher

    # Dar margen a XWayland antes de que el autostart de Bazzite lance Steam en segundo plano
    if [ -f /etc/xdg/autostart/steam.desktop ]; then
        sed -i 's|^Exec=.*|Exec=/usr/bin/sh -c "sleep 3; exec /usr/bin/bazzite-steam -silent"|' /etc/xdg/autostart/steam.desktop
    fi

    # Servicio oneshot llamado por Polkit para volver al Modo Juego cerrando KineticWE y relanzando greetd
    cat << 'EOF' > /etc/systemd/system/kineticos-enter-gamemode.service
[Unit]
Description=Cambiar a Steam Gaming Mode (sesión única en greetd)

[Service]
Type=oneshot
ExecStart=/usr/bin/systemctl stop greetd.service
ExecStart=/bin/sleep 0.5
ExecStart=/usr/bin/systemctl start greetd.service
EOF

    cat << 'EOF' > /etc/systemd/system/kineticos-deck-autologin.service
[Unit]
Description=Configurar autologin en Steam Gaming Mode para usuario Deck
Before=greetd.service
After=systemd-user-sessions.service plymouth-quit-wait.service

[Service]
Type=oneshot
ExecStart=/usr/libexec/kineticos-deck-autologin
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

    # Helper ejecutable sin argumentos para el lanzador .desktop ("Volver al Modo Juego")
    cat << 'EOF' > /usr/libexec/ir-a-gamemode
#!/usr/bin/env bash
exec /usr/bin/sudo -n /usr/bin/systemctl start --no-block kineticos-enter-gamemode.service
EOF
    chmod 755 /usr/libexec/ir-a-gamemode

    # Permitir al grupo wheel lanzar kineticos-enter-gamemode.service sin depender del agente Polkit de Wayland
    mkdir -p /etc/sudoers.d
    cat << 'EOF' > /etc/sudoers.d/kineticos-gamemode
%wheel ALL=(root) NOPASSWD: /usr/bin/systemctl start --no-block kineticos-enter-gamemode.service
EOF
    chmod 440 /etc/sudoers.d/kineticos-gamemode

    # Regla Polkit de respaldo para permitir lanzar kineticos-enter-gamemode.service sin contraseña
    cat << 'EOF' > /etc/polkit-1/rules.d/50-kineticos-gamemode.rules
polkit.addRule(function(action, subject) {
    if (action.id == "org.freedesktop.systemd1.manage-units" &&
        action.lookup("unit") == "kineticos-enter-gamemode.service" &&
        subject.isInGroup("wheel") &&
        subject.local) {
        return polkit.Result.YES;
    }
});
EOF

    # Desactivar el servicio de autologin SDDM de Bazzite (usamos greetd + kineticos-deck-autologin)
    systemctl disable bazzite-autologin.service 2>/dev/null || true

    # Configuración inicial por defecto antes de crear el usuario en Anaconda
    install -Dm644 /ctx/config.toml /etc/greetd/config.toml
    systemctl enable kineticos-deck-autologin.service
    systemctl disable plasmalogin.service sddm.service 2>/dev/null || true
    systemctl enable --force greetd.service

    # Crear lanzador "Volver al Modo Juego" visible en Noctalia / KineticWE (solo en ediciones Deck/Handheld)
    cat << 'EOF' > /usr/share/applications/volver-a-gamemode.desktop
[Desktop Entry]
Name=Volver al Modo Juego
Name[en]=Return to Gaming Mode
Comment=Entrar en Steam Gaming Mode nativo sin reiniciar
Comment[en]=Enter native Steam Gaming Mode without rebooting
Exec=/usr/libexec/ir-a-gamemode
Icon=input-gaming
Terminal=false
Type=Application
Categories=Game;System;
EOF

    # Anclar "Volver al Modo Juego" al dock de Noctalia (solo en ediciones Deck/Handheld)
    CFG_NOCTALIA="/etc/skel/.config/noctalia-kwe/noctalia-config.toml"
    if grep -q '"dev.kineticwe.Settings"' "$CFG_NOCTALIA"; then
        sed -i 's/"dev.kineticwe.Settings"/"dev.kineticwe.Settings",\n    "volver-a-gamemode"/' "$CFG_NOCTALIA"
        python3 -c "import tomllib; tomllib.load(open('$CFG_NOCTALIA', 'rb'))"
    else
        echo "ERROR: No se encontró 'dev.kineticwe.Settings' en $CFG_NOCTALIA" >&2
        exit 1
    fi

    # Ahorro de batería en reposo para handhelds (estilo CachyOS Deckify)
    cat << 'EOF' > /usr/lib/bootc/kargs.d/10-kinetic-handheld.toml
kargs = [
  "rcutree.enable_rcu_lazy=1"
]
EOF
else
    install -Dm644 /ctx/config.toml /etc/greetd/config.toml
    systemctl disable plasmalogin.service sddm.service 2>/dev/null || true
    systemctl enable --force greetd.service
fi

# Asegurar que greetd cierre Plymouth antes de iniciar la sesión gráfica (evita bloqueo en primer arranque)
mkdir -p /etc/systemd/system/greetd.service.d
cat << 'EOF' > /etc/systemd/system/greetd.service.d/plymouth.conf
[Unit]
After=plymouth-quit-wait.service
Conflicts=plymouth-quit.service
EOF

systemctl set-default graphical.target

# Desactivar verificación estricta de firma para imágenes propias sin firmar
if [ -d /usr/lib/bootc/install ]; then
    sed -i 's/enforce-container-sigpolicy = true/enforce-container-sigpolicy = false/g' /usr/lib/bootc/install/*.toml 2>/dev/null || true
fi

# 8. Limpieza final para bootc
dnf5 clean all
for file in rpmdb.sqlite rpmdb.sqlite-shm rpmdb.sqlite-wal; do
    target="/usr/share/rpm/${file}"
    link_path="/usr/lib/sysimage/rpm-ostree-base-db/${file}"
    if [[ -f "${target}" && -f "${link_path}" ]]; then
        ln -f "${target}" "${link_path}"
    fi
done
rm -rf /var/cache/dnf /var/cache/yum /run/dnf /run/selinux-policy /var/tmp/* /var/lib/dnf/repos
rm -f /var/lib/authselect/checksum
