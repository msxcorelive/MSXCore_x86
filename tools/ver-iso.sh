#!/bin/bash
# Verifica la ISO generada sin necesidad de arrancarla. Falla (exit 1) si
# falta algun componente imprescindible para el kiosco.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/msxcore-live-x86.iso"
SQ="$ROOT/binary/live/filesystem.squashfs"

fail() { echo "ERROR: $*" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "===== TAMANO ====="
[ -f "$ISO" ] || fail "ISO no encontrada: $ISO"
ls -lh "$ISO"

echo "===== ESTRUCTURA RAIZ ====="
xorriso -indev "$ISO" -find / -maxdepth 1 2>/dev/null

echo "===== EL TORITO (BIOS + UEFI) ====="
xorriso -indev "$ISO" -report_el_torito plain 2>/dev/null | tee "$TMP/torito.txt"
grep -qi 'El Torito boot img' "$TMP/torito.txt" || fail "la ISO no tiene registro El Torito"

echo "===== COMPONENTES CLAVE EN EL SQUASHFS ====="
SQ_SRC="$SQ"
if [ ! -f "$SQ_SRC" ]; then
    # Sin arbol de compilacion local (p. ej. una ISO bajada de un Release):
    # se extrae el squashfs del propio ISO.
    xorriso -osirrox on -indev "$ISO" \
        -extract /live/filesystem.squashfs "$TMP/filesystem.squashfs" 2>/dev/null \
        || fail "no se pudo extraer /live/filesystem.squashfs del ISO"
    SQ_SRC="$TMP/filesystem.squashfs"
fi
unsquashfs -ll "$SQ_SRC" > "$TMP/sq.txt" 2>/dev/null || fail "no se pudo leer $SQ_SRC"
[ -s "$TMP/sq.txt" ] || fail "listado squashfs vacio"
MISSING=""
for f in opt/openMSX/bin/openmsx usr/local/bin/openmsx usr/bin/openbox usr/bin/Xorg \
         usr/bin/startx home/msx/.xinitrc usr/bin/fc-cache usr/local/bin/msx-sysbios; do
    if grep -qE "squashfs-root/${f}( ->.*)?$" "$TMP/sq.txt"; then
        echo "OK    $f"
    else
        echo "FALTA $f"
        MISSING="$MISSING $f"
    fi
done
# NTFS: el kernel no trae ntfs3.ko; el montaje depende de ntfs-3g (FUSE).
for re in '(usr/)?bin/ntfs-3g' '(usr/)?sbin/mount\.ntfs'; do
    if grep -qE "squashfs-root/${re}( ->.*)?$" "$TMP/sq.txt"; then
        echo "OK    $re"
    else
        echo "FALTA $re"
        MISSING="$MISSING $re"
    fi
done

echo "===== FIRMWARE LIBRE Y PERFILES DE MAQUINA ====="
for f in \
    home/msx/.openMSX/share/machines/MSX1_MSXCore.xml \
    home/msx/.openMSX/share/machines/MSX2_MSXCore.xml \
    home/msx/.openMSX/share/scripts/msx_menu.tcl \
    home/msx/.local/bin/start-openmsx.sh \
    home/msx/.openMSX/share/systemroms/zerobas-main-eu.rom \
    home/msx/.openMSX/share/systemroms/cbios_logo_msx1.rom \
    home/msx/.openMSX/share/systemroms/sub.rom \
    home/msx/.openMSX/share/systemroms/cbios_main_msx2_eu.rom \
    home/msx/.openMSX/share/systemroms/cbios_logo_msx2.rom \
    home/msx/.openMSX/share/systemroms/cbios_sub.rom \
    home/msx/.openMSX/share/licenses/README.txt \
    home/msx/.openMSX/share/licenses/zerobas-LICENSE.txt \
    home/msx/.openMSX/share/licenses/C-BIOS-README.txt \
    home/msx/msx-media/README.TXT \
    home/msx/msx-media/LEEME.TXT \
    home/msx/msx-media/SYSBIOS/README.TXT \
    home/msx/msx-media/SYSBIOS/RainBIOS-LICENSES.txt \
    home/msx/msx-media/SYSBIOS/machines/RainBIOS_MSX1.xml \
    home/msx/msx-media/SYSBIOS/systemroms/rainbios_msx1.rom; do
    if grep -qF "squashfs-root/$f" "$TMP/sq.txt"; then
        echo "OK    $f"
    else
        echo "FALTA $f"
        MISSING="$MISSING $f"
    fi
done
# SYSBIOS debe tener un unico README.txt (sin LEEME.txt duplicado)
if grep -qE "squashfs-root/home/msx/msx-media/SYSBIOS/LEEME.txt( ->.*)?$" "$TMP/sq.txt"; then
    echo "FALTA: SYSBIOS no debe tener LEEME.txt duplicado"
    MISSING="$MISSING sysbios-leeme"
else
    echo "OK    SYSBIOS sin LEEME.txt duplicado"
fi
# Esqueleto completo de MSXMEDIA
for d in ROM CAS DSK UTILES LOCALDISK \
         SYSBIOS/machines SYSBIOS/extensions SYSBIOS/systemroms; do
    if grep -qE "squashfs-root/home/msx/msx-media/${d}( ->.*)?$" "$TMP/sq.txt"; then
        echo "OK    home/msx/msx-media/${d}"
    else
        echo "FALTA home/msx/msx-media/${d}"
        MISSING="$MISSING msxmedia:$d"
    fi
done
# Sincronizacion de maquinas, extensiones y ROMs desde MSXMEDIA/SYSBIOS
if unsquashfs -cat "$SQ_SRC" usr/local/bin/msx-sysbios 2>/dev/null | grep -qF 'extensions' \
   && unsquashfs -cat "$SQ_SRC" usr/local/bin/msx-sysbios 2>/dev/null | grep -qF 'USB-MSXMEDIA' \
   && unsquashfs -cat "$SQ_SRC" home/msx/.openMSX/share/scripts/msx_menu.tcl 2>/dev/null | grep -qF 'More extensions' \
   && unsquashfs -cat "$SQ_SRC" home/msx/.local/bin/start-openmsx.sh 2>/dev/null | grep -qF '/usr/local/bin/msx-sysbios'; then
    echo "OK    msx-sysbios sincroniza maquinas y extensiones y el menu F8 las lista"
else
    echo "FALTA: sincronizacion de extensiones en msx-sysbios/msx_menu.tcl"
    MISSING="$MISSING sysbios-extensions"
fi
# Las ROMs propietarias del proyecto antiguo no deben estar en la imagen
for f in MSX.ROM MSX2.ROM MSX2EXT.ROM MSX2P.ROM MSX2PEXT.ROM DISK.ROM KANJI.ROM; do
    if grep -qF "squashfs-root/home/msx/.openMSX/share/systemroms/$f" "$TMP/sq.txt"; then
        echo "FALTA: ROM propietaria presente: $f"
        MISSING="$MISSING ROM-propietaria:$f"
    else
        echo "OK    sin ROM propietaria $f"
    fi
done
[ -z "$MISSING" ] || fail "faltan componentes en el squashfs:$MISSING"

echo "===== KERNEL E INITRD ====="
xorriso -indev "$ISO" -find /live -maxdepth 1 2>/dev/null | tee "$TMP/live.txt"
grep -q '686-pae' "$TMP/live.txt" || fail "no hay kernel 686-pae en /live"
grep -q 'initrd' "$TMP/live.txt" || fail "no hay initrd en /live"

echo "OK: ISO verificada"
