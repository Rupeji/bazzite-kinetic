#!/usr/bin/env bash
set -ouex pipefail

# 1. Starship Prompt (gSlapper ya se instala en build.sh)
install -Dm755 /ctx/recursos/starship /usr/bin/starship

# 2. Dotfiles en /etc/skel
#DIR_DOTFILES_ORIGEN="/ctx/dotfiles"
#if [ -d "$DIR_DOTFILES_ORIGEN" ]; then
#    mkdir -p /etc/skel/.config/{kitty,fish,kineticwe,noctalia-kwe,luciole,gtk-3.0,gtk-4.0,qt5ct,qt6ct}


DIR_DOTFILES_ORIGEN="/ctx/dotfiles"  # quitar de aquí
if [ -d "$DIR_DOTFILES_ORIGEN" ]; then
    mkdir -p /etc/skel/.config/{kitty,fish,kineticwe,noctalia-kwe,luciole,gtk-3.0,gtk-4.0,qt5ct,qt6ct,xdg-desktop-portal}
    cat << 'EOF' > /etc/skel/.config/xdg-desktop-portal/kineticwe-portals.conf
[preferred]
default=gtk
EOF
    cp /etc/skel/.config/xdg-desktop-portal/kineticwe-portals.conf /etc/skel/.config/xdg-desktop-portal/portals.conf # hasta aqui
    
    
    [ -d "$DIR_DOTFILES_ORIGEN/kitty" ] && cp -r "$DIR_DOTFILES_ORIGEN/kitty/." /etc/skel/.config/kitty/
    [ -f "$DIR_DOTFILES_ORIGEN/fish/config.fish" ] && cp "$DIR_DOTFILES_ORIGEN/fish/config.fish" /etc/skel/.config/fish/config.fish
    [ -f "$DIR_DOTFILES_ORIGEN/starship/starship.toml" ] && cp "$DIR_DOTFILES_ORIGEN/starship/starship.toml" /etc/skel/.config/starship.toml

    for dir in kineticwe noctalia-kwe luciole gtk-3.0 gtk-4.0 qt5ct qt6ct; do
        if [ -d "$DIR_DOTFILES_ORIGEN/$dir" ]; then
            cp -r "$DIR_DOTFILES_ORIGEN/$dir/." "/etc/skel/.config/$dir/"
        fi
    done

    if [ -d "$DIR_DOTFILES_ORIGEN/color-schemes" ]; then
        mkdir -p /etc/skel/.local/share/color-schemes
        cp -r "$DIR_DOTFILES_ORIGEN/color-schemes/." /etc/skel/.local/share/color-schemes/
    fi
fi

# 3. Fuentes locales
mkdir -p /usr/share/fonts/jetbrains-mono-nerd
if [ -f /ctx/recursos/JetBrainsMonoNerdFont-Regular.ttf ]; then
    cp /ctx/recursos/JetBrainsMonoNerdFont-*.ttf /usr/share/fonts/jetbrains-mono-nerd/
    chmod 644 /usr/share/fonts/jetbrains-mono-nerd/*.ttf
fi

if [ -f /ctx/recursos/NotoColorEmoji.ttf ]; then
    mkdir -p /usr/share/fonts/noto-color-emoji
    cp /ctx/recursos/NotoColorEmoji.ttf /usr/share/fonts/noto-color-emoji/
    chmod 644 /usr/share/fonts/noto-color-emoji/*.ttf
fi

fc-cache -f

# 4. Iconos Tela y Cursores Bibata
mkdir -p /usr/share/icons
tar -xzf /ctx/recursos/Tela-icon-theme.tar.gz -C /tmp/
chmod +x /tmp/Tela-icon-theme/install.sh
/tmp/Tela-icon-theme/install.sh -d /usr/share/icons
rm -rf /tmp/Tela-icon-theme

tar -xf /ctx/recursos/Bibata-Modern-Classic.tar.xz -C /usr/share/icons/
tar -xf /ctx/recursos/Bibata-Modern-Ice.tar.xz -C /usr/share/icons/
find /usr/share/icons/Bibata-Modern-* -type d -exec chmod 755 {} +
find /usr/share/icons/Bibata-Modern-* -type f -exec chmod 644 {} +

# 5. Wallpapers e Iconos desde IconsWalls
DIR_TEMPORAL="/tmp/git_iconswalls_backup"
rm -rf "$DIR_TEMPORAL"
mkdir -p /etc/skel/Imágenes

if git clone --depth 1 https://github.com/Rupeji/IconsWalls.git "$DIR_TEMPORAL"; then
    [ -d "$DIR_TEMPORAL/Wallpapers" ] && cp -r "$DIR_TEMPORAL/Wallpapers" /etc/skel/Imágenes/
    [ -d "$DIR_TEMPORAL/Iconos" ] && cp -r "$DIR_TEMPORAL/Iconos" /etc/skel/Imágenes/
    rm -rf "$DIR_TEMPORAL"
else
    echo "AVISO: No se pudo clonar IconsWalls; se continúa sin wallpapers e iconos extra." >&2
fi
# Permisos limpios (carpetas 755, archivos 644)
find /etc/skel/.config /etc/skel/.local /etc/skel/Imágenes -type d -exec chmod 755 {} +
find /etc/skel/.config /etc/skel/.local /etc/skel/Imágenes -type f -exec chmod 644 {} +
