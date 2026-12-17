#!/bin/bash
# Graba msxcore-live-x86.img en una memoria USB. DESTRUCTIVO: borra todo el USB.
#
# Uso:  sudo ./tools/flash-usb.sh /dev/sdX
#       sudo ./tools/flash-usb.sh --yes /dev/sdX    (sin preguntar)
set -euo pipefail

PROJ="$(cd "$(dirname "$0")/.." && pwd)"
IMG="${IMG:-$PROJ/msxcore-live-x86.img}"
ASSUME_YES=0

if [ "${1:-}" = "--yes" ] || [ "${1:-}" = "-y" ]; then
    ASSUME_YES=1
    shift
fi
DEV="${1:-}"

if [ -z "$DEV" ]; then
    echo "Uso: sudo $0 [--yes] /dev/sdX"
    echo
    echo "Discos disponibles:"
    lsblk -d -o NAME,SIZE,TYPE,TRAN,MODEL | grep -v loop || true
    exit 1
fi

[ -b "$DEV" ] || { echo "ERROR: $DEV no es un dispositivo de bloque"; exit 1; }
[ -f "$IMG" ] || { echo "ERROR: falta $IMG (ejecuta tools/make-usb-img.sh)"; exit 1; }

DISK="$(basename "$(readlink -f "$DEV")")"

# Nunca escribir sobre el disco que tiene el sistema en marcha
ROOT_SRC="$(findmnt -no SOURCE / || true)"
if [ -n "$ROOT_SRC" ]; then
    ROOT_DISK="$(lsblk -no PKNAME "$ROOT_SRC" 2>/dev/null || true)"
    if [ -n "$ROOT_DISK" ] && [ "$DISK" = "$ROOT_DISK" ]; then
        echo "ERROR: $DEV es el disco del sistema en marcha; abortando."
        exit 1
    fi
fi

IMG_BYTES=$(stat -c %s "$IMG")
DEV_BYTES=$(blockdev --getsize64 "$DEV")
if [ "$DEV_BYTES" -lt "$IMG_BYTES" ]; then
    echo "ERROR: el USB es mas pequeno que la imagen"
    echo "       USB:   $DEV_BYTES bytes"
    echo "       imagen:$IMG_BYTES bytes"
    exit 1
fi

# Desmontar las particiones del USB si estan montadas
while read -r part; do
    [ "$part" = "$DISK" ] && continue
    umount "/dev/$part" 2>/dev/null && echo "desmontado /dev/$part" || true
done < <(lsblk -ln -o NAME "$DEV")

echo
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINT,MODEL "$DEV"
echo
echo "IMAGEN : $IMG ($((IMG_BYTES/1024/1024)) MiB)"
echo "DESTINO: $DEV ($((DEV_BYTES/1024/1024/1024)) GiB)  <<< SE BORRARA ENTERO"
echo

if [ "$ASSUME_YES" -ne 1 ]; then
    read -r -p "Escribe SI para continuar: " ok
    [ "$ok" = "SI" ] || { echo "Cancelado."; exit 1; }
fi

echo "Grabando..."
dd if="$IMG" of="$DEV" bs=4M status=progress conv=fsync
sync
blockdev --flushbufs "$DEV" 2>/dev/null || true
partprobe "$DEV" 2>/dev/null || true

echo
echo "Listo. Expulsa el USB y arranca el PC (BIOS o UEFI, Secure Boot desactivado)."
echo "La particion MSXMEDIA aparece como unidad normal para copiar ROM/CAS/DSK."
