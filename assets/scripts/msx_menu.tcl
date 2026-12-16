namespace eval msxmenu {}

proc msxmenu::open {} {
    set items [list "General Menu" "MSX1 zerobas (default)" "MSX2 C-BIOS" "Reset MSX" "Close menu"]
    set def {
        execute msxmenu::action
        font-size 12
        border-size 4
        width 340
        xpos 80
        ypos 80
        header { text "MSXCore Live" font-size 18 post-spacing 8 }
    }
    osd_menu::do_menu_open [osd_menu::prepare_menu_list $items 10 $def]
}

proc msxmenu::action {item} {
    osd_menu::menu_close_all
    switch -- $item {
        "General Menu"          { main_menu_toggle }
        "MSX1 zerobas (default)" { machine MSX1_MSXCore }
        "MSX2 C-BIOS"            { machine MSX2_MSXCore }
        "Reset MSX"             { reset }
    }
}

bind F8 msxmenu::open
# En openMSX la tecla Windows/Start es LSUPER/RSUPER. META solo es el
# modificador que se usa en combinaciones (META+Q, etc.).
bind LSUPER msxmenu::open
bind RSUPER msxmenu::open
