#!/usr/bin/env bash
set -ouex pipefail

# 1. Repositorios COPR (KineticWE y Luciole) y caché única
dnf5 copr enable -y theblackdon/kwee
dnf5 copr enable -y lemmy/favorites
dnf5 makecache --refresh

# Instalar paquetes de idioma antes de purgar glibc-all-langpacks
dnf5 install -y --allowerasing glibc-langpack-es glibc-langpack-en

# 2. Purga de Homebrew
echo "==> Purgando ecosistema de Homebrew..."
systemctl disable brew-setup.service brew-update.timer brew-upgrade.timer || true
rm -rf /var/home/linuxbrew /usr/share/ublue-os/homebrew
rm -f /usr/share/homebrew.tar.zst \
      /usr/lib/systemd/system/brew-* \
      /usr/lib/systemd/system-preset/01-homebrew.preset \
      /etc/profile.d/brew* \
      /usr/share/fish/vendor_conf.d/ublue-brew.fish \
      /usr/share/fish/completions/brew.fish \
      /usr/share/applications/bbrew.desktop \
      /usr/bin/bbrew-helper \
      /usr/share/ublue-os/bbrew.png \
      /usr/share/ublue-os/announcements/sunshine-brew.msg.json \
      /etc/security/limits.d/30-brew-limits.conf \
      /usr/etc/security/limits.d/30-brew-limits.conf

# 2.1 Limpiezas previas y purga desde removals.yaml
rm -rf /usr/share/applications/Waydroid /etc/sddm.conf.d
rm -f /usr/share/applications/waydroid-* \
      /etc/sddm.conf \
      /usr/libexec/waydroid-container-restart \
      /usr/libexec/waydroid-container-start \
      /usr/libexec/waydroid-container-stop \
      /usr/libexec/waydroid-fix-controllers \
      /usr/share/applications/discourse.desktop \
      /usr/share/applications/bazzite-documentation.desktop \
      /usr/share/applications/system-update.desktop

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
PAQUETES_INSTALAR=$(grep -vE '^[[:space:]]*(#|$)' /ctx/paquetes_a_instalar.txt | tr '\n' ' ')
if [ -n "${PAQUETES_INSTALAR// /}" ]; then
    dnf5 -y install --allow-downgrade --allowerasing $PAQUETES_INSTALAR /ctx/recursos/gslapper.rpm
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
After=network-online.target
Wants=network-online.target
ConditionPathExists=/usr/bin/flatpak

[Service]
Type=oneshot
ExecStart=/usr/libexec/kineticos-install-flatpaks
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

ln -sf /usr/lib/systemd/system/kineticos-flatpak-installations.service \
       /etc/systemd/system/multi-user.target.wants/kineticos-flatpak-installations.service

# 6. Shell, servicios, Luciole por defecto, idioma, teclado y hostname
sed -i 's|^SHELL=.*|SHELL=/usr/bin/fish|' /etc/default/useradd
mkdir -p /etc/systemd/system/sockets.target.wants
ln -sf /usr/lib/systemd/system/podman.socket /etc/systemd/system/sockets.target.wants/podman.socket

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

echo 'bazzite' > /etc/hostname
chmod 644 /etc/hostname
cat << 'EOF' > /etc/machine-info
PRETTY_HOSTNAME="Bazzite"
DEPLOYMENT="production"
CHASSIS="desktop"
EOF
chmod 644 /etc/machine-info

# Purga de documentación e idiomas ajenos a es/en
rm -rf /usr/share/doc/* /usr/share/man/* /usr/share/info/* /usr/share/gnome/help/*
find /usr/share/myspell/ -type f ! -name '*es*' ! -name '*en*' -delete 2>/dev/null || true
find /usr/share/hunspell/ -type f ! -name '*es*' ! -name '*en*' -delete 2>/dev/null || true
find /usr/share/locale/ -maxdepth 1 -type d ! -name 'locale' ! -name 'es' ! -name 'es_ES' ! -name 'en' ! -name 'en_US' ! -name 'en_GB' -exec rm -rf {} + 2>/dev/null || true

# =====================================================================
# 6.1 Optimizaciones Gaming Universales (AMD / NVIDIA / Cualquier RAM)
# =====================================================================
echo "Aplicando optimizaciones gaming universales compatibles con Bazzite..."

# Red (BBR + FQ para menor latencia) y Watchdog desactivado
mkdir -p /etc/sysctl.d
cat << 'EOF' > /etc/sysctl.d/99-gaming-kinetic.conf
kernel.nmi_watchdog = 0
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
EOF

# Caché de shaders ampliada a 10GB para GPUs AMD/Intel (Mesa) sin afectar a NVIDIA
mkdir -p /etc/environment.d
cat << 'EOF' > /etc/environment.d/90-gaming-shaders.conf
MESA_SHADER_CACHE_MAX_SIZE=10G
EOF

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

# Scheduler sched_ext (scx_lavd en modo Gaming: funciona en AMD e Intel)
mkdir -p /etc/scx_loader
cat << 'EOF' > /etc/scx_loader/config.toml
default_sched = "scx_lavd"
default_mode = "Gaming"
EOF
systemctl enable scx_loader.service || true

# Helper universal para Steam: game-perf %command%
cat << 'EOF' > /usr/bin/game-perf
#!/usr/bin/env bash
if command -v powerprofilesctl &>/dev/null; then
    PREV_PROFILE=$(powerprofilesctl get 2>/dev/null || echo "balanced")
    powerprofilesctl set performance 2>/dev/null || true
    trap 'powerprofilesctl set "$PREV_PROFILE" 2>/dev/null || true' EXIT
fi

if command -v gamemoderun &>/dev/null; then
    gamemoderun "$@"
else
    "$@"
fi
EOF
chmod 755 /usr/bin/game-perf

# Deshabilitar servicios innecesarios (avahi se mantiene activo para Bambu Studio en LAN)
systemctl disable iscsi-onboot.service iscsi-starter.service 2>/dev/null || true
systemctl disable NetworkManager-wait-online.service 2>/dev/null || true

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

# 7. Greeter (greetd + noctalia-greeter)
install -Dm644 /ctx/bazzite-kinetic-tmpfiles.conf /usr/lib/tmpfiles.d/bazzite-kinetic-tmpfiles.conf
install -Dm644 /ctx/config.toml /etc/greetd/config.toml
semanage fcontext -a -t xdm_var_lib_t '/var/lib/noctalia-greeter(/.*)?' || true

systemctl disable sddm.service || true
systemctl disable plasmalogin.service || true
systemctl enable greetd.service
systemctl set-default graphical.target

# 8. Limpieza final para bootc
dnf5 clean all
rm -rf /var/cache/dnf /var/cache/yum /run/dnf /run/selinux-policy /tmp/* /var/tmp/* /var/lib/dnf/repos
