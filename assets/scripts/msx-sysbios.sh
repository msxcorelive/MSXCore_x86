#!/bin/bash
# MSXCore: enlaza el contenido de MSXMEDIA/SYSBIOS en ~/.openMSX/share
# para que openMSX lo use como datos de usuario:
#   SYSBIOS/machines/*.xml (y subcarpetas) -> ~/.openMSX/share/machines
#   SYSBIOS/extensions/*.xml (y subcarpetas) -> ~/.openMSX/share/extensions
#   SYSBIOS/systemroms -> ~/.openMSX/share/systemroms/SYSBIOS
# En el sistema instalado tambien se lee USB-MSXMEDIA/SYSBIOS (solo lectura)
# como segunda fuente, con menos prioridad que la carpeta local.
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export LANG=C

MEDIA="${MSX_MEDIA_DIR:-}"
if [ -z "$MEDIA" ] && [ -r /etc/msxcore/media-dir ]; then
    IFS= read -r MEDIA < /etc/msxcore/media-dir || MEDIA=""
fi
[ -n "$MEDIA" ] || MEDIA="${HOME:-/home/msx}/msx-media"
if [ ! -d "$MEDIA" ] && [ -d /home/msx/msx-media ]; then
    MEDIA="/home/msx/msx-media"
fi

# En live, si existe una particion MSXMEDIA y udev aun no la ha montado en
# la carpeta activa, esperar un poco antes de enlazar. En instalado no se
# espera: la carpeta local ya existe y USB-MSXMEDIA es opcional.
if [ ! -e /etc/msxcore/installed ]; then
    if ! mountpoint -q "$MEDIA" 2>/dev/null \
       && blkid -o device -t LABEL=MSXMEDIA 2>/dev/null | grep -q .; then
        n=0
        while [ "$n" -lt 60 ]; do
            mountpoint -q "$MEDIA" 2>/dev/null && break
            sleep 0.25
            n=$((n + 1))
        done
    fi
fi

USER_SHARE="${OPENMSX_USER_DATA:-${HOME:-/home/msx}/.openMSX/share}"
mkdir -p "$USER_SHARE/machines" "$USER_SHARE/extensions" \
         "$USER_SHARE/systemroms" 2>/dev/null || exit 0

is_managed_link() {
    [ -L "$1" ] || return 1
    local t
    t=$(readlink "$1" 2>/dev/null) || return 1
    case "$t" in
        "$MEDIA"/*) return 0 ;;
        *[Mm][Ss][Xx][Mm][Ee][Dd][Ii][Aa]/*) return 0 ;;
    esac
    return 1
}

# Devuelve 0 si el enlace queda apuntando a $1. No pisa ficheros reales del
# sistema (por ejemplo los perfiles MSX1/MSX2 o C-BIOS_Disk.xml) ni enlaces
# no gestionados por MSXMEDIA.
link_entry() {
    local src="$1" dst="$2"
    if [ -L "$dst" ]; then
        if is_managed_link "$dst"; then
            rm -f "$dst" 2>/dev/null || return 1
        else
            [ "$(readlink "$dst" 2>/dev/null || true)" = "$src" ] && return 0
            return 1
        fi
    elif [ -e "$dst" ]; then
        return 1
    fi
    ln -s "$src" "$dst" 2>/dev/null || return 1
    return 0
}

ROOTS=()
MEDIA_DIR_RESOLVED=$(printf '%s' "$MEDIA" | sed 's#/*$##')
MEDIA="$MEDIA_DIR_RESOLVED"
add_root() {
    [ -n "${1:-}" ] || return 0
    [ -d "$1" ] || return 0
    ROOTS+=("$1")
}
add_root "$MEDIA/SYSBIOS"
for d in "$MEDIA"/USB-MSXMEDIA*/SYSBIOS; do
    [ -d "$d" ] && add_root "$d"
done

MACHINE_COUNT=0
EXTENSION_COUNT=0
ROM_COUNT=0

sync_category() {
    local cat="$1" dest="$USER_SHARE/$1" root entry name key count=0
    mkdir -p "$dest" 2>/dev/null || return 0
    local -A chosen=()
    local -A chosen_name=()

    for root in "${ROOTS[@]}"; do
        [ -d "$root/$cat" ] || continue
        for entry in "$root/$cat"/*.xml "$root/$cat"/*.XML; do
            [ -f "$entry" ] || continue
            name=${entry##*/}
            key=$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')
            [ -n "${chosen[$key]+x}" ] && continue
            chosen[$key]=1
            chosen_name[$key]="$name"
            if link_entry "$entry" "$dest/$name"; then
                count=$((count + 1))
            fi
        done
        for entry in "$root/$cat"/*/; do
            [ -d "$entry" ] || continue
            name=${entry%/}
            name=${name##*/}
            case "$name" in .*) continue ;; esac
            key=$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')
            [ -n "${chosen[$key]+x}" ] && continue
            chosen[$key]=1
            chosen_name[$key]="$name"
            if link_entry "${entry%/}" "$dest/$name"; then
                count=$((count + 1))
            fi
        done
    done

    # Borrar enlaces gestionados que ya no existen en MSXMEDIA/USB (o que
    # solo cambian de mayusculas/minusculas por venir de FAT32).
    for entry in "$dest"/* "$dest"/.[!.]* "$dest"/..?*; do
        [ -e "$entry" ] || [ -L "$entry" ] || continue
        name=${entry##*/}
        key=$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')
        if [ -n "${chosen[$key]+x}" ]; then
            if [ "$name" != "${chosen_name[$key]}" ] && is_managed_link "$entry"; then
                rm -f "$entry" 2>/dev/null || true
            fi
            continue
        fi
        if is_managed_link "$entry"; then
            rm -f "$entry" 2>/dev/null || true
        fi
    done

    if [ "$cat" = "machines" ]; then
        MACHINE_COUNT=$count
    else
        EXTENSION_COUNT=$count
    fi
}

sync_systemroms() {
    local dest="$USER_SHARE/systemroms" root idx=0 name
    mkdir -p "$dest" 2>/dev/null || return 0

    for entry in "$dest"/*; do
        [ -L "$entry" ] || continue
        if is_managed_link "$entry"; then
            rm -f "$entry" 2>/dev/null || true
        fi
    done

    for root in "${ROOTS[@]}"; do
        [ -d "$root/systemroms" ] || continue
        if [ "$idx" -eq 0 ]; then
            name="SYSBIOS"
        elif [ "$idx" -eq 1 ]; then
            name="SYSBIOS-USB"
        else
            name="SYSBIOS-USB-$idx"
        fi
        if [ -e "$dest/$name" ] && [ ! -L "$dest/$name" ]; then
            idx=$((idx + 1))
            continue
        fi
        if [ -L "$dest/$name" ]; then
            is_managed_link "$dest/$name" && rm -f "$dest/$name" 2>/dev/null || true
            if [ -L "$dest/$name" ]; then
                idx=$((idx + 1))
                continue
            fi
        fi
        if ln -s "$root/systemroms" "$dest/$name" 2>/dev/null; then
            ROM_COUNT=$((ROM_COUNT + 1))
        fi
        idx=$((idx + 1))
    done
}

sync_category machines
sync_category extensions
sync_systemroms

echo "msx-sysbios: machines=$MACHINE_COUNT extensions=$EXTENSION_COUNT systemroms=$ROM_COUNT"
exit 0
