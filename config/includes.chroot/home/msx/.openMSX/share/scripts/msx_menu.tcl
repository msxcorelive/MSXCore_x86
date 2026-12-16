namespace eval msxmenu {}

proc msxmenu::open {} {
    set items [list "General Menu" "MSX2 C-BIOS (default)" "MSX1 zerobas" "Reset MSX" "Close menu"]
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
        "MSX2 C-BIOS (default)" { machine MSX2_MSXCore }
        "MSX1 zerobas"          { machine MSX1_MSXCore }
        "Reset MSX"             { reset }
    }
}

bind F8 msxmenu::open
# En openMSX la tecla Windows/Start es LSUPER/RSUPER. META solo es el
# modificador que se usa en combinaciones (META+Q, etc.).
bind LSUPER msxmenu::open
bind RSUPER msxmenu::open
