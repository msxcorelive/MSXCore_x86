# MSXCore x86 Live (openMSX 19.1, 32 bits)

[English](README.md) | **Español**

Distribucion live minimalista de 32 bits basada en Debian 12 (bookworm) que
arranca directamente openMSX en pantalla completa, pensada para PC x86 con
procesador de 32 bits: desde Socket 478 (Pentium 4 / Celeron de la epoca)
hasta los ultimos equipos de 32 bits. Arranca en BIOS legacy y en UEFI de
32 bits (IA32).

Debian 12 es la ultima version de Debian con soporte completo de i386. Incluye
openMSX **19.1** (compilado desde el tarball oficial durante la compilacion de
la imagen; Debian 12 solo empaqueta openMSX 18.0) porque es la ultima version
que sigue funcionando con OpenGL 2 y hardware grafico antiguo, lo que da la
maxima compatibilidad posible con equipos de 32 bits, y por los completos
menus OSD de openMSX 19.1 (maquina, medios, ajustes y consola). Los menus,
perfiles de maquina y el automontaje USB son propios de MSXCore Live.

- Equipo (hostname): **MSXCORE**
- Usuario: **msx** / Contrasena: **msxcore**
- Perfiles de maquina (C-BIOS 0.38): **MSX1** (`C-BIOS_MSX1`, por defecto), **MSX2** (`C-BIOS_MSX2`), **MSX2+** (`C-BIOS_MSX2+`) y **MSX turbo R** (`C-BIOS_MSXturboR`)

## Otras variantes de MSXCore

MSXCore tiene tres variantes segun la arquitectura y el tipo de equipo:

- **MSXCore Modern** ([msxcorelive/MSXCore_Modern](https://github.com/msxcorelive/MSXCore_Modern)):
  sistema live con escritorio LXDE, **openMSX 22.0**, instalador integrado
  Calamares para instalar en disco interno, Samba y gestor web. Pensado para PC
  de 64 bits modernos (OpenGL 2; openMSX 22 usa GL por software si no hay GLX
  funcional). Conserva `MSXMEDIA`, `SYSBIOS`, los menus F8 y el montaje de discos
  locales en `MSXMEDIA/LOCALDISK`.
- **MSXCore amd64** ([msxcorelive/MSXCore](https://github.com/msxcorelive/MSXCore)):
  kiosco minimalista de 64 bits basado en Debian 13 con **openMSX 19.1**, pensado
  para PC de 64 bits a partir de 2012 y compatible con equipos sin OpenGL 2 (Mesa
  llvmpipe). Incluye instalador en modo texto en el menu de arranque para USB o
  disco interno y arranca en BIOS legacy y UEFI x64.

## Requisitos minimos de hardware (edicion de 32 bits)
- **CPU**: x86 de 32 bits (i686) con soporte PAE; el minimo practico es Socket
  478 (Pentium 4 / Celeron de la epoca). No necesita AVX2.
- **RAM**: 1 GB minimo; 2 GB recomendados.
- **Graficos**: cualquier adaptador compatible VGA. OpenGL 2 es opcional: si
  la GPU no lo ofrece se usa Mesa llvmpipe (renderizado por software). La
  imagen 4:3 del MSX se centra en el escritorio; se admiten monitores 4:3 y
  panoramicos.
- **Arranque**: BIOS legacy o UEFI de 32 bits (IA32) con Secure Boot
  DESACTIVADO.
- **Almacenamiento**: sistema live, sin instalacion en disco; la imagen USB
  requiere una memoria de al menos 2 GB.
- **Entrada / sonido**: teclado y raton PS/2 o USB; tarjeta de sonido
  compatible con ALSA opcional.

## Descarga

La ISO y la imagen para USB las compila GitHub Actions (ver
[Compilacion en GitHub Actions](#compilacion-en-github-actions)). Estos
enlaces apuntan siempre a la **ultima** compilacion:

| Fichero                   | Uso                                    | Descarga |
|---------------------------|----------------------------------------|----------|
| `msxcore-live-x86.iso`        | ISO hibrida (CD o USB, BIOS/UEFI 32 bits) | [descargar](https://github.com/msxcorelive/MSXCore_x86/releases/latest/download/msxcore-live-x86.iso) |
| `msxcore-live-x86.img`        | Imagen para USB (ISO + MSXMEDIA)       | [descargar](https://github.com/msxcorelive/MSXCore_x86/releases/latest/download/msxcore-live-x86.img) |
| `msxcore-live-x86.img.sha256` | Suma SHA-256 del `.img`                | [descargar](https://github.com/msxcorelive/MSXCore_x86/releases/latest/download/msxcore-live-x86.img.sha256) |
| `build.log`               | Log de la compilacion                  | [descargar](https://github.com/msxcorelive/MSXCore_x86/releases/latest/download/build.log) |

**Instaladores (recomendados para memorias USB y unidades internas):** en lugar de
escribir la imagen a mano, usa **WinStaller** o **LinuxStaller**. Escriben el area
ISO/EFI y regeneran la particion FAT32 `MSXMEDIA` (con persistencia ext2 opcional). Se
publican en los
[releases de MSXCoreInstalers](https://github.com/msxcorelive/MSXCoreInstalers/releases)
y se copian a los releases `live-*` correspondientes de este repositorio mediante los
workflows de sincronizacion diaria:

| Instalador | Firmware embebido | Plataforma | Descarga |
|---|---|---|---|
| `MSXCore-WinStaller-x86.exe` | `msxcore-live-x86.img` | Windows x64 | [releases](https://github.com/msxcorelive/MSXCoreInstalers/releases) |
| `MSXCore-LinuxStaller-x86.AppImage` | `msxcore-live-x86.img` | Linux x86_64 | [releases](https://github.com/msxcorelive/MSXCoreInstalers/releases) |

> **AVISO:** escribir en una unidad borra su tabla de particiones y todo su contenido
> actual. Preparar una unidad interna equivale a destruir su contenido actual. Las
> unidades internas estan deshabilitadas por defecto y exigen una confirmacion
> explicita de aviso; el disco de sistema/arranque nunca se puede seleccionar ni
> escribir.

Todas las versiones, con fecha y notas: [Releases](https://github.com/msxcorelive/MSXCore_x86/releases).

Verificar la descarga:

    sha256sum -c msxcore-live-x86.img.sha256            # Linux, macOS y WSL
    certutil -hashfile msxcore-live-x86.img SHA256      # Windows (comparar a mano)

Para la ISO no se publica `.sha256`, basta con calcularla y compararla con el
resumen del job en la pestana Actions:

    sha256sum msxcore-live-x86.iso

`msxcore-live-x86.img` es una imagen dispersa: ocupa en disco solo el tamano de la
ISO aunque su tamano logico incluya la particion MSXMEDIA. `cache/` son los
paquetes e indices para recompilar: **no** se versiona ni se descarga, lo
regenera el primer build.

## Instalador integrado en el menu de arranque (GRUB/syslinux)

La ISO (`msxcore-live-x86.iso`) incluye un instalador en modo texto integrado
en el menu de arranque para preparar una memoria USB o un disco interno sin
depender de Windows ni de Linux. No es un instalador de Debian: copia la imagen
live de MSXCore (zona ISO/EFI) en el destino y crea las particiones de datos y
persistencia.

### Como iniciarlo
1. Arranca la ISO (`msxcore-live-x86.iso`) desde CD/DVD o desde una memoria USB.
2. En el menu de GRUB (UEFI) o syslinux (BIOS) elige la entrada
   *Install MSXCore x86 to USB or internal disk (erases target)* o pulsa la tecla
   `i`.
3. El asistente se abre en modo texto en tty1 y pregunta primero el idioma:
   `1` English (predeterminado) o `2` Espanol. Todos los textos y las
   confirmaciones usan el idioma elegido.

### Que hace
- Detecta el disco completo del medio de arranque y copia la zona ISO completa
  con `dd` en otra memoria USB o en un disco interno.
- Crea la particion FAT32 `MSXMEDIA` (datos) y, si se elige, la particion ext2
  `msxpersistence` (persistencia).
- El medio desde el que se arranca nunca puede ser el destino.

### Destino y particiones
- **Memoria USB extra:** la persistencia es opcional. `MSXMEDIA` usa el 60% del
  espacio por defecto (o el tamano indicado) y se reserva espacio para la
  persistencia si se crea.
- **Disco interno:** muestra un aviso explicito de que se borrara todo su
  contenido; hay que escribir `ERASE ALL` en ingles o `BORRAR TODO` en espanol y
  despues `YES`/`SI`. La persistencia `msxpersistence` (ext2, 35% del espacio
  util) se crea por defecto. Tanto la persistencia como `MSXMEDIA` (FAT32, 60%
  por defecto) se pueden ajustar y siempre se reservan al menos 1024 MiB para
  `MSXMEDIA`.
- **Tamanos:** se aceptan `700M`, `1G`, `2.5G`, `10G`, etc. (`1G` = `1024M`).

> **AVISO — destructivo:** escribir en una unidad borra su tabla de particiones y
> todo su contenido actual. Preparar una unidad interna equivale a destruir su
> contenido actual; haz copia de seguridad antes y usala solo cuando todo el
> disco sea prescindible.

## Arranque
- Arranca en BIOS legacy (syslinux) y en UEFI de 32 bits IA32 (GRUB); Secure
  Boot debe estar DESACTIVADO. La mayoria de placas Socket 478 no tienen UEFI,
  asi que lo habitual es BIOS
- Menu de texto tradicional, sin tema: autoarranque a los 5 segundos en la
  entrada "MSXCore x86 Live"; la segunda entrada es "MSXCore x86 Live (safe mode)"
- systemd inicia `msx-kiosk.service` -> Xorg + openbox + openMSX fullscreen
- Si la sesion grafica se cierra, el servicio la reinicia sola

## Maquina MSX por defecto
- Arranca en la maquina predeterminada guardada en
  `MSXMEDIA/SYSBIOS/default-machine.txt`, o en **MSX1** (`C-BIOS_MSX1`) si no
  hay una eleccion valida. Si la maquina predeterminada falla al arrancar, se
  prueba `C-BIOS_MSX1`
- **F8** o la **tecla Windows/Start** abren el menu rapido: General Menu /
  MSX1 / MSX2 / MSX2+ / MSX turbo R / Reset MSX / Close menu, ademas de
  `Default: ...` (selector de maquina predeterminada). La maquina
  predeterminada activa se marca como `[default]`. Si hay maquinas extra en
  `MSXMEDIA/SYSBIOS/machines` o extensiones en `MSXMEDIA/SYSBIOS/extensions`
  aparecen ademas `More machines (N)...` y `More extensions (N)...`, que abren
  submenus con sus listas (las de MSXMEDIA marcadas como `[MSXMEDIA]`); la
  lista se genera al abrir el submenu y `Back` (o la tecla B) regresa al menu
  F8
- **Default: ...** abre el submenu *Default machine* con todas las maquinas
  listadas en F8 (las integradas MSX1, MSX2, MSX2+ y MSX turbo R, y las de
  SYSBIOS) y la actual marcada `[default]`. Al elegir una se guarda
  `MSXMEDIA/SYSBIOS/default-machine.txt` (se usa en el siguiente arranque de
  openMSX) y se actualizan las marcas; elegir *MSX1* ahi restaura
  `C-BIOS_MSX1`. En un live volatil el menu muestra `Default: <id> (session)`
  y *Default machine (not persistent)*
- La barra de menu completa de openMSX 19.1 (Machine, Media, ...) aparece al
  mover el raton a la parte superior de la pantalla
- openMSX arranca con `scanline 0` (sin scanlines) para una imagen de pixel
  limpia; el resto de ajustes de video de openMSX quedan por defecto

Perfiles disponibles (C-BIOS 0.38, maquinas internacionales oficiales a 60 Hz):
- `C-BIOS_MSX1` (por defecto): MSX1, 64 kB RAM, TMS9929A, BASIC 1.0
- `C-BIOS_MSX2`: MSX2, 512 kB RAM, V9938, RTC, BASIC 2.0
- `C-BIOS_MSX2+`: MSX2+, 512 kB RAM, V9958, RTC, MSX-MUSIC, ROM Kanji,
  BASIC 3.0
- `C-BIOS_MSXturboR`: MSX turbo R, R800 y Z80, 512 kB RAM, V9958, RTC, PCM,
  MSX-MUSIC, MSX-MIDI, ROM Kanji, WD2793 con MSX-DOS 2 / Disk BASIC 2,
  BASIC 4.0

Extensiones opcionales de C-BIOS 0.38 instaladas en
`/home/msx/.openMSX/share/extensions/`:
- `C-BIOS_Disk` y `C-BIOS_Disk_2drives`: controladora WD2793 con una o dos
  disqueteras para maquinas sin unidad de disco integrada
- `C-BIOS_MSX-DOS2`: cartucho MSX-DOS 2 para maquinas con disquetera y al
  menos 128 kB de RAM
- `C-BIOS_MSX-MUSIC`: cartucho MSX-MUSIC (compatible FM-PAC con 8 kB SRAM)

El turbo R ya incluye la disquetera, MSX-DOS 2 y MSX-MUSIC. Todos los perfiles
usan firmware libre y no incluyen ROMs propietarias. Las licencias estan en
`/home/msx/.openMSX/share/licenses/`. Se pueden cargar otras maquinas desde la
carpeta `SYSBIOS` de la particion de medios (ver mas abajo).

## Teclas y consola
- **F8** o la **tecla Windows/Start**: menu rapido; **General Menu** (primera
  opcion) abre el menu principal de openMSX (Machine, Media, Settings, ...)
- Teclado en **English (US, intl., with dead keys)** en Xorg y en consola:
  tildes y enie mediante teclas muertas
- **F10**: consola de openMSX
- **Ctrl+Alt+F2**: consola del sistema (tty2), usuario `msx`, contrasena `msxcore`
- `sudo` sin contrasena
- **Alt+F4**: desactivado a proposito; no cierra openMSX (evita perder el kiosco)

El kiosco de tty1 lo lanza `msx-kiosk.service` (entra en conflicto con
`getty@tty1`). Las consolas tty1-tty6 **no tienen autologin**: el parametro
`noautologin` del cmdline desactiva el autologin que live-config crearia por
defecto, de modo que tty2 pide usuario y contrasena con normalidad.

## Paquetes del sistema (apt)
La imagen incluye **apt** con los mirrors de Debian configurados y **Synaptic**
(`synaptic`) como gestor grafico de paquetes, ademas de **NetworkManager**
(`network-manager`, `network-manager-gnome`, `wpasupplicant`, `rfkill`) para
conectar el equipo. NetworkManager se inicia al arrancar y gestiona las tarjetas
cableadas, Wi-Fi y de otro tipo; a ifupdown solo le queda loopback.

- **Consola (recomendado para apt):** `Ctrl+Alt+F2`, usuario `msx`, contrasena
  `msxcore`. La red cableada se conecta automaticamente por DHCP. Para Wi-Fi usa
  `sudo nmtui` (o `nmcli`) y despues actualiza e instala paquetes:

      sudo apt update
      sudo apt install <paquete>
      sudo apt upgrade

  El primer `apt update` es necesario porque la imagen se genera sin indices de
  APT (`--apt-indices false`).
- **Herramientas graficas:** pulsa **F11** para salir de pantalla completa en
  openMSX y haz clic derecho en el escritorio; el menu de Openbox incluye
  *Synaptic Package Manager* y *Network Connections*. Sus lanzadores usan `sudo`
  sin contrasena para el usuario `msx`.
- **Persistencia:** los paquetes instalados y los cambios de APT solo se
  conservan si existe la particion `msxpersistence` (ver
  [Persistencia](#persistencia-opcional-en-el-usb)); si no, duran solo la sesion
  actual. Para usar la persistencia de forma eficiente se recomienda
  preferentemente un dispositivo USB 3 o superior; sin persistencia se puede
  usar cualquier dispositivo USB.

## Sonido
Al arrancar, el mezclador del sistema (ALSA) se pone al **100 %** y sin
silencio: en equipos antiguos el nivel inicial deja el sonido casi inaudible y
el kiosco no tiene control de volumen. openMSX mantiene su propio volumen en
el valor por defecto (**75 %**); se puede cambiar desde la consola de openMSX
(F10) con `set volume <0-100>`.

## Particion de medios (MSXMEDIA)
La imagen para USB (`msxcore-live-x86.img`) incluye una particion FAT32 con etiqueta
`MSXMEDIA` que se monta al arrancar en `/home/msx/msx-media`. Al inicio se
borran las carpetas **vacias** que hayan dejado memorias USB de ejecuciones
anteriores; se conservan `ROM`, `CAS`, `DSK`, `UTILES`, `SYSBIOS`, las
carpetas con contenido y las de memorias conectadas en ese momento. Desde
Windows, macOS o Linux aparece como una unidad normal con estas carpetas:

    ROM/    CAS/    DSK/    UTILES/    SYSBIOS/    LOCALDISK/

Copia ahi las ROMs de cartucho, las cintas (CAS) y los discos (DSK) y estaran
disponibles en openMSX desde el menu **Media**. Al ser FAT32 se puede escribir
desde cualquier sistema operativo. En Windows aparece como una unidad mas; si
no se le asigna letra automaticamente, asignala desde Administracion de discos.

### Gestor web (MSXMEDIA)
`msxweb.service` ejecuta `/usr/local/bin/msxweb.py` (Flask + Waitress) en el
puerto 80 como usuario `msx`; `avahi-daemon` publica el equipo como
`msxcore.local`. Abre una de estas direcciones desde cualquier dispositivo de
la misma red:

- `http://msxcore.local/` (mDNS/Avahi)
- `http://<IP-del-equipo-MSXCore>/`

Usa autenticacion basica HTTP con usuario `msx` y contrasena `msxcore`. El
gestor web permite listar, subir, descargar, renombrar, borrar y crear
carpetas, y editar ficheros de texto pequenos dentro de
`/home/msx/msx-media`. Rechaza rutas fuera de esa carpeta y enlaces simbolicos
que escapen de ella. Solo esta protegido con autenticacion basica por HTTP sin
cifrar, asi que usalo solo en una red local de confianza; las credenciales se
pueden cambiar con un drop-in de systemd para `MSXWEB_PASSWORD` en
`msxweb.service` (se conserva con `msxpersistence`). Los cambios en los
ficheros de MSXMEDIA se escriben en la particion USB, por lo que estan
disponibles en openMSX y permanecen en la memoria.

### Maquinas y extensiones MSX alternativas (SYSBIOS)
`SYSBIOS/` contiene datos de usuario de openMSX y sus ROMs, para anadirlos
desde MSXMEDIA (USB en el sistema live o carpeta local en el sistema
instalado):

    SYSBIOS/machines/       ficheros XML de maquina (*.xml) y subcarpetas opcionales
    SYSBIOS/extensions/     ficheros XML de extension (*.xml) y subcarpetas opcionales
    SYSBIOS/systemroms/     ficheros ROM usados por maquinas y extensiones
    SYSBIOS/README.TXT      instrucciones (ingles y castellano)

Copia el XML de la maquina en `SYSBIOS/machines/` y sus ROMs en
`SYSBIOS/systemroms/` (se permiten subcarpetas; openMSX localiza las ROMs por
su SHA-1). Si el XML usa rutas relativas, copia tambien su subcarpeta dentro
de `SYSBIOS/machines/`. Para anadir una extension, copia su XML en
`SYSBIOS/extensions/` y su ROM, si la necesita, en `SYSBIOS/systemroms/`.
Despues reinicia openMSX o el equipo: las maquinas aparecen en el submenu
**F8 -> More machines...**, las extensiones en **F8 -> More extensions...**,
y ambas tambien en la barra de menu superior y en la consola de openMSX.
Al arrancar, `/usr/local/bin/msx-sysbios` enlaza `SYSBIOS/machines/*.xml`,
`SYSBIOS/extensions/*.xml` (y sus subcarpetas) en `~/.openMSX/share/machines/`
y `~/.openMSX/share/extensions/`, y `SYSBIOS/systemroms/` en
`~/.openMSX/share/systemroms/SYSBIOS`. En el sistema instalado tambien se lee
`USB-MSXMEDIA/SYSBIOS` como respaldo de menor prioridad.
`SYSBIOS/default-machine.txt` guarda la maquina predeterminada opcional: una
linea con su ID exacto, por ejemplo `RainBIOS_MSX1` (sufijo `.xml` opcional,
se ignoran lineas vacias y comentarios `#`; maximo 64 caracteres, letras y
digitos ASCII, `+`, `_`, `.` y `-`, nunca una ruta ni codigo). Se lee primero el
fichero local y `USB-MSXMEDIA/SYSBIOS/default-machine.txt` es el respaldo del
sistema instalado. Si falta, es invalido o la maquina no esta disponible se
anota en `~/openmsx.log` y se usa `C-BIOS_MSX1`. El submenu F8 *Default: ...*
crea o reemplaza el fichero local. Es persistente en sistemas instalados y en
live con persistencia de live-boot o con la particion USB `MSXMEDIA`
escribible; si no, el menu lo marca como `(session)`.

Ejemplo incluido: **RainBIOS MSX1** (firmware libre BSD-3-Clause,
https://github.com/salvogendut/rainbios) en
`SYSBIOS/machines/RainBIOS_MSX1.xml` y `SYSBIOS/systemroms/rainbios_msx1.rom`;
aparece en **F8 -> More machines...** como `RainBIOS MSX1` `[MSXMEDIA]` y
sirve de plantilla para anadir otras maquinas (licencia en
`SYSBIOS/RainBIOS-LICENSES.txt`). El mismo ejemplo e instrucciones se incluyen
en las tres variantes de MSXCore.

## Dispositivos USB externos
Cualquier otra memoria USB (vfat/exfat/ntfs/ext2-4), con o sin tabla de
particiones, que se conecte antes o despues del arranque se monta sola como
una carpeta dentro de `/home/msx/msx-media`, usando el nombre de su etiqueta
(o `sdb1` si no tiene). Un pendrive etiquetado `JUEGOS` aparece en
`/home/msx/msx-media/JUEGOS`, junto a `ROM`, `CAS`, `DSK`, `UTILES` y
`SYSBIOS`, y se puede abrir desde el menu **Media** de openMSX. Si la
etiqueta coincide con una de esas carpetas se monta como `USB-<etiqueta>`
para no taparlas, y si hay varias memorias con la misma etiqueta se numeran
(`JUEGOS-2`, `JUEGOS-3`, ...). Al desconectar la memoria se desmonta y la
carpeta vacia desaparece.

NTFS se monta con `ntfs-3g` (el kernel i386 de Debian 12 no trae el modulo
`ntfs3`). Si Windows dejo el volumen sucio o hibernado, el montaje se reintenta
en solo lectura a los 6 s para poder usar igualmente sus ROMs y discos.

Solo se consideran dispositivos USB. Se excluyen la particion `msxpersistence`
(y la antigua `persistence`; las gestiona live-boot), `MSXMEDIA` (se monta en
la raiz de `msx-media`) y la particion EFI (tipo 0xEF / GUID EFI).

## Grabar el USB o una unidad interna
`msxcore-live-x86.img` es la imagen para memoria USB y **no incluye el instalador de
Debian**: es solo el sistema live con la particion de medios.

**Via principal: MSXCore WinStaller (Windows) o MSXCore LinuxStaller (Linux).**
Ambas herramientas preparan memorias USB de arranque y unidades internas a partir de
la imagen oficial: escriben el area ISO/EFI y regeneran una particion FAT32 `MSXMEDIA`
nueva (1.024 MiB por defecto, 128-32.768 MiB personalizado) con el arbol SYSBIOS
completo. Se publican en los
[releases de MSXCoreInstalers](https://github.com/msxcorelive/MSXCoreInstalers/releases):

- Windows: `MSXCore-WinStaller-x86.exe` (autocontenido, requiere permisos de
  administrador; se elige el disco destino en la GUI).
- Linux: `MSXCore-LinuxStaller-x86.AppImage` (portable y autocontenido; la escritura
  fisica se eleva con `pkexec` o se muestra el comando `sudo` exacto).
- Persistencia opcional: activa la opcion **sistema persistente** en cualquiera de
  las dos herramientas para anadir automaticamente la particion ext2 `msxpersistence`
  (ver abajo).

> **AVISO — destructivo:** escribir en una unidad borra su tabla de particiones y todo
> su contenido actual. **Preparar una unidad interna equivale a destruir su contenido
> actual** (particiones, sistema operativo y datos). Las unidades internas estan
> deshabilitadas por defecto en ambas herramientas, exigen una confirmacion explicita
> de aviso y el disco de sistema/arranque nunca se puede seleccionar ni escribir. Haz
> copia de seguridad antes y usa una unidad interna solo cuando todo el disco sea
> prescindible (por ejemplo, un equipo dedicado a MSXCore).

La propia ISO tambien incluye un instalador integrado en el menu de arranque
para USB y discos internos (modo texto, bilingue y sin herramientas externas);
consulta [Instalador integrado en el menu de arranque](#instalador-integrado-en-el-menu-de-arranque-grubsyslinux).

Alternativa manual (sobrescribe todo el contenido de la memoria):

- Linux: `sudo ./tools/flash-usb.sh /dev/sdX`
  (o `sudo dd if=msxcore-live-x86.img of=/dev/sdX bs=4M status=progress conv=fsync`)
- Windows: Rufus en modo DD o Win32DiskImager, eligiendo `msxcore-live-x86.img`
- Requiere una memoria de al menos 2 GB

`tools/make-usb-img.sh` genera la imagen a partir de la ISO; el tamano de la
particion de medios se ajusta con la variable `DATA_MB` (1 GB por defecto):

    sudo ./tools/make-usb-img.sh
    DATA_MB=2048 sudo ./tools/make-usb-img.sh

## Persistencia (opcional, en el USB)
La forma mas rapida es la opcion **sistema persistente** de WinStaller/LinuxStaller,
que crea y rellena la particion `msxpersistence` automaticamente.

Para anadirla a mano despues de grabar `msxcore-live-x86.img`:
1. Grabar `msxcore-live-x86.img` con `dd` o Rufus en modo DD (o usar el instalador
   sin la opcion de persistencia).
2. Crear otra particion con etiqueta `msxpersistence` (ext4).
3. Dentro crear `persistence.conf` con:

       / union

4. Los cambios del sistema se guardaran ahi.

La etiqueta debe ser exactamente `msxpersistence`; una particion antigua
etiquetada `persistence` ya no se usa (puede renombrarse con
`sudo e2label /dev/sdX4 msxpersistence`). Esta misma particion conserva los
paquetes instalados con `apt`/Synaptic y la configuracion de red.

> **Velocidad del USB:** para usar la persistencia de forma eficiente se
> recomienda preferentemente un dispositivo de alta velocidad (USB 3 o
> superior). Sin persistencia se puede usar cualquier tipo de dispositivo USB.

## Estructura del proyecto
    assets/machines/           perfiles de maquina de openMSX (C-BIOS 0.38, 60 Hz)
    assets/extensions/         perfiles de extension de openMSX (C-BIOS 0.38)
    assets/systemroms/         ROMs de firmware libre (C-BIOS 0.38)
    assets/licenses/           licencias del firmware libre
    assets/msxmedia/           README.TXT y LEEME.TXT superiores de MSXMEDIA
    assets/sysbios/            README de SYSBIOS (bilingue) y ejemplo RainBIOS
    assets/scripts/            menu F8 de openMSX y msx-sysbios.sh
    assets/udev/               reglas de automontaje USB
    assets/usb/                scripts de montaje de memorias USB
    assets/web/                gestor web (msxweb.py) y su icono
    assets/bootloaders/        plantilla del menu de syslinux (BIOS)
    assets/installer/          instalador en modo texto (entrada de GRUB/syslinux)
    vendor/openmsx19/          tarball del codigo fuente de openMSX 19.1
    config/package-lists/      listas de paquetes del sistema
    config/hooks/live/         hooks de personalizacion del chroot
    config/includes.chroot/    archivos que se copian tal cual a la imagen
    config/bootloaders/        menus de arranque (syslinux y grub)
    .github/workflows/         compilacion en GitHub Actions (build-iso.yml, sync-winstaller.yml, sync-linuxstaller.yml)
    setup-msx.sh               genera/regenera config/ y los hooks
    build-msx.sh               compila la ISO (resultado en build.log)
    tools/                     verificacion, pruebas en QEMU y utilidades USB
    cache/                     cache de paquetes de live-build
    msxcore-live-x86.img             imagen para USB (generada)
    msxcore-live-x86.iso             ISO hibrida (generada)

`chroot/` y `binary/` son directorios intermedios de live-build. No se
conservan en el proyecto limpio: el siguiente `build-msx.sh` los recrea a
partir de `cache/`.

`README.md` (ingles) es la documentacion principal; `README.es.md` es la
version en espanol. Ambos son ficheros normales del repositorio, no los
regenera ningun script.

## Compilacion
Requisitos: un host amd64 (WSL2 Ubuntu/Debian, Debian 12/13 o el runner de
GitHub) con emulacion IA32 activada, root, ~8 GB libres mas ~2 GB durante la
compilacion de openMSX, y conexion a Internet la primera vez. `setup-msx.sh`
instala las dependencias (xorriso, squashfs-tools, mtools, dosfstools,
qemu-system-x86, grub-efi-ia32-bin, socat, imagemagick, etc.) y el `live-build`
de Debian 13 (el de Ubuntu no soporta UEFI). No hace falta un toolchain de 32
bits: el chroot i386 se ejecuta nativamente sobre el kernel amd64.

    sudo ./setup-msx.sh              # dependencias + config/
    sudo ./build-msx.sh              # compila la ISO (log en build.log)
    sudo ./tools/make-usb-img.sh     # genera msxcore-live-x86.img + .sha256

Para publicar esos ficheros como release de GitHub (necesita la CLI `gh`
autenticada):

    ./tools/publish-release.sh

### openMSX 19.1 desde fuente
El hook `config/hooks/live/0051-openmsx19.hook.chroot` verifica el SHA-256 de
`vendor/openmsx19/openmsx-19.1.tar.gz`, instala las dependencias de compilacion
(g++, SDL2, SDL2_ttf, Tcl 8.6, libpng, zlib, GLEW, Ogg/Vorbis/Theora, ALSA),
compila e instala openMSX en `/opt/openMSX` (con el enlace
`/usr/local/bin/openmsx`), comprueba que `openmsx --version` informa de 19.1 y
despues purga el compilador y las cabeceras para que no acaben en la imagen.
Las bibliotecas de ejecucion ya forman parte de la lista de paquetes.

## Cache y recompilacion
`cache/` conserva lo necesario para recompilar sin volver a descargar:

    cache/packages.bootstrap/          paquetes del debootstrap
    cache/packages.chroot/             paquetes del sistema live
    cache/packages.binary/             paquetes de la fase binary
    cache/bootstrap/ (o .tar)          arbol base de debootstrap
    cache/contents.chroot/             cache de listas de ficheros
    vendor/openmsx19/                  tarball de openMSX 19.1

El build descarga a traves de `apt-cacher-ng` (127.0.0.1:3142) y restaura
estas caches, de modo que un rebuild no vuelve a descargar los paquetes ya
cacheados. Desde cero (sin `chroot/` ni `binary/`) tarda unos 20-30 minutos, la
mayor parte compilando openMSX.

`apt-cacher-ng` es opcional: si no esta escuchando, `build-msx.sh` aparta
`config/apt/apt.conf` y compila con los mirrors directos de Debian;
`setup-msx.sh` detecta lo mismo y configura `lb config` igual.

## Pruebas en QEMU
    ./tools/ver-iso.sh                  # valida la ISO sin arrancarla
    ./tools/test-iso.sh bios            # arranca la ISO en QEMU (BIOS, i386)
    ./tools/test-iso.sh uefi            # arranca la ISO en QEMU (UEFI IA32)
    ./tools/test-iso.sh stop            # detiene la instancia de prueba
    ./tools/ci-boot-test.sh bios|uefi   # sin pantalla: falla si openMSX no arranca
    ./tools/test-usb.sh bios|uefi       # prueba msxcore-live-x86.img como USB
    ./tools/test-usb-hotplug.sh plug    # monta un pendrive JUEGOS
    ./tools/test-usb-hotplug.sh unplug  # lo desconecta y verifica la limpieza
    FSTYPE=ntfs ./tools/test-usb-hotplug.sh plug   # igual con un pendrive NTFS
    sudo -E ./tools/ci-ntfs-test.sh     # sin pantalla: NTFS montaje/lectura/escritura + desenchufe

Las pruebas UEFI necesitan el firmware `ovmf-ia32`
(`OVMF32_CODE_4M.fd`); las de BIOS no necesitan nada extra. Las capturas y el
OCR de las pruebas quedan en `.test/`.

Las pruebas usan `-cpu core2duo` (una CPU de la epoca de 32 bits: SSE4.1, sin
AVX2) a proposito: con `-cpu max`, llvmpipe elige sus rutas AVX2 y el TCG de
QEMU emula mal `vpgatherdd`, asi que `swrast_dri.so` se cae con SIGSEGV dentro
de la VM. El hardware real Socket 478 tampoco tiene AVX2. Se puede cambiar con
`QEMU_CPU=...`.

Si el repo esta en una unidad de Windows (`/mnt/c/...` en WSL), QEMU no puede
crear ahi su socket UNIX. Manda la salida de las pruebas a un sistema de
ficheros Linux con `MSX_TEST_DIR=$HOME/msx-test ./tools/test-iso.sh bios`. Si
`msxcore-live-x86.img` esta en otra ruta, indicala con
`IMG=/ruta/a/msxcore-live-x86.img`.

`tools/ci-boot-test.sh` es la version sin pantalla que usa el workflow
**Boot test**: descarga la ISO del ultimo Release, la arranca en QEMU, espera a
que el kiosco lance openMSX y despues a que la pantalla muestre de verdad la
imagen del MSX (una pantalla negra falla); tambien falla si openMSX se cae.
Detiene cualquier QEMU que haya quedado de una prueba anterior para que solo
una VM compita por la CPU. Ademas sube el log serie y una captura. Se lanza
desde la pestana Actions eligiendo `bios` o `uefi`.

`tools/ci-ntfs-test.sh` es la prueba NTFS sin pantalla que usa el workflow
**Build ISO**: arranca `msxcore-live-x86.img` en QEMU, entra en tty2 con el teclado
virtual, conecta en caliente un pendrive NTFS etiquetado `JUEGOS`, comprueba
el montaje, lee `TEST.TXT`, escribe `ESCRITO.TXT`, sincroniza, lo desconecta y
verifica en el host que lo escrito persiste y que la carpeta `JUEGOS`
desaparece de `MSXMEDIA`. Necesita root y `tesseract-ocr`/`ntfs-3g`
(`mkfs.ntfs`, `ntfscp`, `ntfscat`, `ntfsls`).

## Compilacion en GitHub Actions
`.github/workflows/build-iso.yml` compila la ISO y la imagen USB en un runner
`ubuntu-24.04` (es una VM completa, con root, `mount` y `mtools`, y el kernel
amd64 ejecuta el chroot i386 de forma nativa). No hace falta apt-cacher-ng:
`setup-msx.sh` detecta que el proxy no escucha y usa los mirrors directos de
Debian.

1. En GitHub: pestana **Actions** -> *Build ISO* -> **Run workflow**.
2. Entradas del workflow:
   - `data_mb`: tamano de la particion `MSXMEDIA` del `.img` (1024 por defecto)
   - `publish`: crear un Release con los artefactos (marcado por defecto)
   - `boot_test`: arrancar la ISO en QEMU antes de publicar y fallar si openMSX
     no llega a arrancar (marcado por defecto)
   - `ntfs_test`: arrancar la imagen USB en QEMU y verificar el montaje en
     caliente de NTFS, lectura, escritura y limpieza al desconectar (marcado
     por defecto)
3. El job tarda unos 25 minutos: descarga ~500 MB de paquetes de Debian y
   compila openMSX 19.1.
4. Resultados:
   - **Release** con tag `live-AAAAMMDD-HHMMSS`: `msxcore-live-x86.iso`,
     `msxcore-live-x86.img`, `msxcore-live-x86.img.sha256` y `build.log`
   - **Artefacto** `msxcore-live-x86-iso` con la ISO y el log, que caduca a los
     7 dias (el Release no caduca)
   - **Artefacto** `boot-test` con el log serie y una captura de la VM
   - **Artefacto** `ntfs-test` con el log serie de la prueba NTFS y las capturas OCR
   - resumen del job con los `sha256sum` y el final de `build.log`

Todos los pasos son scripts, asi que los mismos comandos funcionan en local y
el workflow solo los orquesta:

    sudo ./setup-msx.sh
    sudo ./build-msx.sh
    sudo env DATA_MB=1024 ./tools/make-usb-img.sh
    ./tools/ver-iso.sh
    ./tools/publish-release.sh

En un repositorio publico los minutos de Actions son gratuitos, asi que cada
compilacion no tiene coste.

### Sincronizacion diaria de instaladores
`.github/workflows/sync-winstaller.yml` se ejecuta todos los dias a las 05:00 UTC
y `.github/workflows/sync-linuxstaller.yml` todos los dias a las 05:15 UTC
(ambos se pueden lanzar a mano desde la pestana Actions). Revisan los Releases
publicados de
[msxcorelive/MSXCoreInstalers](https://github.com/msxcorelive/MSXCoreInstalers)
y, por cada release de WinStaller o LinuxStaller construido a partir de una
imagen `MSXCore_x86`, resuelven el tag de imagen origen desde los metadatos del
release y copian los assets que correspondan al Release `live-*` de ese tag en
este repositorio, **solo si el asset no existe ya**:

- WinStaller: `MSXCore-WinStaller-x86.exe` y su `.sha256`.
- LinuxStaller: `MSXCore-LinuxStaller-x86.AppImage` y su `.AppImage.sha256`.

Los archivos `BUILD-INFO-*.txt` no se publican ni se sincronizan.

Ambos workflows leen releases publicos de MSXCoreInstalers y escriben en este
repositorio con su propio `GITHUB_TOKEN`; no hace falta PAT.

### Quien puede lanzar la compilacion
El workflow solo tiene `workflow_dispatch`, y GitHub exige **permiso de
escritura** en el repositorio para arrancarlo. Quien visita el repositorio
publico puede ver el historial de ejecuciones y descargar los releases, pero
el boton *Run workflow* le aparece desactivado y la API responde 403/404.

- Solo el propietario y los colaboradores con Write del repositorio pueden
  lanzarlo.
- Cualquiera puede hacer un fork del repositorio y ejecutar el mismo workflow
  en su fork, con sus propios minutos de Actions.
- Los artefactos de los Releases son publicos y los descarga cualquiera, sin
  cuenta.
- No hay disparador `push` ni `pull_request`, asi que no se ejecuta codigo de
  forks en este repositorio.

### Codespace en lugar de Actions
Un Codespace normal **no** puede ejecutar `lb build`: el contenedor no es
privilegiado y live-build necesita montar `/proc`, `/sys` y `/dev/pts`; solo
funcionaria con un contenedor Docker privilegiado. En cambio
`tools/make-usb-img.sh` si funciona sin privilegios (usa mtools con
desplazamiento, sin `loop` ni `mount`).

### Scripts y bits de ejecucion
Los `.sh`, los hooks y los scripts de `config/includes.chroot/` se guardan con
modo `100755`. Si se anaden desde Windows, git no ve el permiso (drvfs da 777
a todo) y el workflow falla con `Permission denied`, o live-build ignora el
hook. Hay que marcarlos a mano:

    git update-index --chmod=+x ruta/al/script.sh

## Nota legal
openMSX es software libre distribuido bajo licencia GPL. Los nombres y
marcas de las maquinas MSX pertenecen a sus respectivos titulares.

MSXCore Live no incluye ficheros BIOS/ROM propietarios de MSX. Los perfiles
integrados usan solo firmware libre:

- C-BIOS 0.38 (https://cbios.github.io/), maquinas internacionales oficiales a
  60 Hz `C-BIOS_MSX1`, `C-BIOS_MSX2`, `C-BIOS_MSX2+` y `C-BIOS_MSXturboR`, sus
  cuatro extensiones (`C-BIOS_Disk`, `C-BIOS_Disk_2drives`,
  `C-BIOS_MSX-DOS2`, `C-BIOS_MSX-MUSIC`) y las ROMs asociadas, bajo la
  licencia C-BIOS (BSD 2-Clause).
- Datos de fuente Kanji en `cbios_kanji.rom`: Shinonome 0.9.11 (dominio
  publico) y glifos propios bajo BSD 2-Clause, ver `C-BIOS-KANJI-LICENSE.txt`.

Los textos completos de las licencias se copian en la imagen en
`/home/msx/.openMSX/share/licenses/` y estan en el repositorio en
`assets/licenses/`. Las ROMs y definiciones de maquina que anadas por tu
cuenta en la carpeta `SYSBIOS/` de `MSXMEDIA` son responsabilidad tuya.
