#!/bin/bash
# Compila la ISO y guarda el log en build.log
set -euo pipefail
PROJ="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJ"
# Limpieza de datos de ejecucion que hayan quedado de pruebas (propiedad root)
rm -rf "$PROJ"/chroot/home/msx/.openMSX/persistent

# Lista de recuperacion de live-build: si un build fallo al instalar un paquete
# temporal (p. ej. squashfs-tools), el siguiente intentaria instalarlo antes de
# refrescar indices y volveria a fallar. Como el chroot se recrea, no hace falta.
rm -f "$PROJ"/chroot.installed_tmp_pkgs
chown -R 1000:1000 "$PROJ"/chroot/home/msx 2>/dev/null || true

# Forzar recopia de includes y ejecucion de hooks: live-build los marca como
# "already done" y, si no se borran, la ISO sale con la configuracion vieja.
# chroot_linux-image se rehace siempre: si el chroot viene restaurado de la
# cache sin kernel, live-build lo daria por hecho y binary_linux-image fallaria
# con "cp: cannot stat 'chroot/boot/vmlinuz-*'".
rm -f "$PROJ"/.build/chroot_includes_before_packages \
      "$PROJ"/.build/chroot_includes_after_packages \
      "$PROJ"/.build/chroot_hooks \
      "$PROJ"/.build/chroot_package-lists* \
      "$PROJ"/.build/chroot_install-packages* \
      "$PROJ"/.build/chroot_linux-image

# Cambios de opciones (p. ej. quitar el instalador): el arbol binary/ y sus
# sellos no se recalculan solos
rm -rf "$PROJ"/binary "$PROJ"/.build/binary* "$PROJ"/.build/installer*

# Tras un "lb clean" desaparecen todos los sellos de .build, incluido el de la
# etapa config, y live-build aborta con "the following stage is required to be
# done first: config". El arbol config/ sigue siendo valido, asi que basta con
# volver a marcar la etapa (no se ejecuta "lb config", que lo sobrescribiria).
[ -f "$PROJ"/.build/config ] || { mkdir -p "$PROJ"/.build; touch "$PROJ"/.build/config; }

export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C
LOG="$PROJ/build.log"
echo "INICIO $(date -Is)" > "$LOG"

# La cache de debootstrap contiene nodos de /dev que no se pueden copiar a
# NTFS/nube. La copia para la nube la guarda como cache/bootstrap.tar; aqui se
# restaura sola antes de compilar.
if [ -f "$PROJ/cache/bootstrap.tar" ] && [ ! -d "$PROJ/cache/bootstrap" ]; then
    echo "Restaurando cache/bootstrap desde bootstrap.tar" >> "$LOG"
    tar -xpf "$PROJ/cache/bootstrap.tar" -C "$PROJ/cache"
fi

# apt-cacher-ng puede quedarse con un InRelease corrupto si el mirror falla a
# mitad de descarga. En ese caso apt aborta con "Message has been manipulated".
# Se purgan solo los indices de la cache y se reintenta una vez.
purge_acng_indices() {
    systemctl stop apt-cacher-ng 2>/dev/null || true
    rm -f /var/cache/apt-cacher-ng/*/dists/*/InRelease* 2>/dev/null || true
    find /var/cache/apt-cacher-ng/_xstore/rsnap -type f -path '*/dists/*' \
        -delete 2>/dev/null || true
    systemctl start apt-cacher-ng 2>/dev/null || true
    sleep 2
}

# apt-cacher-ng es opcional: si no esta escuchando, se aparta config/apt/apt.conf
# durante el build y se restaura al terminar. Asi esta copia se puede compilar
# en otra maquina sin instalar el proxy.
PROXY_CONF="$PROJ/config/apt/apt.conf"
PROXY_BAK=""
restore_proxy() {
    if [ -n "$PROXY_BAK" ] && [ -f "$PROXY_BAK" ]; then
        mv -f "$PROXY_BAK" "$PROXY_CONF"
    fi
}
if [ -f "$PROXY_CONF" ] && ! (exec 3<>/dev/tcp/127.0.0.1/3142) 2>/dev/null; then
    PROXY_BAK="${PROXY_CONF}.off"
    mv -f "$PROXY_CONF" "$PROXY_BAK"
    trap restore_proxy EXIT
    echo "AVISO: apt-cacher-ng no escucha en 127.0.0.1:3142; build sin proxy" >> "$LOG"
fi

set +e
lb build >> "$LOG" 2>&1
RC=$?
set -e

if [ "$RC" -ne 0 ] && grep -qE 'Message has been manipulated|is not signed' "$LOG"; then
    echo "AVISO: indice corrupto en apt-cacher-ng; purgando y reintentando $(date -Is)" >> "$LOG"
    purge_acng_indices
    set +e
    lb build >> "$LOG" 2>&1
    RC=$?
    set -e
fi

echo "FIN $(date -Is) EXIT=$RC" >> "$LOG"

# En CI el fichero build.log no se conserva si el paso falla: volcamos el final
# del log a la salida del paso para poder diagnosticar sin descargar artefactos.
if [ "$RC" -ne 0 ]; then
    echo "===== ultimas 120 lineas de build.log =====" >&2
    tail -n 120 "$LOG" >&2 || true
    echo "===== fin de build.log =====" >&2
fi
# live-build siempre deja live-image-i386.hybrid.iso; lo publicamos con
# el nombre del producto.
if [ -f "$PROJ"/live-image-i386.hybrid.iso ]; then
    mv -f "$PROJ"/live-image-i386.hybrid.iso "$PROJ"/msxcore-live-x86.iso
fi
ls -lh "$PROJ"/msxcore-live-x86.iso >> "$LOG" 2>&1 || true
exit $RC
