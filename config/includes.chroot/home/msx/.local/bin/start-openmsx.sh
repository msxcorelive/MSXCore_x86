#!/bin/bash
# Arranca openMSX: MSX2 (C-BIOS) por defecto, maquinas de SYSBIOS, menu F8
LOG="$HOME/openmsx.log"
exec >>"$LOG" 2>&1

say() {
    echo "$*"
    if [ -w /dev/ttyS0 ]; then echo "OPENMSX: $*" > /dev/ttyS0; fi
}

# Vuelca una salida linea a linea en la consola serie con un prefijo.
dump() {
    while IFS= read -r l; do say "$1$l"; done
}

# El sistema al 100% (los portatiles suenan muy bajo); openMSX sigue a 75%
/usr/local/bin/msx-volume-100.sh || true

MENU="$HOME/.openMSX/share/scripts/msx_menu.tcl"
MEDIA="$HOME/msx-media"
MACHINES="$HOME/.openMSX/share/machines"
SYSTEMROMS="$HOME/.openMSX/share/systemroms"

# Enlaza las maquinas y ROMs que el usuario haya dejado en MSXMEDIA/SYSBIOS
# para que openMSX las encuentre en .openMSX/share/machines y systemroms.
# Espera un poco a que udev monte MSXMEDIA.
setup_sysbios() {
    local n=0 f d name
    while [ ! -d "$MEDIA/SYSBIOS" ] && [ "$n" -lt 40 ]; do
        sleep 0.25
        n=$((n + 1))
    done
    if [ ! -d "$MEDIA/SYSBIOS" ]; then
        say "SYSBIOS no disponible (MSXMEDIA no montada)"
        return 0
    fi
    mkdir -p "$MACHINES" "$SYSTEMROMS"
    if [ -d "$MEDIA/SYSBIOS/machines" ]; then
        for f in "$MEDIA/SYSBIOS/machines"/*.xml; do
            [ -f "$f" ] || continue
            name=$(basename "$f")
            rm -f "$MACHINES/$name"
            ln -s "$f" "$MACHINES/$name" || true
        done
        for d in "$MEDIA/SYSBIOS/machines"/*/; do
            [ -d "$d" ] || continue
            name=$(basename "$d")
            rm -rf "$MACHINES/$name"
            ln -s "${d%/}" "$MACHINES/$name" || true
        done
    fi
    if [ -d "$MEDIA/SYSBIOS/systemroms" ]; then
        rm -f "$SYSTEMROMS/SYSBIOS"
        ln -s "$MEDIA/SYSBIOS/systemroms" "$SYSTEMROMS/SYSBIOS" || true
    fi
    say "SYSBIOS: maquinas y ROMs de MSXMEDIA enlazadas"
}
setup_sysbios

# openMSX normal. En una imagen de diagnostico (/etc/msx-debug, con gdb
# instalado) se arranca bajo gdb y la traza va a la consola serie: es la
# forma de ver por que se cae dentro de una VM sin acceso al log del home.
run_openmsx() {
    if [ -e /etc/msx-debug ] && command -v gdb >/dev/null 2>&1; then
        say "gdb: capturando la traza de openMSX"
        gdb -batch -nx -ex "set pagination off" -ex run \
            -ex "bt 30" -ex "info registers" -ex 'x/4i $pc' \
            --args openmsx "$@" 2>&1 | dump "GDB: "
        return 0
    fi
    openmsx "$@"
}

# Arranca en ventana y pasa a pantalla completa a los 5 s. Si se activa
# fullscreen antes de que la ventana/SDL este lista, la capa del MSX queda
# negra (comprobado en QEMU con llvmpipe); el cambio retardado equivale a F11.
launch() {
    local cmd="set fullscreen off; set pause_on_lost_focus off; set scanline 0; after realtime 5 {set fullscreen on}; source $MENU"
    if command -v glxinfo >/dev/null 2>&1 && glxinfo -B >/dev/null 2>&1; then
        run_openmsx -machine "$1" -command "$cmd"
    else
        LIBGL_ALWAYS_SOFTWARE=1 run_openmsx -machine "$1" -command "$cmd"
    fi
}

say "=== $(date '+%F %T') arrancando openMSX (DISPLAY=${DISPLAY:-?}) ==="
sleep 2
say "Maquina por defecto: MSX2 (C-BIOS MSX2 EU)"
launch MSX2_MSXCore
RC=$?
if [ "$RC" -ne 0 ]; then
    say "MSX2 no arranco (codigo $RC); usando C-BIOS del sistema"
    launch C-BIOS_MSX2_EU
    RC=$?
fi
if [ "$RC" -ne 0 ]; then
    say "ERROR: openMSX termino con codigo $RC; ultimas lineas del log:"
    tail -n 40 "$LOG" 2>/dev/null | dump "LOG: "
    dmesg 2>/dev/null | tail -n 20 | dump "DMESG: "
fi
say "openMSX termino con codigo $RC"
sleep 3
exit $RC
