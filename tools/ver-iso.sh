#!/bin/bash
# Verifica la ISO generada sin necesidad de arrancarla. Falla (exit 1) si
# falta algun componente imprescindible para el kiosco.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/msxcore-live.iso"
SQ="$ROOT/binary/live/filesystem.squashfs"

fail() { echo "ERROR: $*" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "===== TAMANO ====="
[ -f "$ISO" ] || fail "ISO no encontrada: $ISO"
ls -lh "$ISO"

echo "===== ESTRUCTURA RAIZ ====="
xorriso -indev "$ISO" -find / -maxdepth 1 2>/dev/null

echo "===== EL TORITO (BIOS + UEFI) ====="
xorriso -indev "$ISO" -report_el_torito plain 2>/dev/null | tee "$TMP/torito.txt"
grep -qi 'El Torito boot img' "$TMP/torito.txt" || fail "la ISO no tiene registro El Torito"

echo "===== COMPONENTES CLAVE EN EL SQUASHFS ====="
[ -f "$SQ" ] || fail "squashfs no disponible en binary/"
unsquashfs -ll "$SQ" > "$TMP/sq.txt" 2>/dev/null || fail "no se pudo leer $SQ"
[ -s "$TMP/sq.txt" ] || fail "listado squashfs vacio"
MISSING=""
for f in opt/openMSX/bin/openmsx usr/local/bin/openmsx usr/bin/openbox usr/bin/Xorg \
         usr/bin/startx home/msx/.xinitrc usr/bin/fc-cache; do
    if grep -qE "squashfs-root/${f}( ->.*)?$" "$TMP/sq.txt"; then
        echo "OK    $f"
    else
        echo "FALTA $f"
        MISSING="$MISSING $f"
    fi
done
[ -z "$MISSING" ] || fail "faltan componentes en el squashfs:$MISSING"

echo "===== KERNEL E INITRD ====="
xorriso -indev "$ISO" -find /live -maxdepth 1 2>/dev/null | tee "$TMP/live.txt"
grep -q '686-pae' "$TMP/live.txt" || fail "no hay kernel 686-pae en /live"
grep -q 'initrd' "$TMP/live.txt" || fail "no hay initrd en /live"

echo "OK: ISO verificada"
