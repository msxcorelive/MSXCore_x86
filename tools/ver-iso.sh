#!/bin/bash
# Verifica la ISO generada sin necesidad de arrancarla
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/msxcore-live.iso"
SQ="$ROOT/binary/live/filesystem.squashfs"

echo "===== TAMANO ====="
ls -lh "$ISO" 2>/dev/null || echo "ISO no encontrada"

echo "===== ESTRUCTURA RAIZ ====="
xorriso -indev "$ISO" -find / -maxdepth 1 2>/dev/null

echo "===== EL TORITO (BIOS + UEFI) ====="
xorriso -indev "$ISO" -report_el_torito plain 2>/dev/null

echo "===== COMPONENTES CLAVE EN EL SQUASHFS ====="
if [ -f "$SQ" ]; then
    unsquashfs -ll "$SQ" 2>/dev/null | grep -E "opt/openMSX/bin/openmsx$|usr/local/bin/openmsx$|usr/bin/openbox$|usr/bin/Xorg$|usr/bin/startx$|home/msx/.xinitrc$"
else
    echo "squashfs no disponible en binary/"
fi

echo "===== KERNEL E INITRD ====="
xorriso -indev "$ISO" -find /live -maxdepth 1 2>/dev/null
