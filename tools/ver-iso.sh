#!/bin/bash
# Verifica la ISO generada sin necesidad de arrancarla. Falla (exit 1) si
# falta algun componente imprescindible para el kiosco.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/msxcore-live.iso"
SQ="$ROOT/binary/live/filesystem.squashfs"

fail() { echo "ERROR: $*" >&2; exit 1; }

echo "===== TAMANO ====="
[ -f "$ISO" ] || fail "ISO no encontrada: $ISO"
ls -lh "$ISO"

echo "===== ESTRUCTURA RAIZ ====="
xorriso -indev "$ISO" -find / -maxdepth 1 2>/dev/null

echo "===== EL TORITO (BIOS + UEFI) ====="
TORITO=$(xorriso -indev "$ISO" -report_el_torito plain 2>/dev/null)
echo "$TORITO"
echo "$TORITO" | grep -qi 'El Torito boot img' || fail "la ISO no tiene registro El Torito"

echo "===== COMPONENTES CLAVE EN EL SQUASHFS ====="
[ -f "$SQ" ] || fail "squashfs no disponible en binary/"
LIST=$(unsquashfs -ll "$SQ" 2>/dev/null)
[ -n "$LIST" ] || fail "no se pudo leer $SQ"
MISSING=""
for f in opt/openMSX/bin/openmsx usr/local/bin/openmsx usr/bin/openbox usr/bin/Xorg \
         usr/bin/startx home/msx/.xinitrc usr/bin/fc-cache; do
    if echo "$LIST" | grep -qE "squashfs-root/${f}( ->.*)?$"; then
        echo "OK    $f"
    else
        echo "FALTA $f"
        MISSING="$MISSING $f"
    fi
done
[ -z "$MISSING" ] || fail "faltan componentes en el squashfs:$MISSING"

echo "===== KERNEL E INITRD ====="
LIVE=$(xorriso -indev "$ISO" -find /live -maxdepth 1 2>/dev/null)
echo "$LIVE"
echo "$LIVE" | grep -q '686-pae' || fail "no hay kernel 686-pae en /live"
echo "$LIVE" | grep -q 'initrd' || fail "no hay initrd en /live"

echo "OK: ISO verificada"
