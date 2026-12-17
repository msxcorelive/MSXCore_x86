#!/bin/bash
# Prueba de arranque para CI: arranca msxcore-live-x86.iso en QEMU (sin pantalla),
# espera a que el kiosco lance openMSX y falla si no llega o si openMSX muere.
#
# Uso: ./tools/ci-boot-test.sh [bios|uefi] [minutos_de_espera] [segundos_max_pantalla]
set -uo pipefail

MODE="${1:-bios}"
MAX_MIN="${2:-15}"
HOLD="${3:-120}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/msxcore-live-x86.iso"
BASE="${MSX_TEST_DIR:-$ROOT/.test}"
OUT="$BASE/ci-$MODE"

rm -rf "$OUT"
mkdir -p "$OUT"

[ -f "$ISO" ] || { echo "ERROR: falta $ISO" >&2; exit 1; }

PID=""

# Deja siempre limpia la VM, tambien si el script se corta o lo cancelan.
cleanup() {
    if [ -n "$PID" ] && kill -0 "$PID" 2>/dev/null; then
        kill "$PID" 2>/dev/null
        for _ in 1 2 3 4 5; do
            kill -0 "$PID" 2>/dev/null || break
            sleep 1
        done
        kill -9 "$PID" 2>/dev/null
    fi
}
trap cleanup EXIT INT TERM

# Comprueba que la captura no es una pantalla en negro: exige variedad de
# colores y algun pixel claro (la pantalla del MSX es azul con texto).
screen_has_content() {
    [ -s "$1" ] || return 1
    python3 - "$1" <<'PY'
import sys
with open(sys.argv[1], "rb") as f:
    if f.readline().strip() != b"P6":
        sys.exit(1)
    w, h = map(int, f.readline().split())
    f.readline()  # maxval
    data = f.read()
if w <= 0 or h <= 0:
    sys.exit(1)
step = max(1, (w * h) // 20000) * 3
colors = {data[i:i + 3] for i in range(0, len(data) - 3, step)}
blue = sum(1 for c in colors if c[2] > c[0] + 60 and c[2] > c[1] + 60)
bright = max((sum(c) for c in colors), default=0)
# Pantalla del MSX: fondo azul y texto claro. En negro: 1 solo color.
sys.exit(0 if len(colors) >= 16 and bright > 200 and blue >= 10 else 1)
PY
}

FW=()
if [ "$MODE" = "uefi" ]; then
    CODE=""
    VARS=""
    for d in /usr/share/OVMF /usr/share/ovmf; do
        for c in OVMF32_CODE_4M.fd OVMF32_CODE_2M.fd; do
            v="${c/CODE/VARS}"
            if [ -f "$d/$c" ] && [ -f "$d/$v" ]; then
                CODE="$d/$c"
                VARS="$d/$v"
                break 2
            fi
        done
    done
    [ -n "$CODE" ] || { echo "ERROR: falta el firmware UEFI IA32 (instala ovmf-ia32)" >&2; exit 1; }
    cp -f "$VARS" "$OUT/OVMF_VARS.fd"
    FW=(-drive if=pflash,format=raw,readonly=on,file="$CODE" \
        -drive if=pflash,format=raw,file="$OUT/OVMF_VARS.fd")
fi

# CPU de la prueba: 32 bits de la epoca (SSE4.1, sin AVX2). Con "-cpu max"
# llvmpipe elige sus rutas AVX2 y QEMU emula mal vpgatherdd, que acaba en un
# SIGSEGV dentro de swrast_dri.so que el hardware real no reproduce.
CPU="${QEMU_CPU:-core2duo}"

# Una sola VM a la vez: si quedo un QEMU de una prueba anterior (script
# cancelado, timeout...), se detiene antes de arrancar. Dos QEMU compartiendo
# 2 vCPU hacen que el arranque tarde el doble y la medicion no vale.
STALE="$(pgrep -af 'qemu-system-i386' 2>/dev/null | grep -F -- "$ROOT" || true)"
if [ -n "$STALE" ]; then
    echo "AVISO: se detiene QEMU de una prueba anterior:" >&2
    echo "$STALE" >&2
    echo "$STALE" | awk '{print $1}' | xargs -r kill 2>/dev/null || true
    sleep 2
    STALE="$(pgrep -af 'qemu-system-i386' 2>/dev/null | grep -F -- "$ROOT" || true)"
    if [ -n "$STALE" ]; then
        echo "$STALE" | awk '{print $1}' | xargs -r kill -9 2>/dev/null || true
        sleep 1
    fi
fi

qemu-system-i386 -m 2048 -smp 2 -accel tcg,thread=multi -cpu "$CPU" "${FW[@]}" \
    -cdrom "$ISO" -boot d -vga std -display none \
    -monitor unix:"$OUT/monitor.sock",server,nowait \
    -serial file:"$OUT/serial.log" \
    -net none -no-reboot -daemonize -pidfile "$OUT/qemu.pid" \
    || { echo "ERROR: QEMU no arranco" >&2; exit 1; }

PID="$(cat "$OUT/qemu.pid")"
echo "QEMU PID $PID; esperando a que el kiosco lance openMSX (max ${MAX_MIN} min)..."

RESULT=1
for _ in $(seq 1 $((MAX_MIN * 6))); do
    sleep 10
    if grep -qa 'OPENMSX: ===' "$OUT/serial.log" 2>/dev/null; then
        RESULT=0
        break
    fi
    if ! kill -0 "$PID" 2>/dev/null; then
        echo "AVISO: la VM termino antes de arrancar openMSX"
        break
    fi
done

screendump() {
    rm -f "$OUT/final.ppm"
    echo "screendump $OUT/final.ppm" | socat - UNIX-CONNECT:"$OUT/monitor.sock" >/dev/null 2>&1 || true
    sleep 1
}

# Solo debe quedar la VM de esta prueba; si hay mas, compiten por la CPU.
if [ "$RESULT" -eq 0 ]; then
    RUNNING="$(pgrep -af 'qemu-system-i386' 2>/dev/null | grep -Fc -- "$ROOT" || true)"
    if [ "$RUNNING" -ne 1 ]; then
        echo "ERROR: hay $RUNNING instancias de QEMU de esta prueba (debe haber 1)" >&2
        RESULT=1
    fi
fi

# openMSX tarda unos segundos (mas bajo TCG) en abrir la ventana y pintar; la
# captura hecha nada mas arrancar sale en negro. Se espera hasta HOLD segundos
# a que la pantalla muestre la imagen del MSX.
if [ "$RESULT" -eq 0 ]; then
    echo "openMSX arrancado; esperando imagen en pantalla (max ${HOLD} s)..."
    RENDERED=0
    for i in $(seq 1 $((HOLD / 5))); do
        sleep 5
        if grep -qa 'openMSX termino con codigo' "$OUT/serial.log" 2>/dev/null; then
            echo "ERROR: openMSX arranco pero termino con error" >&2
            RESULT=1
            break
        fi
        screendump
        if screen_has_content "$OUT/final.ppm"; then
            RENDERED=$((i * 5))
            echo "pantalla con imagen tras ${RENDERED} s"
            break
        fi
    done
    if [ "$RESULT" -eq 0 ] && [ "$RENDERED" -eq 0 ]; then
        echo "ERROR: openMSX corre pero la pantalla sigue en negro tras ${HOLD} s" >&2
        RESULT=1
    fi
fi

screendump
if [ -f "$OUT/final.ppm" ]; then
    convert "$OUT/final.ppm" "$OUT/final.png" 2>/dev/null || true
    rm -f "$OUT/final.ppm"
fi

echo "--- lineas KIOSK/OPENMSX del log serie ---"
grep -aE 'KIOSK|OPENMSX' "$OUT/serial.log" 2>/dev/null | tail -n 20
echo "--- ultimas lineas del log serie ---"
tail -n 30 "$OUT/serial.log" 2>/dev/null

if [ "$RESULT" -eq 0 ]; then
    echo "OK: el kiosco arranco openMSX"
else
    echo "ERROR: openMSX no llego a arrancar" >&2
fi
exit "$RESULT"
