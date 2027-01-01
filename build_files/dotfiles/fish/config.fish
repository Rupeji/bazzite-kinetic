set fish_greeting

# Añadir binarios compartidos del sistema
fish_add_path "/usr/bin"

# Inicializar Starship Prompt nativo
if command -v starship > /dev/null
# Capitalizar solo la inicial del usuario para Starship (ej: inhumano -> Inhumano)
set -gx STARSHIP_USER_CAP (string upper (string sub -l 1 $USER))(string sub -s 2 $USER)
    starship init fish | source
end

# Abreviaciones útiles para gestionar Bazzite cómodamente (Corregidas sin espacios)
abbr -a actualizar-flatpak 'flatpak update -y'
abbr -a limpieza           'flatpak uninstall --unused -y && sudo rpm-ostree cleanup -bm && podman image prune -af'
abbr -a actualizar-sistema 'sudo bootc upgrade'
abbr -a reparar            'sudo rpm-ostree cleanup -p && sudo ostree admin cleanup'
abbr -a actualizar-todo    'sudo bootc upgrade && flatpak update -y'

# Función para listar los comandos personalizados
function comandos --description "Muestra la lista de alias personalizados y su explicación"
    echo (set_color --bold blue)"=== COMANDOS PERSONALIZADOS ==="(set_color normal)
    echo (set_color green)"actualizar-flatpak "(set_color normal)": Actualiza únicamente los Flatpaks de forma manual si tienes prisa."
    echo (set_color green)"limpieza           "(set_color normal)": Limpieza profunda de residuos tanto de apps de usuario como del sistema."
    echo (set_color green)"actualizar-sistema "(set_color normal)": Descarga y prepara la última versión de tu ISO de GitHub (requiere reiniciar)."
    echo (set_color green)"reparar            "(set_color normal)": Soluciona el problema si falla la actualización y permite continuar la descarga donde se quedó."
    echo (set_color green)"actualizar-todo    "(set_color normal)": Actualiza la ISO y todo lo demás que tenga instalado de un solo golpe."
end

# Ejecutar Fastfetch al abrir la terminal si está instalado
if command -v fastfetch > /dev/null
    fastfetch
end
