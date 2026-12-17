#!/bin/bash
# Genera msxcore-live-x86.img: ISO hibrida (BIOS+UEFI) + particion FAT32 "MSXMEDIA"
# con las carpetas ROM/CAS/DSK/UTILES y SYSBIOS (maquinas alternativas),
# montada en /home/msx/msx-media.
#
# Uso:  sudo ./tools/make-usb-img.sh
#       DATA_MB=2048 sudo ./tools/make-usb-img.sh    (particion de medios mayor)
set -euo pipefail

PROJ="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$PROJ/msxcore-live-x86.iso"
IMG="${IMG:-$PROJ/msxcore-live-x86.img}"
DATA_MB="${DATA_MB:-1024}"
LABEL="MSXMEDIA"

[ -f "$ISO" ] || { echo "ERROR: falta $ISO (ejecuta build-msx.sh)"; exit 1; }
for f in "$PROJ"/assets/sysbios/README.txt "$PROJ"/assets/sysbios/LEEME.txt \
         "$PROJ"/assets/sysbios/machines/RainBIOS_MSX1.xml \
         "$PROJ"/assets/sysbios/systemroms/rainbios_msx1.rom; do
    [ -f "$f" ] || { echo "ERROR: falta $f"; exit 1; }
done
for t in python3 mformat mmd mcopy mdir sha256sum; do
    command -v "$t" >/dev/null || { echo "ERROR: falta la herramienta $t"; exit 1; }
done

ISO_BYTES=$(stat -c %s "$ISO")
ISO_SECTORS=$((ISO_BYTES / 512))
[ $((ISO_BYTES % 512)) -eq 0 ] || { echo "ERROR: la ISO no esta alineada a 512 bytes"; exit 1; }

# La particion de datos empieza en el primer sector multiplo de 2048 tras la ISO
START=$(( (ISO_SECTORS + 2047) / 2048 * 2048 ))
DATA_SECTORS=$(( DATA_MB * 1024 * 1024 / 512 ))
END=$(( START + DATA_SECTORS - 1 ))
TOTAL_SECTORS=$(( END + 1 ))

echo "ISO       : $ISO_BYTES bytes ($ISO_SECTORS sectores)"
echo "MSXMEDIA  : LBA $START..$END (${DATA_MB} MiB)"
echo "Imagen    : $IMG ($TOTAL_SECTORS sectores = $((TOTAL_SECTORS*512)) bytes)"

rm -f "$IMG"
cp "$ISO" "$IMG"
truncate -s $((TOTAL_SECTORS * 512)) "$IMG"

# Entrada 3 de la tabla MBR (la 1 es la ISO, la 2 el ESP de UEFI)
python3 - "$IMG" "$START" "$DATA_SECTORS" <<'PY'
import struct, sys
img, start, count = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
chs = b"\xfe\xff\xff"          # CHS no valido: se usa LBA
entry = struct.pack("<B3sB3sII", 0x00, chs, 0x0C, chs, start, count)  # 0x0C = FAT32 LBA
with open(img, "r+b") as f:
    f.seek(446 + 2 * 16)
    f.write(entry)
PY

# Formato FAT32 y carpetas, sin montar el dispositivo (mtools con desplazamiento)
OFF=$((START * 512))
export MTOOLS_SKIP_CHECK=1 TZ=UTC
mformat -i "$IMG@@$OFF" -F -v "$LABEL" -T "$DATA_SECTORS" ::
mmd -i "$IMG@@$OFF" ::/ROM ::/CAS ::/DSK ::/UTILES ::/SYSBIOS
mmd -i "$IMG@@$OFF" ::/SYSBIOS/machines ::/SYSBIOS/systemroms
mcopy -i "$IMG@@$OFF" "$PROJ"/assets/sysbios/LEEME.txt ::/SYSBIOS/LEEME.txt
mcopy -i "$IMG@@$OFF" "$PROJ"/assets/sysbios/README.txt ::/SYSBIOS/README.txt
# Ejemplo listo para usar: RainBIOS MSX1 (maquina + ROM + licencia)
mcopy -i "$IMG@@$OFF" "$PROJ"/assets/sysbios/machines/* ::/SYSBIOS/machines/
mcopy -i "$IMG@@$OFF" "$PROJ"/assets/sysbios/systemroms/* ::/SYSBIOS/systemroms/
mcopy -i "$IMG@@$OFF" "$PROJ"/assets/licenses/RainBIOS-LICENSES.txt ::/SYSBIOS/RainBIOS-LICENSES.txt

LEEME=$(mktemp)
cat > "$LEEME" <<'TXT'
Carpetas para openMSX
=====================
ROM/    ROMs de cartucho (.rom)
CAS/    cintas (.cas)
DSK/    discos (.dsk)
UTILES/ cualquier otro fichero
SYSBIOS/ maquinas MSX alternativas (ver SYSBIOS/LEEME.txt)

Otras memorias USB que conectes al sistema aparecen como carpetas
dentro de msx-media, con el nombre de su etiqueta.

Copia aqui los ficheros desde cualquier sistema operativo (FAT32).
En el MSX estan en /home/msx/msx-media y se cargan desde el menu Media.
TXT
mcopy -i "$IMG@@$OFF" "$LEEME" ::/LEEME.TXT
rm -f "$LEEME"

echo "== contenido de MSXMEDIA =="
mdir -i "$IMG@@$OFF" -/ ::/ | sed '/^$/d'

# Resumen de la tabla de particiones resultante
echo "== tabla de particiones =="
sfdisk -d "$IMG" 2>/dev/null | grep -E '^/|start=' || true

# Ruta relativa para que 'sha256sum -c' funcione en la copia descargada
( cd "$(dirname "$IMG")" && sha256sum "$(basename "$IMG")" ) | tee "$IMG.sha256"
echo "OK: $IMG listo para grabar con tools/flash-usb.sh"
