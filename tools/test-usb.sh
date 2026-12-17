#!/bin/bash
# Prueba la imagen USB de 32 bits (msxcore-live-x86.img) en QEMU como disco USB.
# Uso: tools/test-usb.sh bios | uefi | stop
set -uo pipefail

MODE="${1:-bios}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# La imagen puede estar en otra ruta: IMG=/ruta/msxcore-live-x86.img
IMG="${IMG:-$ROOT/msxcore-live-x86.img}"
BASE="${MSX_TEST_DIR:-$ROOT/.test}"
OUT="$BASE/usb-$MODE"

if [ "$MODE" = "stop" ]; then
    for d in "$BASE/usb-bios" "$BASE/usb-uefi"; do
        [ -f "$d/qemu.pid" ] && kill "$(cat "$d/qemu.pid")" 2>/dev/null
        rm -f "$d/qemu.pid"
    done
    pkill -9 -f '[q]emu-system-i386' 2>/dev/null
    echo "VMs detenidas"; exit 0
fi

[ -f "$IMG" ] || { echo "ERROR: falta $IMG"; exit 1; }
rm -rf "$OUT"; mkdir -p "$OUT"

# Una sola VM: cualquier QEMU anterior de otra prueba se detiene primero.
pkill -9 -f '[q]emu-system-i386' 2>/dev/null || true

FW=""
if [ "$MODE" = "uefi" ]; then
    CODE=""; VARS=""
    for d in /usr/share/OVMF /usr/share/ovmf; do
        if [ -f "$d/OVMF32_CODE_4M.fd" ] && [ -f "$d/OVMF32_VARS_4M.fd" ]; then
            CODE="$d/OVMF32_CODE_4M.fd"; VARS="$d/OVMF32_VARS_4M.fd"; break
        fi
    done
    if [ -z "$CODE" ]; then
        echo "ERROR: falta el firmware UEFI IA32 (instala ovmf-ia32)"; exit 1
    fi
    cp -f "$VARS" "$OUT/OVMF_VARS.fd"
    FW="-drive if=pflash,format=raw,readonly=on,file=$CODE -drive if=pflash,format=raw,file=$OUT/OVMF_VARS.fd"
fi

# CPU de la prueba: 32 bits de la epoca (SSE4.1, sin AVX2), ver test-iso.sh.
CPU="${QEMU_CPU:-core2duo}"

qemu-system-i386 -m 2048 -smp 2 -accel tcg,thread=multi -cpu "$CPU" -snapshot $FW \
    -device qemu-xhci,id=xhci \
    -drive id=usbdisk,if=none,format=raw,file="$IMG" \
    -device usb-storage,drive=usbdisk,bootindex=1 \
    -boot order=c -vga std -display none \
    -audiodev none,id=snd0 -device intel-hda -device hda-duplex,audiodev=snd0 \
    -monitor unix:"$OUT/monitor.sock",server,nowait \
    -serial pty -net none -no-reboot > "$OUT/qemu.out" 2>&1 &
QPID=$!
echo "$QPID" > "$OUT/qemu.pid"
# Al salir (exito, error o Ctrl+C) no se deja QEMU consumiendo CPU.
cleanup() {
    [ -n "${CATPID:-}" ] && kill "$CATPID" 2>/dev/null
    kill "$QPID" 2>/dev/null
    sleep 1
    kill -9 "$QPID" 2>/dev/null
    rm -f "$OUT/qemu.pid"
}
trap cleanup EXIT

PTS=""
for i in $(seq 1 40); do
    PTS=$(grep -o '/dev/pts/[0-9]*' "$OUT/qemu.out" 2>/dev/null | head -1)
    [ -n "$PTS" ] && break; sleep 1
done
echo "QEMU $MODE pid=$QPID serial=$PTS [$(date +%H:%M:%S)]"
[ -n "$PTS" ] || { echo "ERROR: sin pty serie"; exit 1; }

say() { echo "$*" | socat - UNIX-CONNECT:"$OUT/monitor.sock" >/dev/null 2>&1; }

# El pty se drena en segundo plano desde el arranque: si se lee a ratos, el
# buffer del terminal (4 KiB) desborda y se pierde el prompt de login.
: > "$OUT/serial.txt"
cat "$PTS" >> "$OUT/serial.txt" 2>/dev/null &
CATPID=$!

# Un solo descriptor abierto al pty: abrir y cerrar en cada envio hacia que
# login descartase la contrasena (su buffer de entrada se vacia al empezar
# a leerla) y acabase en "Login incorrect" o en timeout.
exec 3>"$PTS"
send() { printf '%s\r' "$1" >&3; }
typeslow() { local i; for ((i = 0; i < ${#1}; i++)); do printf '%s' "${1:i:1}" >&3; sleep 0.15; done; }
capall() { sleep "${1:-2}"; }

shot() { # $1 = nombre
    say "screendump $OUT/$1.ppm"; sleep 1
    [ -s "$OUT/$1.ppm" ] || { echo "[$1] sin captura"; return 1; }
    convert "$OUT/$1.ppm" -resize 1200x "$OUT/$1.png"; rm -f "$OUT/$1.ppm"
    local avg
    avg=$(convert "$OUT/$1.png" -resize 1x1! -format '%[pixel:p{0,0}]' info: 2>/dev/null)
    echo "[$1] $(date +%H:%M:%S) $avg"
}

# 0 si la pantalla es azulada (MSX BASIC) y no el escritorio gris de openbox
is_msx() {
    local avg r g b
    avg=$(convert "$1" -resize 1x1! -format '%[fx:int(255*r)],%[fx:int(255*g)],%[fx:int(255*b)]' info: 2>/dev/null)
    r=${avg%%,*}; local rest=${avg#*,}; g=${rest%%,*}; b=${rest#*,}
    [ $((b - r)) -gt 25 ]
}

echo "--- esperando MSX en pantalla ---"
ready=0
for i in $(seq 1 42); do
    sleep 10
    shot "w$i" > "$OUT/w$i.txt" 2>&1
    cat "$OUT/w$i.txt"
    if [ -s "$OUT/w$i.png" ] && is_msx "$OUT/w$i.png"; then ready=1; cp "$OUT/w$i.png" "$OUT/msx-up.png"; break; fi
done
echo "msx_visible=$ready [$(date +%H:%M:%S)]"

echo "--- login por serie ---"
# login vacia su buffer de entrada al empezar a leer la contrasena, asi que
# hay que esperar cada prompt y teclear despacio; de lo contrario la
# contrasena se pierde. Se comprueba el prompt real de bash, no el eco.
new_serial() { tail -c +$(( ${1:-0} + 1 )) "$OUT/serial.txt" 2>/dev/null; }
send_login() {
    local attempt i sz
    grep -q 'msx@MSXCORE' "$OUT/serial.txt" && { echo "login: ya en el shell"; return 0; }
    for attempt in 1 2 3; do
        for i in $(seq 1 240); do capall 1; grep -q 'login:' "$OUT/serial.txt" && break; sleep 1; done
        if ! grep -q 'login:' "$OUT/serial.txt"; then echo "login: sin prompt"; return 1; fi
        typeslow "msx"; sleep 0.5; send ""
        sz=$(wc -c < "$OUT/serial.txt")
        for i in $(seq 1 30); do
            capall 1
            new_serial "$sz" | grep -q 'Password:' && break
            new_serial "$sz" | grep -q 'Login incorrect' && break
        done
        if new_serial "$sz" | grep -q 'Password:'; then
            sleep 1
            typeslow "msxcore"; sleep 0.5; send ""
            sleep 4
        fi
        if grep -q 'msx@MSXCORE' "$OUT/serial.txt"; then echo "login: OK (intento $attempt)"; return 0; fi
        echo "login: intento $attempt fallido"
    done
    echo "login: DUDOSO (sigo)"
    return 1
}
send_login || true

echo "--- estado del sistema ---"
send "echo ===PROC===; pgrep -cx openmsx; echo ===MOUNT===; findmnt -no SOURCE,FSTYPE,OPTIONS /home/msx/msx-media; echo ===LS===; ls /home/msx/msx-media; echo ===ROM===; ls /home/msx/msx-media/ROM; echo ===DF===; df -h /home/msx/msx-media | tail -1; echo ===RCXML===; grep -c 'W-F4' /home/msx/.config/openbox/rc.xml; echo ===VOL===; /usr/local/bin/msx-volume-100.sh; echo vol_rc=\$?; grep -c msx-volume-100 /home/msx/.local/bin/start-openmsx.sh; echo ===FIN==="
sleep 4; capall 6

echo "--- Alt+F4 ---"
send "pgrep -cx openmsx"; sleep 2; capall 2
say "sendkey alt+f4"; sleep 8
shot "after-altf4" > "$OUT/after-altf4.txt"; cat "$OUT/after-altf4.txt"
send "echo ===PROC2===; pgrep -cx openmsx; echo ===FIN2==="
sleep 3; capall 4

if [ -s "$OUT/after-altf4.png" ] && is_msx "$OUT/after-altf4.png"; then
    echo "Alt+F4: pantalla MSX intacta"
else
    echo "Alt+F4: la pantalla cambio (revisar)"
fi

echo "=== serial (filtrado) ==="
tr -d '\r' < "$OUT/serial.txt" | grep -aE 'PROC|MOUNT|VOL|^/dev|^ROM$|^CAS$|^DSK$|^UTILES$|^msx@MSXCORE|^[0-9]+$|Filesystem|MSXMEDIA|FIN|login:' | tail -40
echo "=== fin $MODE ==="
