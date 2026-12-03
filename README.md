# 🎮 Bazzite + KineticWE — Instrucciones para cocinaar tu ISO personalizada

Script interactivo en Bash diseñado para descargar las imágenes personalizadas de **Bazzite KineticWE** alojadas en GitHub Container Registry (`ghcr.io`) y generar ("hornear") tus propias imágenes `.iso` listas para instalar mediante `bootc-image-builder`.

---

## ✨ Características principales

* **Selección interactiva de variantes:** Soporta builds para PC de escritorio/portátiles (AMD, Intel, NVIDIA Legacy y NVIDIA Open) y consolas portátiles tipo *Handheld/Deck*.
* **Gestión automática de dependencias:** Detecta tu distribución Linux (`dnf`, `dnf5`, `apt`, `pacman`, `zypper` o sistemas atómicos `rpm-ostree`) e instala/activa **Podman** automáticamente si no está disponible.
* **Parcheo transparente:** Adapta temporalmente `/usr/lib/os-release` para asegurar compatibilidad total con `bootc-image-builder` y configura Anaconda para hacer `bootc switch` automático tras la instalación.
* **Limpieza integrada:** Incluye una opción para purgar cachés, volúmenes e imágenes huérfanas de Podman y liberar espacio en disco.

---

## 📦 Variantes disponibles

| Opción | Variante | Imagen en GHCR | Archivo ISO generado |
| :---: | :--- | :--- | :--- |
| **1** | AMD / Intel (Desktop & Laptops) | `ghcr.io/rupeji/bazzite-kinetic:latest` | `bazzite-kinetic.iso` |
| **2** | NVIDIA Viejas / Legacy (Desktop & Laptops) | `ghcr.io/rupeji/bazzite-kinetic-nvidia:latest` | `bazzite-kinetic-nvidia.iso` |
| **3** | NVIDIA Nuevas / Open (Desktop & Laptops) | `ghcr.io/rupeji/bazzite-kinetic-nvidia-open:latest` | `bazzite-kinetic-nvidia-open.iso` |
| **4** | Deck AMD / Intel (Handhelds) | `ghcr.io/rupeji/bazzite-kinetic-deck:latest` | `bazzite-kinetic-deck.iso` |
| **5** | Deck NVIDIA (Handhelds) | `ghcr.io/rupeji/bazzite-kinetic-deck-nvidia:latest` | `bazzite-kinetic-deck-nvidia.iso` |

---

## 📋 Requisitos previos

* Un sistema Linux con permisos de administrador (`sudo`).
* **Espacio libre en disco:** Al menos **25–30 GB** libres para descargar la imagen base, construir la capa temporal y exportar la ISO final.
* **Sistema de archivos compatible:** No ejecutes el script desde una unidad formateada en **FAT32** (`vfat`), ya que la ISO supera los 4 GB. Usa `ext4`, `btrfs` o `exFAT`.

---

## 🚀 Cómo usar el script

1. Guarda el código de abajo en un archivo llamado `cocinar-iso.sh`.
2. Dale permisos de ejecución y ejecútalo:

```bash
chmod +x cocinar-iso.sh
./cocinar-iso.sh
```

3. Elige tu variante de hardware en el menú inicial y selecciona la opción **`3) [HORNEAR ISO]`**.
4. Una vez finalizado el proceso, encontrarás tu instalador en:
   ```text
   ./CustomBazzite/bootiso/<nombre-de-tu-variante>.iso
   ```

---

## 🛠️ Código del Script (`cocinar-iso.sh`)
```bash
#!/usr/bin/env bash

# =====================================================================
# COCINADOR DE ISO PERSONALIZADA (Bazzite + KineticWE)
# =====================================================================

SCRIPT_DIR=$(dirname "$(readlink -f "$0" 2>/dev/null || echo "$0")")
RUTA_DESTINO=$(cd "$SCRIPT_DIR" &>/dev/null && pwd)

if [ -z "$RUTA_DESTINO" ] || [ "$RUTA_DESTINO" = "/" ]; then
    RUTA_DESTINO="$HOME"
fi

TEMP_IMAGE="localhost/bazzite-kinetic-iso-prep:latest"
BIB_IMAGE="quay.io/centos-bootc/bootc-image-builder:latest"
DIR_SALIDA="$RUTA_DESTINO/CustomBazzite"
CONFIG_TOML="/tmp/bazzite-kinetic-builder-config.toml"

# Variables activas (se rellenan al elegir variante)
VARIANTE_NOMBRE=""
IMAGE_URI=""
ISO_FILENAME=""

VERDE='\033[0;32m'
AZUL='\033[0;34m'
AMARILLO='\033[1;33m'
ROJO='\033[0;31m'
NC='\033[0m'

pausar() {
    echo -e "\n${AMARILLO}Presiona [Intro] para continuar...${NC}"
    read -r
}

seleccionar_variante() {
    while true; do
        clear
        echo -e "${AZUL}=================================================================${NC}"
        echo -e "   🎯 SELECCIONA LA VARIANTE DE BAZZITE KINETICWE A COCINAR"
        echo -e "${AZUL}=================================================================${NC}"
        echo -e " 1) ${VERDE}Bazzite Kineticwe (AMD/Intel Desktop & Laptops)${NC}"
        echo -e " 2) ${VERDE}Bazzite Kineticwe (NVIDIA Viejas Desktop & Laptops)${NC}"
        echo -e " 3) ${VERDE}Bazzite Kineticwe (NVIDIA Nuevas Desktop & Laptops)${NC}"
        echo -e " 4) ${AMARILLO}Bazzite Kineticwe Deck (AMD/Intel Handhelds)${NC}"
        echo -e " 5) ${AMARILLO}Bazzite Kineticwe Deck (NVIDIA Handhelds)${NC}"
        echo -e " 0) Salir"
        echo -e "${AZUL}=================================================================${NC}"

        read -rp "Elige una build [0-5]: " op_var

        case $op_var in
            1)
                VARIANTE_NOMBRE="Bazzite Kineticwe (AMD/Intel Desktop & Laptops)"
                IMAGE_URI="ghcr.io/rupeji/bazzite-kinetic:latest"
                ISO_FILENAME="bazzite-kinetic.iso"
                return 0
                ;;
            2)
                VARIANTE_NOMBRE="Bazzite Kineticwe (NVIDIA Viejas Desktop & Laptops)"
                IMAGE_URI="ghcr.io/rupeji/bazzite-kinetic-nvidia:latest"
                ISO_FILENAME="bazzite-kinetic-nvidia.iso"
                return 0
                ;;
            3)
                VARIANTE_NOMBRE="Bazzite Kineticwe (NVIDIA Nuevas Desktop & Laptops)"
                IMAGE_URI="ghcr.io/rupeji/bazzite-kinetic-nvidia-open:latest"
                ISO_FILENAME="bazzite-kinetic-nvidia-open.iso"
                return 0
                ;;
            4)
                VARIANTE_NOMBRE="Bazzite Kineticwe Deck (AMD/Intel Handhelds)"
                IMAGE_URI="ghcr.io/rupeji/bazzite-kinetic-deck:latest"
                ISO_FILENAME="bazzite-kinetic-deck.iso"
                return 0
                ;;
            5)
                VARIANTE_NOMBRE="Bazzite Kineticwe Deck (NVIDIA Handhelds)"
                IMAGE_URI="ghcr.io/rupeji/bazzite-kinetic-deck-nvidia:latest"
                ISO_FILENAME="bazzite-kinetic-deck-nvidia.iso"
                return 0
                ;;
            0)
                echo -e "\n${VERDE}Saliendo... ¡Hasta luego!${NC}"
                exit 0
                ;;
            *)
                echo -e "\n${ROJO}Opción incorrecta.${NC}"
                sleep 1.2
                ;;
        esac
    done
}

verificar_podman() {
    if command -v podman &> /dev/null; then
        sudo systemctl enable --now podman.socket &>/dev/null || true
        echo -e "${VERDE}[✓] El motor Podman ya está instalado y activo.${NC}"
        return 0
    fi

    echo -e "${AMARILLO}[!] 'podman' no está instalado. Intentando instalarlo automáticamente...${NC}"

    if command -v rpm-ostree &> /dev/null; then
        echo -e "${ROJO}[X] Estás en un sistema atómico (rpm-ostree) sin Podman.${NC}"
        echo -e "${AMARILLO}    Ejecuta 'rpm-ostree install podman' y reinicia el equipo antes de volver a usar este script.${NC}"
        return 1
    elif command -v dnf5 &> /dev/null; then
        sudo dnf5 install -y podman
    elif command -v dnf &> /dev/null; then
        sudo dnf install -y podman
    elif command -v apt-get &> /dev/null; then
        sudo apt-get update && sudo apt-get install -y podman
    elif command -v pacman &> /dev/null; then
        sudo pacman -Sy --noconfirm podman
    elif command -v zypper &> /dev/null; then
        sudo zypper install -y podman
    else
        echo -e "${ROJO}[X] No se reconoció el gestor de paquetes. Instala 'podman' manualmente.${NC}"
        return 1
    fi

    if command -v podman &> /dev/null; then
        sudo systemctl enable --now podman.socket &>/dev/null || true
        echo -e "${VERDE}[✓] Podman instalado y activado correctamente.${NC}"
        return 0
    else
        echo -e "${ROJO}[X] Falló la instalación de 'podman'.${NC}"
        return 1
    fi
}

limpiar_todo() {
    echo -e "\n${ROJO}[-] Eliminando directorios y archivos temporales...${NC}"
    sudo rm -rf "$DIR_SALIDA" "$CONFIG_TOML"
    if command -v podman &> /dev/null; then
        sudo podman rmi -f "$TEMP_IMAGE" &>/dev/null || true
        echo -e "${ROJO}[-] Ejecutando purga agresiva del motor Podman...${NC}"
        sudo podman system prune --all --volumes --force
    fi
    echo -e "${VERDE}[✓] Limpieza absoluta completada.${NC}"
    pausar
}

descargar_base() {
    echo -e "\n${AMARILLO}[+] Sincronizando $IMAGE_URI desde GitHub Packages...${NC}"
    verificar_podman || { pausar; return; }

    if sudo podman pull "$IMAGE_URI"; then
        echo -e "${VERDE}[✓] Imagen base descargada con éxito:${NC}"
        sudo podman images "$IMAGE_URI"
    else
        echo -e "${ROJO}[X] Error crítico de conexión al descargar la imagen.${NC}"
    fi
    pausar
}
