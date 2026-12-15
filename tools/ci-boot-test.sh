#!/bin/bash
# Prueba de arranque para CI: arranca msxcore-live.iso en QEMU (sin pantalla),
# espera a que el kiosco lance openMSX y falla si no llega o si openMSX muere.
#
# Uso: ./tools/ci-boot-test.sh [bios|uefi] [minutos_de_espera] [segundos_extra]
set -uo pipefail

MODE="${1:-bios}"
MAX_MIN="${2:-15}"
HOLD="${3:-30}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/msxcore-live.iso"
OUT="$ROOT/.test/ci-$MODE"

rm -rf "$OUT"
mkdir -p "$OUT"

[ -f "$ISO" ] || { echo "ERROR: falta $ISO" >&2; exit 1; }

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

echo "screendump $OUT/final.ppm" | socat - UNIX-CONNECT:"$OUT/monitor.sock" >/dev/null 2>&1 || true
sleep 2
if [ -f "$OUT/final.ppm" ]; then
    convert "$OUT/final.ppm" "$OUT/final.png" 2>/dev/null || true
    rm -f "$OUT/final.ppm"
fi

# Si openMSX arranco, darle tiempo y comprobar que no se cae
if [ "$RESULT" -eq 0 ]; then
    sleep "$HOLD"
    if grep -qa 'openMSX termino con codigo' "$OUT/serial.log" 2>/dev/null; then
        echo "ERROR: openMSX arranco pero termino con error" >&2
        RESULT=1
    fi
fi

kill "$PID" 2>/dev/null
sleep 2
kill -9 "$PID" 2>/dev/null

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
