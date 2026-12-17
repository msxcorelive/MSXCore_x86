#!/bin/bash
# Prueba automatica NTFS para CI: arranca msxcore-live-x86.img en QEMU, entra por
# la consola tty2 con el teclado virtual (sendkey) y un script dejado en
# MSXMEDIA que vuelca por /dev/ttyS0, enchufa un pendrive NTFS "JUEGOS",
# comprueba que se monta, que se lee y que se puede escribir, lo desenchufa
# y verifica en el host que lo escrito quedo en la imagen NTFS y que la
# carpeta JUEGOS desaparecio de MSXMEDIA.
#
# Necesita root (losetup) y: qemu-system-i386, socat, imagemagick, tesseract,
# ntfs-3g (mkfs.ntfs, ntfscp, ntfscat, ntfsls), mtools, sfdisk, python3.
#
# Uso: sudo -E ./tools/ci-ntfs-test.sh
set -uo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMG="${IMG:-$ROOT/msxcore-live-x86.img}"
BASE="${MSX_TEST_DIR:-$ROOT/.test}"
OUT="$BASE/ci-ntfs"
WORK=""
LOOP=""
LOOP2=""
QPID=""

[ "$(id -u)" = 0 ] || { echo "ERROR: ejecutar como root (sudo)" >&2; exit 1; }
[ -f "$IMG" ] || { echo "ERROR: falta $IMG" >&2; exit 1; }
for t in qemu-system-i386 socat convert tesseract sfdisk losetup partx \
         mkfs.ntfs ntfscp ntfscat ntfsls mcopy mdir python3; do
    command -v "$t" >/dev/null || { echo "ERROR: falta la herramienta $t" >&2; exit 1; }
done

rm -rf "$OUT"
mkdir -p "$OUT"
WORK="$(mktemp -d /tmp/msx-ci-ntfs.XXXXXX)"

cleanup() {
    if [ -n "$QPID" ] && kill -0 "$QPID" 2>/dev/null; then
        kill "$QPID" 2>/dev/null
        sleep 1
        kill -9 "$QPID" 2>/dev/null
    fi
    [ -n "$LOOP" ] && losetup -d "$LOOP" 2>/dev/null
    [ -n "$LOOP2" ] && losetup -d "$LOOP2" 2>/dev/null
    [ -n "$WORK" ] && rm -rf "$WORK"
}
trap cleanup EXIT INT TERM

# Una sola VM: si quedo un QEMU de otra prueba de este repo, se detiene.
pkill -9 -f '[q]emu-system-i386' 2>/dev/null || true

echo "=== preparando copia de la imagen y pendrive NTFS ==="
cp --sparse=always "$IMG" "$WORK/live.img"
BASEIMG="$WORK/live.img"

# Offset de la particion MSXMEDIA (entrada 3 del MBR, campo LBA en +8)
START=$(python3 - "$BASEIMG" <<'PY'
import struct, sys
with open(sys.argv[1], "rb") as f:
    f.seek(446 + 2 * 16 + 8)
    print(struct.unpack("<I", f.read(4))[0])
PY
)
OFF=$((START * 512))
echo "MSXMEDIA LBA=$START offset=$OFF"

# Script que se ejecuta en el invitado (se copia a MSXMEDIA de la copia)
cat > "$OUT/t.sh" <<'GUEST'
#!/bin/sh
exec >/dev/ttyS0 2>&1
echo "===TSTART==="
echo "user=$(id)"
echo "base:"
findmnt -no SOURCE,FSTYPE,OPTIONS /home/msx/msx-media
ls /home/msx/msx-media
i=0
while ! mountpoint -q /home/msx/msx-media/JUEGOS && [ $i -lt 150 ]; do i=$((i+1)); sleep 1; done
echo "===TMOUNTED==="
if mountpoint -q /home/msx/msx-media/JUEGOS; then echo JUEGOS_MOUNTED; else echo JUEGOS_NOT_MOUNTED; fi
findmnt -no SOURCE,FSTYPE,OPTIONS /home/msx/msx-media/JUEGOS
ls -ln /home/msx/msx-media/JUEGOS
echo "===TREAD==="
cat /home/msx/msx-media/JUEGOS/TEST.TXT 2>&1
echo "===TWRITE==="
if echo escrito-desde-msx > /home/msx/msx-media/JUEGOS/ESCRITO.TXT; then echo WRITE_OK; else echo WRITE_FAIL; fi
cat /home/msx/msx-media/JUEGOS/ESCRITO.TXT 2>&1
ls -ln /home/msx/msx-media/JUEGOS
echo "===TSYNC==="
sync
echo SYNC_OK
echo "===TWAITUNPLUG==="
i=0
while [ $i -lt 150 ]; do
  if ! mountpoint -q /home/msx/msx-media/JUEGOS && [ ! -d /home/msx/msx-media/JUEGOS ]; then break; fi
  i=$((i+1)); sleep 1
done
if mountpoint -q /home/msx/msx-media/JUEGOS || [ -d /home/msx/msx-media/JUEGOS ]; then echo UNPLUG_FAIL; else echo UNPLUG_OK; fi
echo "===TDONE==="
GUEST

export MTOOLS_SKIP_CHECK=1
mcopy -i "$BASEIMG@@$OFF" "$OUT/t.sh" ::/t.sh || { echo "ERROR: mcopy t.sh" >&2; exit 1; }

# Pendrive NTFS particionado, etiqueta JUEGOS, con TEST.TXT para leer
USB="$WORK/juegos-ntfs.img"
truncate -s 64M "$USB"
printf 'label: dos\n,,7\n' | sfdisk -q "$USB" >/dev/null 2>&1 || { echo "ERROR: sfdisk" >&2; exit 1; }
LOOP=$(losetup -fP --show "$USB")
partx -u "$LOOP" 2>/dev/null || true
for i in $(seq 1 20); do [ -b "${LOOP}p1" ] && break; sleep 0.5; done
[ -b "${LOOP}p1" ] || { echo "ERROR: no aparecio ${LOOP}p1" >&2; exit 1; }
mkfs.ntfs -F -Q -L JUEGOS "${LOOP}p1" >/dev/null || { echo "ERROR: mkfs.ntfs" >&2; exit 1; }
printf 'hola-desde-ntfs\n' > "$OUT/TEST.TXT"
ntfscp -f "${LOOP}p1" "$OUT/TEST.TXT" /TEST.TXT || { echo "ERROR: ntfscp seed" >&2; exit 1; }
sync
losetup -d "$LOOP"; LOOP=""
echo "pendrive NTFS listo: $(stat -c %s "$USB") bytes"

echo "=== arrancando QEMU [$(date +%H:%M:%S)] ==="
CPU="${QEMU_CPU:-core2duo}"
qemu-system-i386 -m 2048 -smp 2 -accel tcg,thread=multi -cpu "$CPU" \
    -device qemu-xhci,id=xhci \
    -drive id=usbdisk,if=none,format=raw,file="$BASEIMG" \
    -device usb-storage,drive=usbdisk,bootindex=1 \
    -boot order=c -vga std -display none \
    -monitor unix:"$OUT/monitor.sock",server,nowait \
    -serial file:"$OUT/serial.txt" -net none -no-reboot > "$OUT/qemu.out" 2>&1 &
QPID=$!
echo "QEMU pid=$QPID"

say() { echo "$*" | socat - UNIX-CONNECT:"$OUT/monitor.sock" >/dev/null 2>&1; }
keyname() {
    case "$1" in
        ' ') echo spc ;;
        '/') echo slash ;;
        '.') echo dot ;;
        '-') echo minus ;;
        '_') echo shift-minus ;;
        '>') echo shift-dot ;;
        '=') echo equal ;;
        *) echo "$1" ;;
    esac
}
type_keys() {
    local s="$1" i ch
    for ((i = 0; i < ${#s}; i++)); do
        ch="${s:i:1}"
        say "sendkey $(keyname "$ch")"
        sleep 0.12
    done
    say "sendkey ret"
    sleep 0.3
}
ocr() {
    say "screendump $OUT/screen.ppm"; sleep 1
    [ -s "$OUT/screen.ppm" ] || { echo ""; return; }
    convert "$OUT/screen.ppm" -colorspace Gray -negate -resize 150% "$OUT/screen.png" 2>/dev/null
    tesseract "$OUT/screen.png" stdout --psm 6 2>/dev/null | tr -d '\r'
}

echo "=== esperando arranque [$(date +%H:%M:%S)] ==="
for i in $(seq 1 420); do grep -qa 'iniciando startx' "$OUT/serial.txt" && break; sleep 1; done
grep -qa 'iniciando startx' "$OUT/serial.txt" || { echo "ERROR: no arranco X"; tail -n 30 "$OUT/serial.txt"; exit 1; }
# Esperar a que Xorg/openMSX esten arriba antes de cambiar a tty2.
for i in $(seq 1 240); do grep -qa 'Maquina por defecto' "$OUT/serial.txt" && break; sleep 1; done
sleep 5

echo "=== cambiando a tty2 y entrando ==="
say "sendkey ctrl-alt-f2"; sleep 3
T=""
for i in $(seq 1 15); do
    T=$(ocr)
    echo "$T" | grep -qi 'login' && break
    say "sendkey ctrl-alt-f2"; sleep 2
done
echo "--- OCR tty2 ---"; echo "$T" | head -15

logged=0
for attempt in 1 2 3; do
    type_keys "msx"
    sleep 4
    type_keys "msxcore"
    for i in $(seq 1 25); do
        sleep 2
        T=$(ocr)
        if echo "$T" | grep -Eq 'msx@|Linux MSXCORE|comes with ABSOLUTELY'; then logged=1; break; fi
        if echo "$T" | grep -qi 'Login incorrect'; then break; fi
    done
    [ "$logged" = 1 ] && break
    echo "--- OCR intento $attempt ---"; echo "$T" | head -10
done
echo "tty2 login=$logged"
sleep 2

echo "=== lanzando script de prueba en el invitado ==="
type_keys "sh /home/msx/msx-media/t.sh"
for i in $(seq 1 60); do grep -qa '===TSTART===' "$OUT/serial.txt" && break; sleep 1; done
if ! grep -qa '===TSTART===' "$OUT/serial.txt"; then
    echo "ERROR: el script no arranco en el invitado"
    echo "--- OCR actual ---"; ocr | head -20
    echo "--- serial ---"; tr -d '\r' < "$OUT/serial.txt" | tail -30
    exit 1
fi
echo "TSTART visto [$(date +%H:%M:%S)]"

echo "=== enchufando pendrive NTFS JUEGOS ==="
say "drive_add 0 if=none,id=hot,format=raw,file=$USB"
say "device_add usb-storage,drive=hot,id=hotusb,bus=xhci.0"
for i in $(seq 1 150); do grep -qa '===TMOUNTED===' "$OUT/serial.txt" && break; sleep 1; done
for i in $(seq 1 150); do grep -qa 'SYNC_OK' "$OUT/serial.txt" && break; sleep 1; done
for i in $(seq 1 150); do grep -qa '===TWAITUNPLUG===' "$OUT/serial.txt" && break; sleep 1; done
sleep 1

echo "=== desenchufando ==="
say "device_del hotusb"; sleep 10
say "drive_del hot"
for i in $(seq 1 150); do grep -qa '===TDONE===' "$OUT/serial.txt" && break; sleep 1; done
sleep 1

echo "--- salida del invitado ---"
tr -d '\r' < "$OUT/serial.txt" > "$OUT/serial.clean"
sed -n '/===TSTART===/,$p' "$OUT/serial.clean" | head -60

echo "=== apagando [$(date +%H:%M:%S)] ==="
say "system_powerdown"
for i in $(seq 1 90); do kill -0 "$QPID" 2>/dev/null || break; sleep 2; done
kill -0 "$QPID" 2>/dev/null && { say "quit"; sleep 3; kill -9 "$QPID" 2>/dev/null; }
wait "$QPID" 2>/dev/null || true
QPID=""
sleep 2

FAIL=0
check() {
    local desc="$1"; shift
    if "$@"; then echo "OK    $desc"; else echo "FALLO $desc"; FAIL=1; fi
}
has() { grep -qF "$1" "$OUT/serial.clean"; }

echo "=== resultados del invitado ==="
for m in '===TSTART===' '===TMOUNTED===' 'JUEGOS_MOUNTED' '===TREAD===' 'hola-desde-ntfs' \
         '===TWRITE===' 'WRITE_OK' 'escrito-desde-msx' 'SYNC_OK' '===TWAITUNPLUG===' \
         'UNPLUG_OK' '===TDONE==='; do
    check "serial contiene: $m" has "$m"
done
check "filesystem NTFS montado (fuseblk/ntfs/ntfs3)" \
    grep -Eq '^/dev/sd[a-z0-9]+ (fuseblk|ntfs|ntfs3) ' "$OUT/serial.clean"

echo "=== verificacion en el host: fichero escrito en el NTFS ==="
LOOP2=$(losetup -fP --show "$USB")
partx -u "$LOOP2" 2>/dev/null || true
for i in $(seq 1 20); do [ -b "${LOOP2}p1" ] && break; sleep 0.5; done
if [ -b "${LOOP2}p1" ]; then
    ntfsls -f -l "${LOOP2}p1" 2>&1 | sed '/^$/d'
    ESC=$(ntfscat -f "${LOOP2}p1" /ESCRITO.TXT 2>/dev/null | tr -d '\r\n')
    LEC=$(ntfscat -f "${LOOP2}p1" /TEST.TXT 2>/dev/null | tr -d '\r\n')
    echo "ESCRITO.TXT = '$ESC'"
    echo "TEST.TXT    = '$LEC'"
    [ "$ESC" = "escrito-desde-msx" ] && echo "OK    ESCRITO.TXT persistio en NTFS" || { echo "FALLO ESCRITO.TXT en NTFS"; FAIL=1; }
    [ "$LEC" = "hola-desde-ntfs" ] && echo "OK    TEST.TXT intacto" || { echo "FALLO TEST.TXT"; FAIL=1; }
else
    echo "FALLO no aparecio ${LOOP2}p1 en el host"; FAIL=1
fi
losetup -d "$LOOP2" 2>/dev/null; LOOP2=""

echo "=== MSXMEDIA tras apagar (no debe quedar JUEGOS) ==="
LIST=$(mdir -i "$BASEIMG@@$OFF" ::/ 2>&1)
echo "$LIST" | sed '/^$/d'
if echo "$LIST" | grep -qi 'JUEGOS'; then
    echo "FALLO la carpeta JUEGOS sigue en MSXMEDIA"; FAIL=1
else
    echo "OK    MSXMEDIA limpia (sin JUEGOS)"
fi

if [ "$FAIL" -eq 0 ]; then
    echo "OK: prueba NTFS superada"
    exit 0
else
    echo "ERROR: prueba NTFS fallida" >&2
    tail -n 30 "$OUT/serial.clean" >&2
    exit 1
fi
