Licenses and provenance of the free firmware included in MSXCore Live
====================================================================

MSXCore Live does not include proprietary MSX ROMs. The two built-in
machine profiles use free firmware:

MSX1 profile: MSX1_MSXCore
  Firmware: zerobas MSX1 BASIC (https://github.com/andete/zerobas)
  Source archive: zerobas-openmsx.zip (nightly build, built from b625d81)
  ROMs (in assets/systemroms/):
    zerobas-main-eu.rom   SHA-1 09bbda46c5855923f9912a96f7f57228f9093f27
    cbios_logo_msx1.rom   SHA-1 427e9f97c0db5648a591506c764c6d233ad4719d
    sub.rom               SHA-1 c9a544be86a77b3f5b9409aa9019641627b356a4
  Licenses:
    zerobas-LICENSE.txt        BSD 2-Clause, Copyright (c) 2026 Joost Yervante Damad
    zerobas-LICENSE-C-BIOS.txt C-BIOS parts included in the main ROM
    zerobas-README.txt         original zerobas package notes

MSX2 profile: MSX2_MSXCore
  Firmware: C-BIOS 0.29, MSX2 EU machine definition and ROMs
  Source: openMSX 19.1 tarball, Contrib/cbios/
  ROMs (in assets/systemroms/):
    cbios_main_msx2_eu.rom SHA-1 d6aad8b5f84fe1dcd3f9018b81aa0ff3e30e4886
    cbios_logo_msx2.rom    SHA-1 d4e5b98ce23573669fb44447582d656e390791c0
    cbios_sub.rom          SHA-1 2fcb40413e7d373f0f2dbdc815ce18746ddf3684
  License:
    C-BIOS-README.txt      C-BIOS 0.29 notice and BSD-style license text

The license files are copied into the image under
/home/msx/.openMSX/share/licenses/.
