#!/bin/bash
# Banco de pruebas con OCR: arranca la ISO de 32 bits en QEMU (bios|uefi) y
# lee la pantalla. UEFI usa el firmware IA32 (OVMF32) si esta instalado.
set -uo pipefail

MODE="${1:-bios}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/msxcore-live-x86.iso"
# En WSL con el repo en /mnt/c, los sockets UNIX no funcionan en DrvFs: se
# puede mover la salida a ext4 con MSX_TEST_DIR=/ruta/en/linux.
BASE="${MSX_TEST_DIR:-$ROOT/.test}"
OUT="$BASE/$MODE"

if [ "$MODE" = "stop" ]; then
    for d in "$BASE/bios" "$BASE/uefi"; do
        [ -f "$d/qemu.pid" ] && kill "$(cat "$d/qemu.pid")" 2>/dev/null
        rm -f "$d/qemu.pid"
    done
    echo "VMs detenidas"
    exit 0
fi

mkdir -p "$OUT"
rm -f "$OUT"/shot-*.ppm "$OUT"/shot-*.png "$OUT"/monitor.sock "$OUT/qemu.pid" "$OUT/serial.log" "$OUT/ocr.txt"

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

# CPU de la prueba: un 32 bits de la epoca (SSE4.1, sin AVX/AVX2). Con
# "-cpu max" llvmpipe elige sus rutas AVX2 y QEMU emula mal vpgatherdd, que
# provoca un SIGSEGV dentro de swrast_dri.so que el hardware real no tiene.
CPU="${QEMU_CPU:-core2duo}"

qemu-system-i386 -m 2048 -smp 2 -accel tcg,thread=multi -cpu "$CPU" $FW \
    -cdrom "$ISO" -boot d -vga std -display none \
    -monitor unix:"$OUT/monitor.sock",server,nowait \
    -serial file:"$OUT/serial.log" \
    -net none -no-reboot -daemonize -pidfile "$OUT/qemu.pid"

sleep 2
[ -f "$OUT/qemu.pid" ] || { echo "ERROR: QEMU no arranco"; exit 1; }
echo "QEMU $MODE PID $(cat "$OUT/qemu.pid")"

for i in $(seq 1 18); do
    sleep 10
    echo "screendump $OUT/shot-$i.ppm" | socat - UNIX-CONNECT:"$OUT/monitor.sock" >/dev/null 2>&1
    if [ -s "$OUT/shot-$i.ppm" ]; then
        convert "$OUT/shot-$i.ppm" -resize 1200x "$OUT/shot-$i.png" 2>/dev/null
        rm -f "$OUT/shot-$i.ppm"
        TXT=$(tesseract "$OUT/shot-$i.png" stdout 2>/dev/null | tr -s '\n ' ' ' | cut -c1-200)
        echo "[$i] $(date +%H:%M:%S) $TXT" >> "$OUT/ocr.txt"
        echo "[$i] $TXT"
    fi
    kill -0 "$(cat "$OUT/qemu.pid")" 2>/dev/null || { echo "VM termino en captura $i"; break; }
done
echo "--- fin prueba $MODE ---"
