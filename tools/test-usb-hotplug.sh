#!/bin/bash
# Prueba la conexion en caliente de una memoria USB en la imagen MSX.
# Conecta un pendrive vfat etiquetado JUEGOS y comprueba, al apagar, si
# aparece (plug) o desaparece (unplug) la carpeta en la particion MSXMEDIA.
# Uso: tools/test-usb-hotplug.sh plug | unplug
set -uo pipefail

MODE="${1:-plug}"
# FSTYPE=ntfs crea la memoria de prueba con NTFS en vez de FAT.
FSTYPE="${FSTYPE:-vfat}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# La imagen puede estar en otra ruta: IMG=/ruta/msxcore-live-x86.img
IMG="${IMG:-$ROOT/msxcore-live-x86.img}"
BASE="${MSX_TEST_DIR:-$ROOT/.test}"
if [ "$FSTYPE" = "vfat" ]; then
    USB="$BASE/juegos.img"
else
    USB="$BASE/juegos-$FSTYPE.img"
fi
OUT="$BASE/hotplug-$FSTYPE-$MODE"
rm -rf "$OUT"; mkdir -p "$OUT"

[ -f "$IMG" ] || { echo "ERROR: falta $IMG"; exit 1; }
mkdir -p "$(dirname "$USB")"
if [ ! -f "$USB" ]; then
    if [ "$FSTYPE" = "ntfs" ]; then
        command -v mkfs.ntfs >/dev/null 2>&1 || { echo "ERROR: falta mkfs.ntfs (ntfs-3g)"; exit 1; }
        truncate -s 64M "$USB"
        mkfs.ntfs -F -Q -L JUEGOS "$USB" >/dev/null
        echo "creada $USB (NTFS, etiqueta JUEGOS)"
    else
        truncate -s 32M "$USB"
        mkfs.vfat -n JUEGOS "$USB" >/dev/null
        printf 'prueba de automontaje\n' > "$OUT/TEST.TXT"
        mcopy -i "$USB" "$OUT/TEST.TXT" ::/TEST.TXT
        echo "creada $USB (vfat, etiqueta JUEGOS)"
    fi
fi

# CPU de la prueba: 32 bits de la epoca (SSE4.1, sin AVX2), ver test-iso.sh.
CPU="${QEMU_CPU:-core2duo}"

# Una sola VM: cualquier QEMU anterior de otra prueba se detiene primero.
pkill -9 -f '[q]emu-system-i386' 2>/dev/null || true

qemu-system-i386 -m 2048 -smp 2 -accel tcg,thread=multi -cpu "$CPU" \
    -device qemu-xhci,id=xhci \
    -drive id=usbdisk,if=none,format=raw,file="$IMG" \
    -device usb-storage,drive=usbdisk,bootindex=1 \
    -boot order=c -vga std -display none \
    -monitor unix:"$OUT/monitor.sock",server,nowait \
    -serial pty -net none -no-reboot > "$OUT/qemu.out" 2>&1 &
QPID=$!
cleanup() {
    [ -n "${CATPID:-}" ] && kill "$CATPID" 2>/dev/null
    kill "$QPID" 2>/dev/null
    sleep 1
    kill -9 "$QPID" 2>/dev/null
}
trap cleanup EXIT

PTS=""
for i in $(seq 1 40); do
    PTS=$(grep -o '/dev/pts/[0-9]*' "$OUT/qemu.out" 2>/dev/null | head -1)
    [ -n "$PTS" ] && break; sleep 1
done
echo "QEMU pid=$QPID serial=$PTS modo=$MODE [$(date +%H:%M:%S)]"

say() { echo "$*" | socat - UNIX-CONNECT:"$OUT/monitor.sock" >/dev/null 2>&1; }

# Drenar el pty en segundo plano evita que su buffer (4 KiB) desborde y se
# pierda la linea que marca el final del arranque.
: > "$OUT/serial.txt"
cat "$PTS" >> "$OUT/serial.txt" 2>/dev/null &
CATPID=$!

echo "--- esperando el arranque ---"
for i in $(seq 1 200); do
    grep -q 'iniciando startx' "$OUT/serial.txt" && { echo "kiosco arrancado [$(date +%H:%M:%S)]"; break; }
    sleep 3
done
sleep 15

echo "--- conectando memoria JUEGOS ---"
say "drive_add 0 if=none,id=hot,format=raw,file=$USB"
say "device_add usb-storage,drive=hot,id=hotusb,bus=xhci.0"
sleep 45

if [ "$MODE" = "unplug" ]; then
    echo "--- desconectando memoria ---"
    say "device_del hotusb"
    sleep 30
    say "drive_del hot"
    sleep 5
fi

say "screendump $OUT/final.ppm"; sleep 1
if [ -s "$OUT/final.ppm" ]; then
    convert "$OUT/final.ppm" -resize 800x "$OUT/final.png" 2>/dev/null
    rm -f "$OUT/final.ppm"
    echo "captura final: $OUT/final.png"
fi

echo "--- apagando ---"
say "system_powerdown"
for i in $(seq 1 60); do kill -0 "$QPID" 2>/dev/null || break; sleep 2; done
say "quit" >/dev/null 2>&1
sleep 2
kill -9 "$QPID" 2>/dev/null

echo "--- contenido de MSXMEDIA en la imagen ---"
# La particion de medios es la entrada 3 del MBR; su LBA varia con la ISO
START=$(python3 - "$IMG" <<'PY'
import struct, sys
with open(sys.argv[1], "rb") as f:
    f.seek(446 + 2 * 16 + 8)
    print(struct.unpack("<I", f.read(4))[0])
PY
)
OFF=$((START * 512))
export MTOOLS_SKIP_CHECK=1
LIST=$(mdir -i "$IMG@@$OFF" ::/ 2>&1)
echo "$LIST" | sed '/^$/d'
if [ "$MODE" = "plug" ]; then
    if echo "$LIST" | grep -qi 'JUEGOS'; then
        echo "RESULTADO: JUEGOS montada en MSXMEDIA (OK)"
    else
        echo "RESULTADO: JUEGOS NO aparece en MSXMEDIA (FALLO)"
    fi
else
    if echo "$LIST" | grep -qi 'JUEGOS'; then
        echo "RESULTADO: JUEGOS sigue apareciendo tras desconectar (FALLO)"
    else
        echo "RESULTADO: JUEGOS retirada de MSXMEDIA (OK)"
    fi
fi
echo "=== fin $FSTYPE $MODE [$(date +%H:%M:%S)] ==="
