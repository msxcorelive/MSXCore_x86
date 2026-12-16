zerobas for openMSX
===================

zerobas is a clean-room MSX1 BASIC: https://github.com/andete/zerobas

Install: copy the `share` folder of this archive into openMSX's user folder
(~/.openMSX on Linux and macOS, Documents/openMSX on Windows), merging it with
the `share` folder already there. Then choose a machine in openMSX:

  zerobas_MSX1        BASIC only
  zerobas_MSX1_disk   with a disk drive (insert a disk image as drive A;
                      test720.dsk in this archive has a few files on it)

or from a terminal:  openmsx -machine zerobas_MSX1

The prompt is `ZB` where a real MSX says `Ok`.

Licences: zerobas is BSD-2-Clause (LICENSE). The main ROM contains C-BIOS, BSD-2-Clause too
(LICENSE.C-BIOS). Built from b625d81.
