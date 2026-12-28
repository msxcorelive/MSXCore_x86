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

echo "===== APT, SYNAPTIC Y RED (NetworkManager) ====="
for f in \
    usr/bin/apt usr/bin/apt-get \
    usr/sbin/synaptic usr/bin/synaptic-pkexec \
    usr/share/applications/synaptic.desktop \
    usr/bin/nmcli usr/bin/nmtui \
    usr/bin/nm-applet usr/bin/nm-connection-editor \
    usr/share/applications/nm-connection-editor.desktop \
    usr/bin/lxpolkit \
    usr/local/bin/msx-synaptic usr/local/bin/msx-network-connections \
    home/msx/.config/openbox/menu.xml \
    etc/network/interfaces; do
    if grep -qE "squashfs-root/${f}( ->.*)?$" "$TMP/sq.txt"; then
        echo "OK    $f"
    else
        echo "FALTA $f"
        MISSING="$MISSING $f"
    fi
done
unsquashfs -cat "$SQ_SRC" var/lib/dpkg/status > "$TMP/dpkg-status" 2>/dev/null || true
for p in synaptic network-manager network-manager-gnome wpasupplicant rfkill pkexec polkitd lxpolkit; do
    if grep -q "^Package: $p\$" "$TMP/dpkg-status"; then
        echo "OK    paquete instalado: $p"
    else
        echo "FALTA paquete: $p"
        MISSING="$MISSING paquete:$p"
    fi
done
# NetworkManager arranca al inicio y apt usa los mirrors de Debian
if grep -qE "squashfs-root/etc/systemd/system/multi-user.target.wants/NetworkManager.service( ->.*)?$" "$TMP/sq.txt"; then
    echo "OK    NetworkManager.service habilitado"
else
    echo "FALTA NetworkManager.service habilitado"
    MISSING="$MISSING networkmanager-enabled"
fi
if unsquashfs -cat "$SQ_SRC" etc/network/interfaces 2>/dev/null | grep -qF 'iface lo inet loopback' \
   && ! unsquashfs -cat "$SQ_SRC" etc/network/interfaces 2>/dev/null | grep -qE '^iface (eth|wlan|en|wl)'; then
    echo "OK    red gestionada por NetworkManager (interfaces solo loopback)"
else
    echo "FALTA: /etc/network/interfaces no deja la red a NetworkManager"
    MISSING="$MISSING network-interfaces"
fi
if unsquashfs -cat "$SQ_SRC" etc/apt/sources.list 2>/dev/null | grep -q '^deb http'; then
    echo "OK    /etc/apt/sources.list con mirrors Debian"
else
    echo "FALTA: /etc/apt/sources.list sin mirrors Debian"
    MISSING="$MISSING apt-sources"
fi
if unsquashfs -cat "$SQ_SRC" home/msx/.config/openbox/menu.xml 2>/dev/null | grep -qF '/usr/local/bin/msx-synaptic' \
   && unsquashfs -cat "$SQ_SRC" home/msx/.config/openbox/menu.xml 2>/dev/null | grep -qF '/usr/local/bin/msx-network-connections'; then
    echo "OK    menu de Openbox con Synaptic y Network Connections"
else
    echo "FALTA: menu de Openbox sin Synaptic/Network Connections"
    MISSING="$MISSING openbox-menu"
fi
if unsquashfs -cat "$SQ_SRC" usr/local/bin/msx-synaptic 2>/dev/null | grep -qF '/usr/sbin/synaptic' \
   && unsquashfs -cat "$SQ_SRC" usr/local/bin/msx-network-connections 2>/dev/null | grep -qF '/usr/bin/nm-connection-editor'; then
    echo "OK    lanzadores graficos de Synaptic y Network Connections"
else
    echo "FALTA: lanzadores graficos de Synaptic/Network Connections"
    MISSING="$MISSING lanzadores-graficos"
fi
if grep -qE "squashfs-root/(etc/xdg/autostart/lxpolkit\.desktop|home/msx/\.config/autostart/lxpolkit\.desktop)( ->.*)?$" "$TMP/sq.txt" \
   || unsquashfs -cat "$SQ_SRC" home/msx/.config/openbox/autostart 2>/dev/null | grep -qF 'lxpolkit'; then
    echo "FALTA: autostart de lxpolkit provoca el aviso 'No session for pid'"
    MISSING="$MISSING lxpolkit-autostart"
else
    echo "OK    lxpolkit instalado pero sin autostart (ni XDG, ni openbox)"
fi

echo "===== GESTOR WEB (MSXMEDIA) ====="
for f in \
    usr/local/bin/msxweb.py \
    etc/systemd/system/msxweb.service \
    usr/share/icons/hicolor/32x32/apps/msxcore-live.png; do
    if grep -qE "squashfs-root/${f}( ->.*)?$" "$TMP/sq.txt"; then
        echo "OK    $f"
    else
        echo "FALTA $f"
        MISSING="$MISSING $f"
    fi
done
for p in python3-flask python3-waitress avahi-daemon libnss-mdns; do
    if grep -q "^Package: $p\$" "$TMP/dpkg-status"; then
        echo "OK    paquete instalado: $p"
    else
        echo "FALTA paquete: $p"
        MISSING="$MISSING paquete:$p"
    fi
done
if grep -qE "squashfs-root/etc/systemd/system/multi-user.target.wants/msxweb.service( ->.*)?$" "$TMP/sq.txt"; then
    echo "OK    msxweb.service habilitado"
else
    echo "FALTA msxweb.service habilitado"
    MISSING="$MISSING msxweb-enabled"
fi
if grep -qE "squashfs-root/etc/systemd/system/multi-user.target.wants/avahi-daemon.service( ->.*)?$" "$TMP/sq.txt"; then
    echo "OK    avahi-daemon.service habilitado"
else
    echo "FALTA avahi-daemon.service habilitado"
    MISSING="$MISSING avahi-enabled"
fi
if unsquashfs -cat "$SQ_SRC" etc/systemd/system/msxweb.service 2>/dev/null | grep -qF 'MSXWEB_ROOT=/home/msx/msx-media' \
   && unsquashfs -cat "$SQ_SRC" etc/systemd/system/msxweb.service 2>/dev/null | grep -qF 'MSXWEB_PORT=80' \
   && unsquashfs -cat "$SQ_SRC" usr/local/bin/msxweb.py 2>/dev/null | grep -qF 'from waitress import serve'; then
    echo "OK    msxweb sirve /home/msx/msx-media en el puerto 80"
else
    echo "FALTA: configuracion del gestor web de MSXMEDIA"
    MISSING="$MISSING msxweb-config"
fi
if unsquashfs -cat "$SQ_SRC" usr/local/bin/msxweb.py 2>/dev/null \
   | python3 -c 'import sys; compile(sys.stdin.buffer.read().decode("utf-8"), "msxweb.py", "exec")' 2>/dev/null; then
    echo "OK    msxweb.py compila con python3"
else
    echo "FALTA: msxweb.py no compila con python3"
    MISSING="$MISSING msxweb-syntax"
fi

echo "===== FIRMWARE LIBRE Y PERFILES DE MAQUINA ====="
for f in \
    home/msx/.openMSX/share/machines/C-BIOS_MSX1.xml \
    home/msx/.openMSX/share/machines/C-BIOS_MSX2.xml \
    home/msx/.openMSX/share/machines/C-BIOS_MSX2+.xml \
    home/msx/.openMSX/share/machines/C-BIOS_MSXturboR.xml \
    home/msx/.openMSX/share/extensions/C-BIOS_Disk.xml \
    home/msx/.openMSX/share/extensions/C-BIOS_Disk_2drives.xml \
    home/msx/.openMSX/share/extensions/C-BIOS_MSX-DOS2.xml \
    home/msx/.openMSX/share/extensions/C-BIOS_MSX-MUSIC.xml \
    home/msx/.openMSX/share/scripts/msx_menu.tcl \
    home/msx/.local/bin/start-openmsx.sh \
    home/msx/.openMSX/share/systemroms/cbios_main_msx1.rom \
    home/msx/.openMSX/share/systemroms/cbios_logo_msx1.rom \
    home/msx/.openMSX/share/systemroms/cbios_main_msx2.rom \
    home/msx/.openMSX/share/systemroms/cbios_logo_msx2.rom \
    home/msx/.openMSX/share/systemroms/cbios_sub_msx2.rom \
    home/msx/.openMSX/share/systemroms/cbios_main_msx2+.rom \
    home/msx/.openMSX/share/systemroms/cbios_logo_msx2+.rom \
    home/msx/.openMSX/share/systemroms/cbios_sub_msx2+.rom \
    home/msx/.openMSX/share/systemroms/cbios_kanji_driver.rom \
    home/msx/.openMSX/share/systemroms/cbios_music.rom \
    home/msx/.openMSX/share/systemroms/cbios_kanji.rom \
    home/msx/.openMSX/share/systemroms/cbios_msxtr.rom \
    home/msx/.openMSX/share/systemroms/cbios_music_msxtr.rom \
    home/msx/.openMSX/share/systemroms/cbios_dos2.rom \
    home/msx/.openMSX/share/systemroms/cbios_disk.rom \
    home/msx/.openMSX/share/systemroms/cbios_music_cart_64k.rom \
    home/msx/.openMSX/share/licenses/README.txt \
    home/msx/.openMSX/share/licenses/C-BIOS-README.txt \
    home/msx/.openMSX/share/licenses/C-BIOS-KANJI-LICENSE.txt \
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
# Los perfiles, ROMs y licencias antiguos no deben estar en la imagen
for f in \
    home/msx/.openMSX/share/machines/MSX1_MSXCore.xml \
    home/msx/.openMSX/share/machines/MSX2_MSXCore.xml \
    home/msx/.openMSX/share/systemroms/cbios_main_msx2_eu.rom \
    home/msx/.openMSX/share/systemroms/cbios_sub.rom \
    home/msx/.openMSX/share/systemroms/sub.rom \
    home/msx/.openMSX/share/systemroms/zerobas-main-eu.rom \
    home/msx/.openMSX/share/licenses/zerobas-LICENSE.txt \
    home/msx/.openMSX/share/licenses/zerobas-LICENSE-C-BIOS.txt \
    home/msx/.openMSX/share/licenses/zerobas-README.txt; do
    if grep -qF "squashfs-root/$f" "$TMP/sq.txt"; then
        echo "FALTA: no deberia existir $f"
        MISSING="$MISSING no-debe-existir:$f"
    else
        echo "OK    sin $f"
    fi
done

echo "===== INSTALADOR DESDE MENU DE ARRANQUE ====="
for f in \
    usr/local/bin/msx-installer \
    etc/systemd/system/msx-installer.service \
    etc/systemd/system/msx-kiosk.service \
    usr/share/msxcore/msxmedia/README.TXT \
    usr/share/msxcore/msxmedia/LEEME.TXT \
    usr/share/msxcore/msxmedia/SYSBIOS/README.TXT \
    usr/share/msxcore/msxmedia/SYSBIOS/machines/RainBIOS_MSX1.xml \
    usr/share/msxcore/msxmedia/SYSBIOS/systemroms/rainbios_msx1.rom; do
    if grep -qF "squashfs-root/$f" "$TMP/sq.txt"; then
        echo "OK    $f"
    else
        echo "FALTA $f"
        MISSING="$MISSING $f"
    fi
done
for d in ROM CAS DSK UTILES LOCALDISK SYSBIOS/extensions; do
    if grep -qE "squashfs-root/usr/share/msxcore/msxmedia/${d}( ->.*)?$" "$TMP/sq.txt"; then
        echo "OK    esqueleto usr/share/msxcore/msxmedia/${d}"
    else
        echo "FALTA esqueleto usr/share/msxcore/msxmedia/${d}"
        MISSING="$MISSING skel:$d"
    fi
done
if grep -q "^Package: dosfstools\$" "$TMP/dpkg-status"; then
    echo "OK    paquete instalado: dosfstools"
else
    echo "FALTA paquete: dosfstools"
    MISSING="$MISSING paquete:dosfstools"
fi
if grep -qE "squashfs-root/etc/systemd/system/multi-user.target.wants/msx-installer.service( ->.*)?$" "$TMP/sq.txt"; then
    echo "OK    msx-installer.service habilitado (solo actua con msx.installer=1)"
else
    echo "FALTA msx-installer.service habilitado"
    MISSING="$MISSING msx-installer-enabled"
fi
if unsquashfs -cat "$SQ_SRC" etc/systemd/system/msx-kiosk.service 2>/dev/null | grep -qF 'ConditionKernelCommandLine=!msx.installer=1' \
   && unsquashfs -cat "$SQ_SRC" etc/systemd/system/msx-installer.service 2>/dev/null | grep -qF 'ConditionKernelCommandLine=msx.installer=1'; then
    echo "OK    kiosco e instalador se excluyen segun msx.installer=1"
else
    echo "FALTA: condiciones systemd del instalador/kiosco"
    MISSING="$MISSING installer-conditions"
fi
xorriso -osirrox on -indev "$ISO" -extract /boot/grub/grub.cfg "$TMP/grub.cfg" >/dev/null 2>&1 || true
xorriso -osirrox on -indev "$ISO" -extract /isolinux/live.cfg "$TMP/live.cfg" >/dev/null 2>&1 || true
if grep -qF 'msx.installer=1' "$TMP/grub.cfg" 2>/dev/null \
   && grep -qF 'Install MSXCore' "$TMP/grub.cfg" 2>/dev/null; then
    echo "OK    entrada de instalador en el menu GRUB (en ingles)"
else
    echo "FALTA: entrada de instalador en el menu GRUB"
    MISSING="$MISSING grub-installer"
fi
if grep -qF 'msx.installer=1' "$TMP/live.cfg" 2>/dev/null \
   && grep -qF 'Install MSXCore' "$TMP/live.cfg" 2>/dev/null; then
    echo "OK    entrada de instalador en el menu syslinux (BIOS, en ingles)"
else
    echo "FALTA: entrada de instalador en el menu syslinux"
    MISSING="$MISSING syslinux-installer"
fi
unsquashfs -cat "$SQ_SRC" usr/local/bin/msx-installer > "$TMP/msx-installer" 2>/dev/null || true
if bash -n "$TMP/msx-installer" 2>/dev/null && grep -qF 'mkfs.vfat' "$TMP/msx-installer" \
   && grep -qF 'BORRAR TODO' "$TMP/msx-installer" \
   && grep -qF 'ERASE ALL' "$TMP/msx-installer" \
   && grep -qF 'choose_language' "$TMP/msx-installer"; then
    echo "OK    msx-installer valido (dd, mkfs.vfat, ingles/espanol)"
else
    echo "FALTA: msx-installer invalido o incompleto"
    MISSING="$MISSING installer-script"
fi
if unsquashfs -cat "$SQ_SRC" etc/udev/rules.d/99-usb-automount.rules 2>/dev/null \
   | grep -qF 'ENV{DEVTYPE}=="partition", ENV{ID_FS_LABEL}=="MSXMEDIA"'; then
    echo "OK    MSXMEDIA se automonta tambien desde disco interno"
else
    echo "FALTA: regla udev de MSXMEDIA limitada a USB"
    MISSING="$MISSING msxmedia-internal-mount"
fi
[ -z "$MISSING" ] || fail "faltan componentes en el squashfs:$MISSING"

echo "===== KERNEL E INITRD ====="
xorriso -indev "$ISO" -find /live -maxdepth 1 2>/dev/null | tee "$TMP/live.txt"
grep -q '686-pae' "$TMP/live.txt" || fail "no hay kernel 686-pae en /live"
grep -q 'initrd' "$TMP/live.txt" || fail "no hay initrd en /live"

echo "OK: ISO verificada"
