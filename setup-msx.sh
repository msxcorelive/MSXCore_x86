#!/bin/bash
# Genera el proyecto live-build "MSXCore Live x86" (idempotente)
# Base: Debian 12 (bookworm) i386 + openMSX 19.1 compilado desde fuente.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

PROJ="$(cd "$(dirname "$0")" && pwd)"

# apt-cacher-ng en 127.0.0.1:3142 es opcional: si no esta escuchando (CI,
# contenedor, otra maquina) se usan los mirrors directos de Debian.
if (exec 3<>/dev/tcp/127.0.0.1/3142) 2>/dev/null; then
    DEBIAN_MIRROR="http://127.0.0.1:3142/deb.debian.org/debian"
    APT_PROXY='Acquire::http::Proxy "http://127.0.0.1:3142";
Acquire::https::Proxy "http://127.0.0.1:3142";'
else
    DEBIAN_MIRROR="http://deb.debian.org/debian"
    APT_PROXY=""
fi

echo "[1/6] Dependencias de compilacion..."
apt-get update -qq
# live-build se instala aparte desde Debian (paquete 1:20250505+deb13u1):
# el de Ubuntu no soporta UEFI. Sirve igual para generar una imagen bookworm.
# grub-efi-ia32-bin es el cargador UEFI de 32 bits (el de 64 bits no vale).
apt-get install -y -qq --no-install-recommends \
  debootstrap xorriso squashfs-tools isolinux syslinux-common syslinux-utils \
  mtools dosfstools grub-pc-bin grub-efi-ia32-bin librsvg2-bin \
  qemu-system-x86 socat imagemagick \
  debian-archive-keyring ca-certificates

# El live-build de Ubuntu no soporta UEFI: usar el de Debian 13
if ! lb --version 2>/dev/null | grep -q deb13; then
    echo "Instalando live-build de Debian 13..."
    systemctl enable --now apt-cacher-ng 2>/dev/null || true
    curl -fsSL -o /tmp/live-build.deb \
      "$DEBIAN_MIRROR/pool/main/l/live-build/live-build_20250505+deb13u1_all.deb"
    apt-get remove -y -qq live-build 2>/dev/null || true
    dpkg -i /tmp/live-build.deb
fi

echo "[2/6] Estructura del proyecto..."
mkdir -p "$PROJ"/config/package-lists
mkdir -p "$PROJ"/config/apt

# apt del build a traves de apt-cacher-ng cuando esta disponible. live-build
# copia este fichero al chroot y lo elimina antes de empaquetar, asi que la
# imagen final conserva los mirrors reales. Evita descargar dos veces los
# mismos .deb e indices.
cat > "$PROJ"/config/apt/apt.conf <<EOF
${APT_PROXY}
Acquire::Languages "none";
Acquire::Retries "5";
Acquire::http::Timeout "30";
EOF
mkdir -p "$PROJ"/config/includes.chroot/etc/systemd/system/getty@tty1.service.d
mkdir -p "$PROJ"/config/includes.chroot/etc/X11
mkdir -p "$PROJ"/config/includes.chroot/etc/default
mkdir -p "$PROJ"/config/includes.chroot/etc/network
mkdir -p "$PROJ"/config/includes.chroot/home/msx/.config/openbox
mkdir -p "$PROJ"/config/includes.chroot/home/msx/.local/bin
mkdir -p "$PROJ"/config/hooks/live
mkdir -p "$PROJ"/config/includes.chroot/usr/local/bin
rm -rf "$PROJ"/config/includes.chroot/etc/systemd/system/getty@tty1.service.d

echo "[3/6] Lista de paquetes..."
# Nombres de paquete de bookworm (sin los sufijos t64 de trixie). Los
# microcodigos de CPU son de amd64: en i386 solo tiene sentido intel-microcode.
cat > "$PROJ"/config/package-lists/msx.list.chroot <<'EOF'
systemd-sysv
udev
dbus
console-setup
keyboard-configuration
locales
ca-certificates
sudo
usbutils
ntfs-3g
dosfstools
alsa-utils
pciutils
libusb-1.0-0
# Red (NetworkManager) y gestor grafico de paquetes (apt/Synaptic)
network-manager
network-manager-gnome
wpasupplicant
rfkill
pkexec
polkitd
# lxpolkit es proveedor de polkit-1-auth-agent que exige network-manager-applet;
# el hook 0100 borra su autostart XDG para evitar el error "No session for pid".
lxpolkit
synaptic
# Gestor web de MSXMEDIA (Flask + Waitress) y resolucion mDNS (msxcore.local)
avahi-daemon
libnss-mdns
python3-flask
python3-waitress
xserver-xorg-core
xserver-xorg-legacy
xserver-xorg-input-libinput
xserver-xorg-video-intel
xserver-xorg-video-ati
xserver-xorg-video-nouveau
xserver-xorg-video-vesa
xserver-xorg-video-fbdev
libgl1-mesa-dri
mesa-utils
xinit
xauth
x11-xserver-utils
openbox
python3-xdg
unclutter
fonts-dejavu-core
cbios
libasound2
alsa-ucm-conf
alsa-topology-conf
libgl1
libglew2.2
libogg0
libpng16-16
libsdl2-2.0-0
libsdl2-ttf-2.0-0
libtcl8.6
libtheora0
libvorbis0a
firmware-linux
firmware-sof-signed
firmware-amd-graphics
firmware-iwlwifi
firmware-atheros
firmware-brcm80211
firmware-realtek
firmware-misc-nonfree
intel-microcode
EOF

echo "[4/6] Configuracion del sistema (includes)..."
# Autoarranque: 5 s en el menu syslinux (BIOS) y en GRUB (UEFI)
mkdir -p "$PROJ"/config/bootloaders/isolinux "$PROJ"/config/bootloaders/grub-pc
printf 'include menu.cfg\ndefault menu.c32\nprompt 0\ntimeout 50\n' \
    > "$PROJ"/config/bootloaders/isolinux/isolinux.cfg
cat > "$PROJ"/config/bootloaders/grub-pc/config.cfg <<'EOF'
set timeout=5
set default=0

# Menu de texto tradicional de GRUB: sin tema, fondo ni pitido
terminal_output console
EOF

# Menu de texto de syslinux (BIOS), sin splash grafico
mkdir -p "$PROJ"/config/includes.binary/isolinux
cp /usr/lib/syslinux/modules/bios/menu.c32 \
   "$PROJ"/config/includes.binary/isolinux/menu.c32

cat > "$PROJ"/config/includes.chroot/usr/local/bin/msx-kiosk-start <<'WRAP'
#!/bin/sh
# Lanza la sesion grafica del kiosco y registra la salida en la consola serie
LOG=/dev/ttyS0
[ -w "$LOG" ] || LOG=/dev/null
exec >>"$LOG" 2>&1
echo "KIOSK: iniciando startx $(date '+%F %T')"
exec /usr/bin/startx /usr/bin/openbox-session -- :0 vt1 -keeptty -nolisten tcp
WRAP
chmod +x "$PROJ"/config/includes.chroot/usr/local/bin/msx-kiosk-start

cat > "$PROJ"/config/includes.chroot/etc/systemd/system/msx-kiosk.service <<'EOF'
[Unit]
Description=MSX kiosk (Xorg + openbox + openMSX)
ConditionKernelCommandLine=!msx.installer=1
After=systemd-user-sessions.service systemd-logind.service
Conflicts=getty@tty1.service
Before=getty@tty1.service

[Service]
Type=simple
User=msx
Environment=HOME=/home/msx
Environment=XDG_SESSION_TYPE=x11
WorkingDirectory=/home/msx
ExecStart=/usr/local/bin/msx-kiosk-start
StandardInput=tty
TTYPath=/dev/tty1
TTYReset=yes
TTYVHangup=yes
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

cat > "$PROJ"/config/includes.chroot/etc/systemd/system/msx-installer.service <<'EOF'
[Unit]
Description=MSXCore installer wizard (text mode, tty1)
ConditionKernelCommandLine=msx.installer=1
After=local-fs.target
Conflicts=getty@tty1.service

[Service]
Type=simple
Environment=TERM=linux
Environment=MSX_INSTALLER_SERVICE=1
ExecStart=/usr/local/bin/msx-installer
StandardInput=tty
StandardOutput=tty
StandardError=tty
TTYPath=/dev/tty1
TTYReset=yes
TTYVHangup=yes
Restart=no

[Install]
WantedBy=multi-user.target
EOF

cat > "$PROJ"/config/includes.chroot/etc/default/keyboard <<'EOF'
XKBMODEL="pc105"
XKBLAYOUT="us"
XKBVARIANT="intl"
XKBOPTIONS=""
BACKSPACE="guess"
EOF

# Misma distribucion para Xorg. Sin este fichero X usaria el layout por
# defecto (us simple); con el, Xorg y la consola coinciden en "English (US,
# intl., with dead keys)".
mkdir -p "$PROJ"/config/includes.chroot/etc/X11/xorg.conf.d
cat > "$PROJ"/config/includes.chroot/etc/X11/xorg.conf.d/00-keyboard.conf <<'EOF'
Section "InputClass"
    Identifier "system-keyboard"
    MatchIsKeyboard "on"
    Option "XkbModel" "pc105"
    Option "XkbLayout" "us"
    Option "XkbVariant" "intl"
    Option "XkbOptions" ""
EndSection
EOF

cat > "$PROJ"/config/includes.chroot/etc/default/locale <<'EOF'
LANG=es_ES.UTF-8
LANGUAGE=es_ES:es
EOF

cat > "$PROJ"/config/includes.chroot/etc/locale.gen <<'EOF'
es_ES.UTF-8 UTF-8
en_US.UTF-8 UTF-8
EOF

cat > "$PROJ"/config/includes.chroot/etc/timezone <<'EOF'
America/Caracas
EOF

cat > "$PROJ"/config/includes.chroot/etc/hostname <<'EOF'
MSXCORE
EOF

cat > "$PROJ"/config/includes.chroot/etc/hosts <<'EOF'
127.0.0.1 localhost
127.0.1.1 MSXCORE
EOF

# Red gestionada por NetworkManager; solo loopback queda para ifupdown
cat > "$PROJ"/config/includes.chroot/etc/network/interfaces <<'EOF'
# Red gestionada por NetworkManager; solo loopback queda para ifupdown
auto lo
iface lo inet loopback
EOF

cat > "$PROJ"/config/includes.chroot/etc/X11/Xwrapper.config <<'EOF'
allowed_users=anybody
needs_root_rights=yes
EOF

# El montaje de MSXMEDIA lo hace udev al detectar la particion (ver regla)
rm -f "$PROJ"/config/includes.chroot/etc/fstab

cat > "$PROJ"/config/includes.chroot/home/msx/.bash_profile <<'EOF'
# Perfil de arranque del kiosco MSX
[ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"
if [ -z "${DISPLAY:-}" ] && [ "$(tty)" = "/dev/tty1" ]; then
    exec startx
fi
EOF

cat > "$PROJ"/config/includes.chroot/home/msx/.xinitrc <<'EOF'
#!/bin/sh
# Sesion grafica minima: solo openbox + openMSX
xset s off || true
xset -dpms || true
xset s noblank || true
exec openbox-session
EOF

cat > "$PROJ"/config/includes.chroot/home/msx/.config/openbox/autostart <<'EOF'
xset s off -dpms
unclutter -idle 1 -root &
/home/msx/.local/bin/start-openmsx.sh &
EOF

# Menu contextual del escritorio (clic derecho): gestor de paquetes y red
cat > "$PROJ"/config/includes.chroot/home/msx/.config/openbox/menu.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<openbox_menu xmlns="http://openbox.org/3.4/menu">
  <menu id="root-menu" label="Openbox 3">
    <item label="Synaptic Package Manager">
      <action name="Execute">
        <command>/usr/local/bin/msx-synaptic</command>
      </action>
    </item>
    <item label="Network Connections">
      <action name="Execute">
        <command>/usr/local/bin/msx-network-connections</command>
      </action>
    </item>
  </menu>
</openbox_menu>
EOF

# Lanzadores graficos para el kiosco (sin panel): usan sudo sin contrasena y
# fijan el display/Xauthority de la sesion de openbox.
cat > "$PROJ"/config/includes.chroot/usr/local/bin/msx-synaptic <<'EOF'
#!/bin/sh
# Synaptic en el display del kiosco; msx tiene sudo sin contrasena.
exec sudo -n env DISPLAY="${DISPLAY:-:0}" \
    XAUTHORITY="${XAUTHORITY:-/home/msx/.Xauthority}" \
    /usr/sbin/synaptic "$@"
EOF
cat > "$PROJ"/config/includes.chroot/usr/local/bin/msx-network-connections <<'EOF'
#!/bin/sh
# Network Connections en el display del kiosco; msx tiene sudo sin contrasena.
exec sudo -n env DISPLAY="${DISPLAY:-:0}" \
    XAUTHORITY="${XAUTHORITY:-/home/msx/.Xauthority}" \
    /usr/bin/nm-connection-editor "$@"
EOF
chmod +x "$PROJ"/config/includes.chroot/usr/local/bin/msx-synaptic \
         "$PROJ"/config/includes.chroot/usr/local/bin/msx-network-connections

cat > "$PROJ"/config/includes.chroot/usr/local/bin/msx-volume-100.sh <<'EOF'
#!/bin/bash
# Sube al 100% el mezclador del sistema (ALSA) y quita el silencio.
# Algunos portatiles arrancan con un nivel muy bajo y el kiosco no tiene
# control de volumen. openMSX conserva su propio volumen (75% por defecto).
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LANG=C

# Controles de reproduccion habituales (cambian segun la tarjeta de sonido)
CONTROLES=(Master "Master Mono" PCM Headphone Speaker "Internal Speaker" \
           Front Surround Center LFE)

if command -v amixer >/dev/null 2>&1; then
    # Tarjeta por defecto y, por si cambia el orden, todas las tarjetas
    for ctl in "${CONTROLES[@]}"; do
        amixer -q sset "$ctl" 100% unmute >/dev/null 2>&1 || true
        for card in /proc/asound/card[0-9]*; do
            [ -e "$card" ] || continue
            n=${card##*card}
            amixer -q -c "$n" sset "$ctl" 100% unmute >/dev/null 2>&1 || true
        done
    done
fi

# Si en el futuro se usa PulseAudio/PipeWire, tambien su volumen
if command -v pactl >/dev/null 2>&1; then
    pactl set-sink-mute @DEFAULT_SINK@ 0 >/dev/null 2>&1 || true
    pactl set-sink-volume @DEFAULT_SINK@ 100% >/dev/null 2>&1 || true
fi

exit 0
EOF
chmod +x "$PROJ"/config/includes.chroot/usr/local/bin/msx-volume-100.sh

# Memorias USB conectadas con el sistema ya arrancado: se montan como una
# carpeta mas dentro de msx-media, con el nombre de su etiqueta.
mkdir -p "$PROJ"/config/includes.chroot/usr/local/bin
cp "$PROJ"/assets/usb/msx-usb-mount "$PROJ"/config/includes.chroot/usr/local/bin/
cp "$PROJ"/assets/usb/msx-usb-umount "$PROJ"/config/includes.chroot/usr/local/bin/
cp "$PROJ"/assets/usb/msx-usb-clean "$PROJ"/config/includes.chroot/usr/local/bin/
chmod +x "$PROJ"/config/includes.chroot/usr/local/bin/msx-usb-mount \
         "$PROJ"/config/includes.chroot/usr/local/bin/msx-usb-umount \
         "$PROJ"/config/includes.chroot/usr/local/bin/msx-usb-clean

# Sincroniza MSXMEDIA/SYSBIOS (maquinas, extensiones y ROMs) con openMSX
cp "$PROJ"/assets/scripts/msx-sysbios.sh "$PROJ"/config/includes.chroot/usr/local/bin/msx-sysbios
chmod +x "$PROJ"/config/includes.chroot/usr/local/bin/msx-sysbios

# Limpieza al arrancar: borra las carpetas vacias que dejan las memorias USB
# montadas en ejecuciones anteriores. Conserva ROM/CAS/DSK/UTILES, las que son
# punto de montaje activo y las que tienen contenido.
cp "$PROJ"/assets/usb/msx-media-cleanup "$PROJ"/config/includes.chroot/usr/local/bin/
chmod +x "$PROJ"/config/includes.chroot/usr/local/bin/msx-media-cleanup

mkdir -p "$PROJ"/config/includes.chroot/etc/systemd/system/multi-user.target.wants
cat > "$PROJ"/config/includes.chroot/etc/systemd/system/msx-media-cleanup.service <<'SVC_EOF'
[Unit]
Description=MSXCore Live: limpia carpetas residuales en MSXMEDIA
After=local-fs.target
DefaultDependencies=no

[Service]
Type=oneshot
ExecStart=/usr/local/bin/msx-media-cleanup
StandardOutput=journal
StandardError=journal
TimeoutSec=180

[Install]
WantedBy=multi-user.target
SVC_EOF
ln -sf /etc/systemd/system/msx-media-cleanup.service \
    "$PROJ"/config/includes.chroot/etc/systemd/system/multi-user.target.wants/msx-media-cleanup.service

# Gestor web de MSXMEDIA (Flask + Waitress en el puerto 80, usuario msx)
mkdir -p "$PROJ"/config/includes.chroot/usr/local/bin \
         "$PROJ"/config/includes.chroot/etc/systemd/system \
         "$PROJ"/config/includes.chroot/usr/share/icons/hicolor/32x32/apps
cp "$PROJ"/assets/web/msxweb.py "$PROJ"/config/includes.chroot/usr/local/bin/msxweb.py
cp "$PROJ"/assets/web/msxcore-live-32.png \
   "$PROJ"/config/includes.chroot/usr/share/icons/hicolor/32x32/apps/msxcore-live.png
cat > "$PROJ"/config/includes.chroot/etc/systemd/system/msxweb.service <<'SVC_EOF'
[Unit]
Description=MSXCore Live: gestor web de MSXMEDIA
After=network-online.target local-fs.target
Wants=network-online.target

[Service]
Type=simple
User=msx
Group=msx
Environment=HOME=/home/msx
Environment=MSXWEB_ROOT=/home/msx/msx-media
Environment=MSXWEB_HOST=0.0.0.0
Environment=MSXWEB_PORT=80
Environment=MSXWEB_USER=msx
Environment=MSXWEB_PASSWORD=msxcore
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=yes
ProtectSystem=full
ProtectHome=read-only
ReadWritePaths=/home/msx/msx-media
PrivateTmp=yes
Restart=always
RestartSec=3
ExecStart=/usr/bin/python3 /usr/local/bin/msxweb.py

[Install]
WantedBy=multi-user.target
SVC_EOF

cat > "$PROJ"/config/includes.chroot/home/msx/.local/bin/start-openmsx.sh <<'EOF'
#!/bin/bash
# Arranca openMSX: maquina predeterminada de SYSBIOS o MSX1, maquinas de SYSBIOS, menu F8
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

# Maquinas, extensiones y ROMs extra de MSXMEDIA/SYSBIOS
/usr/local/bin/msx-sysbios || true

MEDIA="${MSX_MEDIA_DIR:-}"
if [ -z "$MEDIA" ] && [ -r /etc/msxcore/media-dir ]; then
    IFS= read -r MEDIA < /etc/msxcore/media-dir || MEDIA=""
fi
[ -n "$MEDIA" ] || MEDIA="${HOME:-/home/msx}/msx-media"
MEDIA="${MEDIA%/}"
[ -n "$MEDIA" ] || MEDIA="/"
SHARE="${OPENMSX_USER_DATA:-${HOME:-/home/msx}/.openMSX/share}"
MARKER_FILE="$MEDIA/SYSBIOS/default-machine.txt"

# 1 si la carpeta dada esta en almacenamiento persistente (sistema instalado,
# particion MSXMEDIA/USB montada o overlay de live-boot con persistencia).
is_persistent_dir() {
    local dir="$1" tgt fstype src opts upper depth=0
    [ -e /etc/msxcore/installed ] && return 0
    [ -d "$dir" ] || return 1
    while [ "$depth" -lt 5 ]; do
        depth=$((depth + 1))
        tgt=$(findmnt -rn -o TARGET -T "$dir" 2>/dev/null | head -n 1) || return 1
        [ -n "$tgt" ] || return 1
        fstype=$(findmnt -rn -o FSTYPE -M "$tgt" 2>/dev/null | head -n 1)
        src=$(findmnt -rn -o SOURCE -M "$tgt" 2>/dev/null | head -n 1)
        opts=$(findmnt -rn -o OPTIONS -M "$tgt" 2>/dev/null | head -n 1)
        case "$fstype" in
            overlay|overlayfs)
                upper=$(printf '%s\n' "$opts" | tr ',' '\n' | \
                        sed -n 's/^upperdir=//p' | head -n 1)
                if [ -n "$upper" ] && [ -d "$upper" ]; then
                    dir="$upper"
                    continue
                fi
                case "$upper" in
                    /run/live/overlay*)
                        dir="/run/live/overlay"
                        continue
                        ;;
                esac
                if [ -d /run/live/overlay ] \
                   && mountpoint -q /run/live/overlay 2>/dev/null; then
                    dir="/run/live/overlay"
                    continue
                fi
                return 1
                ;;
            tmpfs|ramfs|rootfs|devtmpfs|squashfs|iso9660|proc|sysfs|devpts|mqueue|configfs|debugfs|tracefs|cgroup|cgroup2)
                return 1
                ;;
            *)
                case "$src" in
                    /dev/*|UUID=*|PARTUUID=*|LABEL=*) return 0 ;;
                esac
                return 1
                ;;
        esac
    done
    return 1
}

# Lee default-machine.txt: una linea util con el ID (se admiten comentarios #
# y lineas vacias, CR y espacios; .xml opcional). No evalua el contenido.
read_marker_file() {
    local file="$1" line id="" useful=0
    [ -f "$file" ] && [ -r "$file" ] || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        line=${line%$'\r'}
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [ -z "$line" ] && continue
        case "$line" in \#*) continue ;; esac
        [ "$useful" -eq 0 ] || return 1
        id="$line"
        useful=1
    done < "$file"
    [ "$useful" -eq 1 ] || return 1
    [ -n "$id" ] && [ "${#id}" -le 64 ] || return 1
    case "$id" in *.xml) id="${id%.xml}" ;; esac
    [ -n "$id" ] && [ "${#id}" -le 64 ] || return 1
    case "$id" in
        [A-Za-z0-9]*) ;;
        *) return 1 ;;
    esac
    case "$id" in
        *[!A-Za-z0-9_.+-]*) return 1 ;;
    esac
    printf '%s\n' "$id"
    return 0
}

CHECK_DIR="$MEDIA/SYSBIOS"
[ -d "$CHECK_DIR" ] || CHECK_DIR="$MEDIA"
PERSISTENT=0
if is_persistent_dir "$CHECK_DIR"; then
    PERSISTENT=1
fi

DEFAULT_MACHINE="C-BIOS_MSX1"
MARKER_SOURCE=""
for sysdir in "$MEDIA/SYSBIOS" "$MEDIA"/USB-MSXMEDIA*/SYSBIOS; do
    [ -d "$sysdir" ] || continue
    f="$sysdir/default-machine.txt"
    if [ -e "$f" ] || [ -L "$f" ]; then
        MARKER_SOURCE="$f"
        if id=$(read_marker_file "$f"); then
            if [ -f "$SHARE/machines/$id.xml" ] \
               || [ -f "$SHARE/machines/$id/hardwareconfig.xml" ]; then
                DEFAULT_MACHINE="$id"
                say "default-machine: $DEFAULT_MACHINE (desde $f)"
            else
                say "default-machine: maquina '$id' no disponible ($f); usando C-BIOS_MSX1"
            fi
        else
            say "default-machine: contenido invalido en $f; usando C-BIOS_MSX1"
        fi
        break
    fi
done
if [ -z "$MARKER_SOURCE" ]; then
    say "default-machine: no existe; usando C-BIOS_MSX1"
fi
if [ "$PERSISTENT" -eq 1 ]; then
    say "persistencia: si (instalado, live-boot o MSXMEDIA montado)"
else
    say "persistencia: no (live volatil; el valor no sobrevivira al reinicio)"
fi

# El menu F8 lee estas variables para guardar la maquina predeterminada.
export MSX_DEFAULT_MACHINE="$DEFAULT_MACHINE"
export MSX_DEFAULT_MACHINE_FILE="$MARKER_FILE"
export MSX_DEFAULT_MACHINE_SOURCE="$MARKER_SOURCE"
export MSX_DEFAULT_MACHINE_PERSISTENT="$PERSISTENT"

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
say "Maquina por defecto: $DEFAULT_MACHINE"
launch "$DEFAULT_MACHINE"
RC=$?
if [ "$RC" -ne 0 ] && [ "$DEFAULT_MACHINE" != "C-BIOS_MSX1" ]; then
    say "La maquina predeterminada $DEFAULT_MACHINE fallo (codigo $RC); usando C-BIOS_MSX1"
    launch C-BIOS_MSX1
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
EOF
chmod +x "$PROJ"/config/includes.chroot/home/msx/.local/bin/start-openmsx.sh
chmod +x "$PROJ"/config/includes.chroot/home/msx/.xinitrc

# ROMs libres, perfiles de maquina, menu F8, extensiones, reglas udev y menu syslinux
# Se borran los destinos para no arrastrar ficheros de builds anteriores
# (p. ej. FMPAC.ROM, MSXDOS2.ROM o las antiguas ROMs propietarias, que ya no
# deben incluirse).
rm -rf "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/systemroms
rm -rf "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/machines
rm -rf "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/extensions
rm -rf "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/scripts
rm -rf "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/licenses
mkdir -p "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/systemroms
mkdir -p "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/machines
mkdir -p "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/extensions
mkdir -p "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/scripts
mkdir -p "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/licenses
mkdir -p "$PROJ"/config/includes.chroot/home/msx/.openMSX/screenshots
rm -rf "$PROJ"/config/includes.chroot/home/msx/.openmsx
rm -rf "$PROJ"/config/includes.chroot/home/msx/msx-media
MSXMEDIA_DIR="$PROJ"/config/includes.chroot/home/msx/msx-media
mkdir -p "$MSXMEDIA_DIR"/ROM "$MSXMEDIA_DIR"/CAS "$MSXMEDIA_DIR"/DSK \
         "$MSXMEDIA_DIR"/UTILES "$MSXMEDIA_DIR"/LOCALDISK \
         "$MSXMEDIA_DIR"/SYSBIOS/machines \
         "$MSXMEDIA_DIR"/SYSBIOS/extensions \
         "$MSXMEDIA_DIR"/SYSBIOS/systemroms
cp "$PROJ"/assets/msxmedia/README.TXT "$PROJ"/assets/msxmedia/LEEME.TXT "$MSXMEDIA_DIR"/
cp "$PROJ"/assets/sysbios/README.txt "$MSXMEDIA_DIR"/SYSBIOS/README.TXT
cp "$PROJ"/assets/sysbios/machines/*.xml "$MSXMEDIA_DIR"/SYSBIOS/machines/
cp "$PROJ"/assets/sysbios/systemroms/* "$MSXMEDIA_DIR"/SYSBIOS/systemroms/
cp "$PROJ"/assets/licenses/RainBIOS-LICENSES.txt "$MSXMEDIA_DIR"/SYSBIOS/
# Esqueleto limpio para que el instalador de GRUB cree MSXMEDIA en otro disco
SKEL_DIR="$PROJ"/config/includes.chroot/usr/share/msxcore/msxmedia
rm -rf "$SKEL_DIR"
mkdir -p "$SKEL_DIR"/ROM "$SKEL_DIR"/CAS "$SKEL_DIR"/DSK \
         "$SKEL_DIR"/UTILES "$SKEL_DIR"/LOCALDISK \
         "$SKEL_DIR"/SYSBIOS/machines \
         "$SKEL_DIR"/SYSBIOS/extensions \
         "$SKEL_DIR"/SYSBIOS/systemroms
cp "$PROJ"/assets/msxmedia/README.TXT "$PROJ"/assets/msxmedia/LEEME.TXT "$SKEL_DIR"/
cp "$PROJ"/assets/sysbios/README.txt "$SKEL_DIR"/SYSBIOS/README.TXT
cp "$PROJ"/assets/sysbios/machines/*.xml "$SKEL_DIR"/SYSBIOS/machines/
cp "$PROJ"/assets/sysbios/systemroms/* "$SKEL_DIR"/SYSBIOS/systemroms/
cp "$PROJ"/assets/licenses/RainBIOS-LICENSES.txt "$SKEL_DIR"/SYSBIOS/
# Instalador en modo texto (entrada de GRUB/syslinux con msx.installer=1)
mkdir -p "$PROJ"/config/includes.chroot/usr/local/bin
install -m 755 "$PROJ"/assets/installer/msx-installer \
    "$PROJ"/config/includes.chroot/usr/local/bin/msx-installer
cp "$PROJ"/assets/systemroms/*.rom "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/systemroms/
cp "$PROJ"/assets/machines/*.xml "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/machines/
cp "$PROJ"/assets/extensions/*.xml "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/extensions/
cp "$PROJ"/assets/scripts/msx_menu.tcl "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/scripts/
cp "$PROJ"/assets/licenses/* "$PROJ"/config/includes.chroot/home/msx/.openMSX/share/licenses/
rm -rf "$PROJ"/config/includes.chroot/home/msx/.openMSX/persistent
chown -R 1000:1000 "$PROJ"/config/includes.chroot/home/msx

mkdir -p "$PROJ"/config/includes.chroot/etc/udev/rules.d
cp "$PROJ"/assets/udev/99-usb-automount.rules "$PROJ"/config/includes.chroot/etc/udev/rules.d/

mkdir -p "$PROJ"/config/bootloaders/syslinux_common
cp "$PROJ"/assets/bootloaders/live.cfg.in "$PROJ"/config/bootloaders/syslinux_common/live.cfg.in
# Menu GRUB (UEFI): entrada normal con persistencia opcional; seguridad y
# verificacion de checksums sin persistencia.
mkdir -p "$PROJ"/config/bootloaders/grub-pc
cp "$PROJ"/assets/bootloaders/grub.cfg "$PROJ"/config/bootloaders/grub-pc/grub.cfg

# openMSX 19.1: bookworm empaqueta la 18, asi que se compila desde el tarball
# oficial (el ultimo que funciona sin OpenGL 2, ideal para GPUs de 32 bits).
rm -f "$PROJ"/config/hooks/live/0050-openmsx19.hook.chroot
rm -f "$PROJ"/config/hooks/live/0052-usbutils.hook.chroot
rm -rf "$PROJ"/config/includes.chroot/opt/openmsx19
mkdir -p "$PROJ"/config/includes.chroot/opt/openmsx19
cp "$PROJ"/vendor/openmsx19/openmsx-19.1.tar.gz \
   "$PROJ"/config/includes.chroot/opt/openmsx19/

echo "[5/6] Hook de configuracion en el chroot..."
# Compilacion de openMSX 19.1 (se ejecuta antes del hook 0100)
cat > "$PROJ"/config/hooks/live/0051-openmsx19.hook.chroot <<'EOF'
#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C

# El chroot i386 corre sobre un kernel amd64, asi que platform.machine()
# devuelve x86_64 y la autodeteccion de openMSX intenta compilar con -m64
# (el g++ del chroot es i386 y falla). Se fuerza el target de 32 bits.
export OPENMSX_TARGET_CPU=x86
export OPENMSX_TARGET_OS=linux

SOURCES="/opt/openmsx19"
TARBALL="$SOURCES/openmsx-19.1.tar.gz"
SHA256="979b1322215095d82d5ea4a455c5e089fcbc4916c0725d6362a15b7022c0e249"

BEFORE=/tmp/openmsx19-antes.list
AFTER=/tmp/openmsx19-despues.list
REMAIN=/tmp/openmsx19-restante.list

save_pkgs() {
    dpkg-query -W -f='${Status}|${binary:Package}\n' 2>/dev/null \
        | awk -F'|' '$1 == "install ok installed" {print $2}' \
        | sed 's/:.*//' | sort -u > "$1"
}

echo "== Verificando el tarball de openMSX 19.1 =="
echo "$SHA256  $TARBALL" | sha256sum -c -

# Foto de los paquetes de la imagen. Al final solo se purga lo que haya
# aparecido al compilar; nunca se toca lo que ya estaba instalado (openbox,
# fontconfig, python3-xdg, libsdl2-2.0-0... son necesarios en ejecucion).
save_pkgs "$BEFORE"

# Dependencias de compilacion (se purgan al terminar; las bibliotecas de
# ejecucion ya vienen en la lista de paquetes de la imagen).
BUILD_DEPS="build-essential python3 pkg-config libsdl2-dev libsdl2-ttf-dev \
tcl8.6-dev libpng-dev zlib1g-dev libglew-dev libogg-dev libvorbis-dev \
libtheora-dev libasound2-dev libfreetype-dev libgl-dev"
apt-get update
apt-get install -y --no-install-recommends $BUILD_DEPS

echo "== Compilando openMSX 19.1 =="
cd /tmp
tar xzf "$TARBALL"
cd openmsx-19.1
./configure
JOBS=$(nproc 2>/dev/null || echo 2)
make -j"$JOBS"
make install

VERSION=$(/usr/local/bin/openmsx --version | head -n1)
echo "openMSX instalado: $VERSION"
case "$VERSION" in
    *19.1*) ;;
    *) echo "ERROR: se esperaba openMSX 19.1 y hay $VERSION" >&2; exit 1 ;;
esac

# Los fuentes y las dependencias de compilacion no se quedan en la imagen.
cd /
rm -rf /tmp/openmsx-19.1 "$TARBALL" "$SOURCES"

save_pkgs "$AFTER"
NEW_PKGS=$(comm -13 "$BEFORE" "$AFTER")
if [ -n "$NEW_PKGS" ]; then
    echo "== Purgando $(echo "$NEW_PKGS" | wc -l) paquetes de compilacion =="
    # Sin --auto-remove: se purga exactamente lo nuevo, nada mas.
    apt-get purge -y $NEW_PKGS
fi

# live-build ejecuta despues "apt-get remove --auto-remove --purge" para sus
# paquetes temporales (grub-efi, mtools, squashfs-tools...). Si algun paquete
# de la imagen estuviera marcado como automatico (openbox, fontconfig,
# python3-xdg...), se lo llevaria por delante. Se marcan como manuales todos
# los que ya estaban antes de compilar.
echo "== Marcando como manuales los paquetes de la imagen =="
apt-mark manual $(cat "$BEFORE") > /dev/null

# La purga no puede haberse llevado nada que ya estuviera en la imagen.
save_pkgs "$REMAIN"
LOST=$(comm -23 "$BEFORE" "$REMAIN" || true)
if [ -n "$LOST" ]; then
    echo "ERROR: la purga elimino paquetes de la imagen:" >&2
    echo "$LOST" >&2
    exit 1
fi

echo "== Comprobando que openMSX no tiene bibliotecas rotas =="
MISSING=$(ldd /opt/openMSX/bin/openmsx | grep 'not found' || true)
if [ -n "$MISSING" ]; then
    echo "ERROR: faltan bibliotecas para openMSX:" >&2
    echo "$MISSING" >&2
    exit 1
fi
SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy /usr/local/bin/openmsx --version

apt-get clean
rm -rf /var/lib/apt/lists/*
EOF
chmod +x "$PROJ"/config/hooks/live/0051-openmsx19.hook.chroot

cat > "$PROJ"/config/hooks/live/0100-msx.hook.chroot <<'EOF'
#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# Usuario del kiosco
if ! id -u msx >/dev/null 2>&1; then
    useradd -m -s /bin/bash msx
fi
for g in audio video input plugdev netdev cdrom dialout sudo; do
    getent group "$g" >/dev/null 2>&1 && usermod -aG "$g" msx || true
done
mkdir -p /etc/sudoers.d
echo 'msx ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/msx
chmod 440 /etc/sudoers.d/msx

# Zona horaria, locale y teclado de consola
ln -sf /usr/share/zoneinfo/America/Caracas /etc/localtime
locale-gen || true
setupcon || true

# Servicios: kiosco en tty1 y consola de mantenimiento en tty2
systemctl disable getty@tty1.service 2>/dev/null || true
rm -f /etc/systemd/system/getty.target.wants/getty@tty1.service
systemctl enable msx-kiosk.service || true
systemctl enable msx-installer.service || true
systemctl enable getty@tty2.service || true
systemctl set-default multi-user.target || true
systemctl disable bluetooth.service 2>/dev/null || true
systemctl disable apt-daily.timer apt-daily-upgrade.timer 2>/dev/null || true
systemctl enable NetworkManager.service || true
systemctl enable msxweb.service || true
systemctl enable avahi-daemon.service || true
systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target 2>/dev/null || true

# Alt+F4 desactivado: copia del rc.xml de openbox sin el atajo de cierre
mkdir -p /home/msx/.config/openbox
if [ -f /etc/xdg/openbox/rc.xml ]; then
    perl -0pe 's{<keybind key="A-F4">\s*<action name="Close"/>\s*</keybind>}{}s' \
        /etc/xdg/openbox/rc.xml > /home/msx/.config/openbox/rc.xml
    if grep -q 'A-F4' /home/msx/.config/openbox/rc.xml; then
        echo "AVISO: no se pudo quitar Alt+F4 de openbox" >&2
    fi
fi

# Cartuchos que no funcionan: no deben quedar restos de builds anteriores
rm -f /home/msx/.openMSX/share/systemroms/FMPAC.ROM \
      /home/msx/.openMSX/share/systemroms/MSXDOS2.ROM \
      /home/msx/msx-media/FMPAC.ROM /home/msx/msx-media/MSXDOS2.ROM
# ROMs propietarias del proyecto antiguo: no deben quedar restos en el chroot
rm -f /home/msx/.openMSX/share/systemroms/MSX.ROM \
      /home/msx/.openMSX/share/systemroms/MSX2.ROM \
      /home/msx/.openMSX/share/systemroms/MSX2EXT.ROM \
      /home/msx/.openMSX/share/systemroms/MSX2P.ROM \
      /home/msx/.openMSX/share/systemroms/MSX2PEXT.ROM \
      /home/msx/.openMSX/share/systemroms/DISK.ROM \
      /home/msx/.openMSX/share/systemroms/KANJI.ROM

# El montaje de MSXMEDIA lo gestiona udev, no fstab
sed -i '/MSXMEDIA/d' /etc/fstab 2>/dev/null || true

# Propiedad y permisos del home (y .Xauthority ya creado)
touch /home/msx/.Xauthority
chown -R msx:msx /home/msx
chmod 755 /home/msx
chmod +x /home/msx/.local/bin/start-openmsx.sh /home/msx/.xinitrc
chmod +x /usr/local/bin/msx-sysbios /usr/local/bin/msx-installer

# Contrasena fija del kiosco
echo 'msx:msxcore' | chpasswd

# lxpolkit sigue instalado (network-manager-applet exige un polkit-1-auth-agent),
# pero su autostart XDG lo lanzaba dentro de openbox y, sin sesion logind,
# mostraba el error "No session for pid". Se desactiva solo su autostart.
rm -f /etc/xdg/autostart/lxpolkit.desktop \
      /home/msx/.config/autostart/lxpolkit.desktop

# La imagen final usa los mirrors reales; el proxy local es solo para el build
cat > /etc/apt/sources.list <<'EOS'
deb http://deb.debian.org/debian bookworm main contrib non-free-firmware non-free
deb http://deb.debian.org/debian bookworm-updates main contrib non-free-firmware non-free
deb http://security.debian.org/debian-security bookworm-security main contrib non-free-firmware non-free
EOS
rm -f /etc/apt/apt.conf.d/*proxy* /etc/apt/apt.conf.d/*Proxy* 2>/dev/null || true

# console-setup crea su mapa de teclado cacheado al instalarse, antes de que
# live-build copie /etc/default/keyboard (us/intl). Se borra el cache para que
# console-setup.service lo regenere al arrancar con la configuracion correcta.
rm -f /etc/console-setup/cached_*
EOF
chmod +x "$PROJ"/config/hooks/live/0100-msx.hook.chroot
rm -rf "$PROJ"/config/hooks/live/0100-msx.hook.chroot.bak 2>/dev/null || true

# README.md (ingles) y README.es.md (espanol) son ficheros del repositorio:
# no se regeneran aqui para no perder los cambios de documentacion.

echo "[6/6] Configurando live-build..."
cd "$PROJ"
# Config nueva y limpia para el live-build de Debian
rm -rf "$PROJ"/config/binary "$PROJ"/config/bootstrap "$PROJ"/config/chroot \
       "$PROJ"/config/common "$PROJ"/config/source "$PROJ"/config/archives

# (el instalador de Debian esta desactivado en esta imagen)
# i386 + bookworm: Debian 12 es la ultima version con soporte completo de 32
# bits. Kernel 686-pae (Socket 478 en adelante); syslinux para BIOS y
# grub-efi-ia32 para el UEFI de 32 bits.
lb config \
  --mode debian \
  --distribution bookworm \
  --architectures i386 \
  --binary-images iso-hybrid \
  --bootloaders "syslinux grub-efi" \
  --archive-areas "main contrib non-free-firmware non-free" \
  --mirror-bootstrap "$DEBIAN_MIRROR" \
  --parent-mirror-bootstrap "$DEBIAN_MIRROR" \
  --parent-mirror-chroot "http://deb.debian.org/debian" \
  --parent-mirror-chroot-security "http://security.debian.org/debian-security" \
  --mirror-chroot "http://deb.debian.org/debian" \
  --mirror-chroot-security "http://security.debian.org/debian-security" \
  --mirror-binary "http://deb.debian.org/debian" \
  --mirror-binary-security "http://security.debian.org/debian-security" \
  --bootappend-live "boot=live components quiet loglevel=3 noeject noautologin console=ttyS0,115200" \
  --debian-installer none \
  --memtest none \
  --uefi-secure-boot disable \
  --firmware-chroot false \
  --iso-application "MSXCore Live x86" \
  --iso-preparer "MSXCore Live x86 build" \
  --iso-publisher "MSXCore Live x86" \
  --iso-volume "MSXCOREX86" \
  --linux-flavours 686-pae \
  --apt-indices false \
  --apt-recommends false \
  --apt-source-archives false \
  --cache true \
  --cache-indices false \
  --cache-packages true \
  --initsystem systemd

echo "OK: proyecto preparado en $PROJ"
