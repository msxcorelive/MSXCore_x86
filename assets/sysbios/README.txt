Alternative MSX machines (BIOS/ROMs)
====================================

This folder lets you load user-defined MSX machines (for example, machines
with free BIOS/ROMs or ROMs from your own collection) from the openMSX menu.

Layout:
  machines/     openMSX machine definition files (*.xml)
  systemroms/   ROMs used by those machines (openMSX finds them by SHA-1)

How to add a machine:
1. Copy the machine XML (for example MyMSX.xml) into machines/.
   If the XML uses relative paths (for example <filename>MyMSX/rom.rom</filename>),
   also copy that subfolder inside machines/.
2. Copy the ROM files into systemroms/ (subfolders are allowed; openMSX
   locates them by the SHA-1 listed in the XML).
3. Restart openMSX or the computer. The added machines appear in openMSX:
   F8 -> General Menu -> Hardware... -> Change Machine...
   (or from the top menu bar).

The machines built into MSXCore Live (MSX2 C-BIOS and MSX1 zerobas) already
include their free ROMs in the system; you do not need to add anything here
for them.

For example, zerobas also publishes a disk-drive variant
(zerobas_MSX1_disk.xml with disk.rom), and C-BIOS has MSX1 and MSX2+
variants. You can copy their XML and ROMs here (with their licenses) to load
them from the menu.
