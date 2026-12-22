# Menu F8 de MSXCore Live.
#
# El menu F8 mantiene sus entradas fijas (General Menu, MSX1 zerobas,
# MSX2 C-BIOS, Reset MSX, Close menu). La lista de maquinas extra se genera
# al abrir el submenu a partir de las configs que conoce openMSX: cualquier
# XML/ROM que el usuario copie en MSXMEDIA/SYSBIOS/machines aparece sin tocar
# el script. Las ~250 maquinas estandar de openMSX no se muestran.
namespace eval msxmenu {}

# Perfiles de MSXCore que siempre aparecen en el menu F8.
set ::msxmenu::builtin {MSX1_MSXCore MSX2_MSXCore}

# Configs de maquina que interesan en el menu: los perfiles de MSXCore y las
# maquinas de usuario/MSXMEDIA (enlazadas en ~/.openMSX/share/machines). Las
# maquinas estandar de openMSX (share/machines del sistema) se omiten.
proc msxmenu::machine_configs {} {
    set cfgs {}
    if {[llength [info commands osd_menu::get_filtered_configs]] > 0} {
        catch { set cfgs [osd_menu::get_filtered_configs machines] }
    } else {
        catch { set cfgs [openmsx_info machines] }
    }
    set out {}
    foreach cfg $cfgs {
        if {[msxmenu::is_user_machine $cfg]} { lappend out $cfg }
    }
    return [lsort -dictionary $out]
}

proc msxmenu::is_user_machine {cfg} {
    if {[lsearch -exact $::msxmenu::builtin $cfg] >= 0} { return 1 }
    set real [string tolower [msxmenu::config_path $cfg]]
    if {$real eq ""} { return 0 }
    if {[string match "*/.openmsx/share/machines/*" $real]} { return 1 }
    if {[string match "*/msx-media/sysbios/machines/*" $real]} { return 1 }
    return 0
}

# Sigue enlaces simbolicos (fichero o carpeta) hasta obtener una ruta real.
proc msxmenu::resolve_links {path} {
    for {set i 0} {$i < 8} {incr i} {
        set changed 0
        foreach p [list $path [file dirname $path]] {
            set link ""
            catch { set link [file readlink $p] }
            if {$link eq ""} { continue }
            if {[file pathtype $link] ne "absolute"} {
                set link [file join [file dirname $p] $link]
            }
            if {$p eq $path} {
                set path $link
            } else {
                set path [file join $link [file tail $path]]
            }
            set changed 1
            break
        }
        if {!$changed} { break }
    }
    return [file normalize $path]
}

# Ruta real (resolviendo enlaces) del XML o hardwareconfig.xml de una maquina.
proc msxmenu::config_path {cfg} {
    set path ""
    catch { set path [data_file machines/$cfg.xml] }
    if {$path eq "" || ![file exists $path]} {
        catch { set path [data_file machines/$cfg/hardwareconfig.xml] }
    }
    if {$path eq "" || ![file exists $path]} { return "" }
    return [msxmenu::resolve_links $path]
}

# 1 si la maquina viene de MSXMEDIA/SYSBIOS/machines (FAT: comparar sin caja).
proc msxmenu::from_sysbios {cfg} {
    set real [msxmenu::config_path $cfg]
    if {$real eq ""} { return 0 }
    return [string match "*/msx-media/sysbios/machines/*" [string tolower $real]]
}

# Texto que se muestra para una maquina: nombre, tipo/region y origen.
proc msxmenu::machine_label {cfg} {
    set name $cfg
    catch { set name [utils::get_machine_display_name_by_config_name $cfg] }
    if {$name eq ""} { set name $cfg }
    set type ""
    set region ""
    catch {
        set info [openmsx_info machines $cfg]
        if {[dict exists $info type]}   { set type [dict get $info type] }
        if {[dict exists $info region]} { set region [dict get $info region] }
    }
    set extra $type
    if {$region ne ""} {
        if {$extra ne ""} { append extra ", " }
        append extra [string toupper $region]
    }
    if {$extra ne ""} { append name " ($extra)" }
    if {[info exists ::default_machine] && $cfg eq $::default_machine} {
        append name " \[default\]"
    }
    if {[msxmenu::from_sysbios $cfg]} { append name " \[MSXMEDIA\]" }
    return $name
}

# Maquinas extra (de usuario o MSXMEDIA), sin los perfiles propios.
proc msxmenu::extra_machines {} {
    set out {}
    foreach cfg [msxmenu::machine_configs] {
        if {[lsearch -exact $::msxmenu::builtin $cfg] >= 0} { continue }
        lappend out $cfg
    }
    return $out
}

# Directorio de usuario de openMSX (donde msx-sysbios crea los enlaces).
proc msxmenu::user_share_dir {sub} {
    if {[info exists ::env(OPENMSX_USER_DATA)] && $::env(OPENMSX_USER_DATA) ne ""} {
        set base $::env(OPENMSX_USER_DATA)
    } else {
        set base [file join $::env(HOME) .openMSX share]
    }
    return [file join $base $sub]
}

# Extensiones de usuario enlazadas desde MSXMEDIA/SYSBIOS/extensions.
proc msxmenu::user_extensions {} {
    set out {}
    set dir [msxmenu::user_share_dir extensions]
    foreach f [lsort [glob -nocomplain -directory $dir *.xml]] {
        set real [msxmenu::resolve_links $f]
        if {[string match "*/msx-media/sysbios/extensions/*" [string tolower $real]]} {
            lappend out [file rootname [file tail $f]]
        }
    }
    return $out
}

proc msxmenu::open {} {
    # Menu F8 con el mismo diseno de siempre. Si hay maquinas o extensiones
    # extra en MSXMEDIA/SYSBIOS se anaden entradas que abren sus submenus.
    set items [list "@general" \
                    "machine:MSX1_MSXCore" "machine:MSX2_MSXCore"]
    set presentation [list "General Menu" \
                          "MSX1 zerobas (default)" "MSX2 C-BIOS"]
    set n [llength [msxmenu::extra_machines]]
    if {$n > 0} {
        lappend items "@more"
        lappend presentation "More machines ($n)..."
    }
    set ne [llength [msxmenu::user_extensions]]
    if {$ne > 0} {
        lappend items "@extensions"
        lappend presentation "More extensions ($ne)..."
    }
    lappend items "@reset" "@close"
    lappend presentation "Reset MSX" "Close menu"
    set def {
        execute msxmenu::action
        font-size 12
        border-size 4
        width 340
        xpos 80
        ypos 80
        header { text "MSXCore Live" font-size 18 post-spacing 8 }
    }
    dict set def presentation $presentation
    osd_menu::do_menu_open [osd_menu::prepare_menu_list $items 10 $def]
}

proc msxmenu::machines_menu {} {
    # Submenu con las maquinas de usuario/MSXMEDIA. "Back" (o la tecla B)
    # cierra este nivel y regresa al menu F8.
    set items {}
    set presentation {}
    foreach cfg [msxmenu::extra_machines] {
        lappend items "machine:$cfg"
        lappend presentation [msxmenu::machine_label $cfg]
    }
    lappend items "@back"
    lappend presentation "Back"
    set def {
        execute msxmenu::action
        font-size 12
        border-size 4
        width 340
        xpos 80
        ypos 80
        header { text "Available machines" font-size 16 post-spacing 6 }
    }
    dict set def presentation $presentation
    osd_menu::menu_create [osd_menu::prepare_menu_list $items 10 $def]
}

proc msxmenu::extensions_menu {} {
    # Submenu con las extensiones de usuario enlazadas desde MSXMEDIA.
    set items {}
    set presentation {}
    foreach name [msxmenu::user_extensions] {
        lappend items "extension:$name"
        lappend presentation "$name \[MSXMEDIA\]"
    }
    lappend items "@back"
    lappend presentation "Back"
    set def {
        execute msxmenu::action
        font-size 12
        border-size 4
        width 340
        xpos 80
        ypos 80
        header { text "Available extensions" font-size 16 post-spacing 6 }
    }
    dict set def presentation $presentation
    osd_menu::menu_create [osd_menu::prepare_menu_list $items 10 $def]
}

proc msxmenu::action {item} {
    # Los submenus se abren encima del F8; "@back" solo cierra ese nivel.
    if {$item eq "@more"} {
        msxmenu::machines_menu
        return
    }
    if {$item eq "@extensions"} {
        msxmenu::extensions_menu
        return
    }
    if {$item eq "@back"} {
        osd_menu::menu_close_top
        return
    }
    osd_menu::menu_close_all
    switch -glob -- $item {
        "@general" { main_menu_toggle }
        "@reset"   { reset }
        "@close"   { }
        "machine:*" {
            set cfg [string range $item 8 end]
            if {[catch {machine $cfg} err]} {
                catch { message "Could not load $cfg: $err" error }
            }
        }
        "extension:*" {
            set ext [string range $item 10 end]
            if {[catch {ext $ext} err]} {
                catch { message "Could not insert $ext: $err" error }
            }
        }
    }
}

bind F8 msxmenu::open
# En openMSX la tecla Windows/Start es LSUPER/RSUPER. META solo es el
# modificador que se usa en combinaciones (META+Q, etc.).
bind LSUPER msxmenu::open
bind RSUPER msxmenu::open
