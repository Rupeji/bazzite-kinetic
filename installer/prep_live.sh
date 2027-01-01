#!/usr/bin/env bash
set -exo pipefail

IMAGE_URI="${1:?Falta IMAGE_URI}"
EDITION="${2:-bazzite-kinetic}"
INSTALL_MODE="${3:-online}"

source /etc/os-release

# Limpiar versionlock para poder instalar herramientas del LiveCD/Instalador
dnf -qy versionlock clear || true

# Paquetes necesarios para LiveCD (dracut-live + livesys), instalador Anaconda y arranque UEFI/BIOS
dnf install -qy --allowerasing \
    dracut-live \
    livesys-scripts \
    anaconda-live \
    libblockdev-btrfs \
    libblockdev-lvm \
    libblockdev-dm \
    gparted \
    shim-x64 \
    grub2-efi-x64 \
    grub2-efi-x64-cdboot \
    grub2-pc-modules \
    xorriso \
    isomd5sum

# Intentar instalar anaconda-webui si está disponible en los repos de la base
dnf install -qy anaconda-webui || true

# Regenerar initramfs con dmsquash-live para que rd.live.image monte /LiveOS/squashfs.img
vmlinuz_path=$(find /usr/lib/modules -maxdepth 2 -name vmlinuz | head -n 1)
test -n "$vmlinuz_path"
kernel=$(basename "$(dirname "$vmlinuz_path")")

DRACUT_NO_XATTR=1 dracut -v --force --zstd --reproducible --no-hostonly \
    --add "dmsquash-live dmsquash-live-autooverlay" \
    "/usr/lib/modules/${kernel}/initramfs.img" "${kernel}"



# Habilitar servicios live y desactivar autologin de Gaming Mode en ediciones Deck
systemctl enable livesys.service livesys-late.service
systemctl disable kineticos-deck-autologin.service bazzite-autologin.service 2>/dev/null || true
systemctl mask kineticos-deck-autologin.service 2>/dev/null || true
rm -vf /etc/skel/.config/autostart/steam*.desktop
# Asignar un icono válido del tema Tela al instalador Anaconda en el dock Live
for desktop_file in /usr/share/applications/liveinst.desktop /etc/xdg/autostart/liveinst.desktop; do
    if [ -f "$desktop_file" ]; then
        sed -i 's|^Icon=.*|Icon=drive-harddisk|' "$desktop_file"
    fi
done
# En el entorno LiveCD no debe aplicarse el bloqueo de Plymouth ni servicios firstboot de sistema instalado
rm -f /etc/systemd/system/greetd.service.d/plymouth.conf
systemctl disable bazzite-hardware-setup.service bazzite-firstboot.service 2>/dev/null || true

# Asegurar estructura UEFI completa (/EFI/BOOT/BOOTX64.EFI + /EFI/fedora/)
# y reemplazar fbx64.efi por grubx64.efi para evitar bucle "Boot Option Restoration" en USB
mkdir -p /boot/efi/EFI/BOOT /boot/efi/EFI/fedora
cp -av /usr/lib/efi/*/*/EFI/* /boot/efi/EFI/
cp -fv /boot/efi/EFI/fedora/grubx64.efi /boot/efi/EFI/BOOT/grubx64.efi
cp -fv /boot/efi/EFI/fedora/grubx64.efi /boot/efi/EFI/BOOT/fbx64.efi
cp -fv /boot/efi/EFI/fedora/mmx64.efi /boot/efi/EFI/BOOT/mmx64.efi 2>/dev/null || true
rm -f /boot/efi/EFI/BOOT/fbia32.efi /boot/efi/EFI/fedora/BOOTX64.CSV /boot/efi/EFI/fedora/BOOTIA32.CSV

# Verificar que los binarios EFI obligatorios para Titanoboa existen
test -f /boot/efi/EFI/fedora/shimx64.efi
test -f /boot/efi/EFI/fedora/grubx64.efi
test -f /boot/efi/EFI/fedora/gcdx64.efi

# Ampliar /var/tmp en vivo para que ostree/anaconda no se quede sin espacio (clave en ISO offline)
rm -rf /var/tmp/* 2>/dev/null || true
mkdir -p /var/tmp
cat << 'MOUNTEOF' > /etc/systemd/system/var-tmp.mount
[Unit]
Description=Larger tmpfs for /var/tmp on live system

[Mount]
What=tmpfs
Where=/var/tmp
Type=tmpfs
Options=size=80%,nr_inodes=1m,x-systemd.graceful-option=usrquota

[Install]
WantedBy=local-fs.target
MOUNTEOF
systemctl enable var-tmp.mount

# FIX Bugzilla 2590518 (Error 73 en systemd-tmpfiles):
# Convierte /mnt de symlink (-> var/mnt) a directorio real montado con --bind en la sesión Live
if [ -L /mnt ]; then
    rm -f /mnt
fi
mkdir -p /mnt /var/mnt
cat << 'MNTEOF' > /etc/systemd/system/mnt.mount
[Unit]
Description=Bind mount /var/mnt to /mnt for Anaconda compatibility
Before=local-fs.target

[Mount]
What=/var/mnt
Where=/mnt
Type=none
Options=bind

[Install]
WantedBy=local-fs.target
MNTEOF
systemctl enable mnt.mount

# Permitir a liveuser ejecutar instalador/pkexec sin diálogo de contraseña en el LiveCD
mkdir -p /etc/polkit-1/rules.d
cat << 'POLKITEOF' > /etc/polkit-1/rules.d/49-liveuser-nopasswd.rules
polkit.addRule(function(action, subject) {
    if (subject.user === "liveuser" && subject.local) {
        return polkit.Result.YES;
    }
});
POLKITEOF

# Hacer visible el acceso directo de Anaconda (liveinst.desktop) en menú y anclarlo al dock de Noctalia
# (Sin copiarlo a /etc/xdg/autostart para evitar doble lanzamiento junto a kineticos-live-autostart.service)
if [ -f /usr/share/applications/liveinst.desktop ]; then
    sed -i 's/^NoDisplay=true/NoDisplay=false/' /usr/share/applications/liveinst.desktop
    sed -i 's/^Name=.*/Name=Instalar Bazzite KineticWE/' /usr/share/applications/liveinst.desktop
fi
rm -f /etc/xdg/autostart/liveinst.desktop

CFG_NOCTALIA="/etc/skel/.config/noctalia-kwe/noctalia-config.toml"
if [ -f "$CFG_NOCTALIA" ] && grep -q '"dev.noctalia.luciole"' "$CFG_NOCTALIA"; then
    if ! grep -q '"liveinst"' "$CFG_NOCTALIA"; then
        sed -i 's/"dev.noctalia.luciole"/"liveinst",\n    "dev.noctalia.luciole"/' "$CFG_NOCTALIA"
        python3 -c "import tomllib; tomllib.load(open('$CFG_NOCTALIA', 'rb'))"
    fi
fi

# Autologin de liveuser directo a KineticWE (sin pasar por Gaming Mode ni pedir clave)
SESSION_CMD="start-kineticwe"
if [ -f /usr/share/wayland-sessions/KineticWE.desktop ]; then
    EXEC_LINE=$(grep -m1 '^Exec=' /usr/share/wayland-sessions/KineticWE.desktop | cut -d= -f2-)
    [ -n "$EXEC_LINE" ] && SESSION_CMD="$EXEC_LINE"
fi

cat << GREETEOF > /etc/greetd/config.toml
[terminal]
vt = 2

[initial_session]
command = "${SESSION_CMD}"
user = "liveuser"

[default_session]
command = "/usr/bin/noctalia-greeter-session -- --session KineticWE"
user = "greetd"
GREETEOF
systemctl enable --force greetd.service

mkdir -p /etc/systemd/system/greetd.service.d
cat << 'EOF' > /etc/systemd/system/greetd.service.d/after-livesys.conf
[Unit]
After=livesys.service
EOF

# Lanzar liveinst automáticamente al abrir la sesión gráfica (compatible con KineticWE)
cat << 'AUTOEOF' > /usr/libexec/kineticos-live-autostart
#!/usr/bin/env bash
set -u

[ "$(id -un)" = "liveuser" ] || exit 0
[ -f /tmp/.kineticos-liveinst-launched ] && exit 0

for _ in $(seq 1 40); do
    sock=$(find "${XDG_RUNTIME_DIR:-/run/user/1000}" -maxdepth 1 -name 'wayland-*' ! -name '*.lock' 2>/dev/null | head -n 1)
    if [ -n "$sock" ] || [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${DISPLAY:-}" ]; then
        [ -z "${WAYLAND_DISPLAY:-}" ] && [ -n "$sock" ] && export WAYLAND_DISPLAY="$(basename "$sock")"
        break
    fi
    sleep 0.5
done

sleep 2
pgrep -f '/usr/bin/liveinst|anaconda' >/dev/null && exit 0
touch /tmp/.kineticos-liveinst-launched
exec /usr/bin/liveinst
AUTOEOF
chmod 755 /usr/libexec/kineticos-live-autostart

mkdir -p /usr/lib/systemd/user /etc/systemd/user/default.target.wants
cat << 'SVCEOF' > /usr/lib/systemd/user/kineticos-live-autostart.service
[Unit]
Description=Lanzar instalador Anaconda en sesion Live de Bazzite KineticWE
ConditionUser=liveuser
After=graphical-session-pre.target

[Service]
Type=simple
ExecStart=/usr/libexec/kineticos-live-autostart

[Install]
WantedBy=default.target
SVCEOF
ln -sf /usr/lib/systemd/user/kineticos-live-autostart.service \
       /etc/systemd/user/default.target.wants/kineticos-live-autostart.service

# Perfil de Anaconda para Bazzite/KineticWE
mkdir -p /etc/anaconda/profile.d /var/lib/rpm-state /usr/share/anaconda/post-scripts
cat << PROFEOF > /etc/anaconda/profile.d/bazzite.conf
[Profile]
profile_id = bazzite

[Profile Detection]
os_id = ${ID:-bazzite}

[Network]
default_on_boot = FIRST_WIRED_WITH_LINK

[Bootloader]
efi_dir = fedora
menu_auto_hide = True

[Storage]
default_scheme = BTRFS
btrfs_compression = zstd:1

[Localization]
use_geolocation = False
PROFEOF

echo "KineticOS release ${VERSION_ID:-45} (${VERSION_CODENAME:-})" > /etc/system-release

# Configuración de Titanoboa (Contrato Container-native ISO v0.1.0)
mkdir -p /usr/lib/bootc-image-builder
cat << ISOEOF > /usr/lib/bootc-image-builder/iso.yaml
label: ${EDITION}-ISO
grub2:
  default: 0
  timeout: 10
  entries:
    - name: "Instalar ${EDITION}"
      linux: "/images/pxeboot/vmlinuz quiet root=live:CDLABEL=${EDITION}-ISO enforcing=0 rd.live.image"
      initrd: "/images/pxeboot/initrd.img"
    - name: "Instalar ${EDITION} (Modo grafico basico)"
      linux: "/images/pxeboot/vmlinuz quiet root=live:CDLABEL=${EDITION}-ISO enforcing=0 rd.live.image nomodeset"
      initrd: "/images/pxeboot/initrd.img"
ISOEOF

# Selección de origen según modo (offline = OCI cargado en /var/lib/containers/storage, online = GHCR)
if [ "${INSTALL_MODE}" = "offline" ]; then
    SOURCE_LINE="bootc --source-imgref=containers-storage:${IMAGE_URI} --target-imgref=${IMAGE_URI}"
else
    SOURCE_LINE="bootc --source-imgref=docker://${IMAGE_URI} --target-imgref=${IMAGE_URI}"
fi

touch /usr/share/anaconda/interactive-defaults.ks
sed -i '/^ostreecontainer /d;/^liveimg /d;/^bootc /d' /usr/share/anaconda/interactive-defaults.ks
cat << KSEOF >> /usr/share/anaconda/interactive-defaults.ks
%pre-install --erroronfail
rm -rf /mnt/sysroot/boot/efi/EFI/fedora
xboot_dev=\$(findmnt -o SOURCE --nofsroot --noheadings -f --target /mnt/sysroot/boot)
if [ -n "\$xboot_dev" ]; then
    e2label "\$xboot_dev" "bazzite_xboot"
fi
%end
${SOURCE_LINE}
bootloader --append "rootflags=compress=zstd:1"
%post --erroronfail
# Asegurar que el sistema instalado apunte al registro GHCR para futuras actualizaciones con 'bootc upgrade'
sed -i "s|containers-storage:${IMAGE_URI}|docker://${IMAGE_URI}|g" /ostree/deploy/*/deploy/*.origin 2>/dev/null || true
%end
KSEOF
# Adelgazar el entorno Live (el sistema instalado sale intacto del payload)
dnf remove -qy steam gamescope* mangohud lutris waydroid* || true
case "${EDITION}" in
    *nvidia*)
        dnf remove -qy amd-gpu-firmware intel-gpu-firmware || true
        dnf install -qy --allowerasing nvidia-gpu-firmware mesa-vulkan-drivers || true
        mkdir -p /etc/environment.d /etc/skel/.config/environment.d
        echo "GSK_RENDERER=gl" >> /etc/environment.d/99-nvidia-fix.conf
        echo "GSK_RENDERER=gl" >> /etc/skel/.config/environment.d/99-nvidia-fix.conf
        ;;
    *)
        dnf remove -qy nvidia-gpu-firmware || true
        ;;
esac

rm -rf /usr/share/doc/* /usr/share/man/* /usr/share/info/*

dnf clean all
if [ -d /usr/lib/bootc/install ]; then
    sed -i 's/enforce-container-sigpolicy = true/enforce-container-sigpolicy = false/g' /usr/lib/bootc/install/*.toml 2>/dev/null || true
fi
