Licenses and provenance of the free firmware included in MSXCore
====================================================================

MSXCore does not include proprietary MSX ROMs. The four built-in
machine profiles use the official C-BIOS 0.38 machines and ROMs (60 Hz
international variants):

C-BIOS 0.38 source: https://cbios.github.io/
Official release archive: cbios-0.38.zip
SHA-256 of the archive: 1f86c67c73e152db02d66406cd6254a01cafa526a0a738f1593e4b4bc8b983fa

Machine profiles (in assets/machines/, copied to share/machines/):
  C-BIOS_MSX1.xml      MSX1, default machine
  C-BIOS_MSX2.xml      MSX2 (V9938, 512 KiB)
  C-BIOS_MSX2+.xml     MSX2+ (V9958, 512 KiB)
  C-BIOS_MSXturboR.xml MSX turbo R (R800, V9958, PCM, MSX-MUSIC, MIDI,
                       Kanji, WD2793 + MSX-DOS 2 / Disk BASIC 2, BASIC 4.0)

Extension profiles (in assets/extensions/, copied to share/extensions/):
  C-BIOS_Disk.xml         WD2793 disk controller (one drive)
  C-BIOS_Disk_2drives.xml WD2793 disk controller (two drives)
  C-BIOS_MSX-DOS2.xml     MSX-DOS 2 cartridge (MSXDOS2 mapper)
  C-BIOS_MSX-MUSIC.xml    MSX-MUSIC cartridge (FM-PAC compatible, 64 KiB)

ROMs (in assets/systemroms/, copied to share/systemroms/):
  cbios_main_msx1.rom        SHA-1 1ae0581a8478a94e1762c3f91a3045f4b3fb7f6f
  cbios_logo_msx1.rom        SHA-1 6cd828c90f6a76b690af9d8973859dd3a76b42b9
  cbios_main_msx2.rom        SHA-1 79a6368322a25ec6cc5424ab593efb3485f9dde0
  cbios_logo_msx2.rom        SHA-1 f04b582218cd29f1b8db7482cc477012d2f7552c
  cbios_sub_msx2.rom         SHA-1 1371528cc3ff8ae86cb74c36acc0600530ed56b1
  cbios_main_msx2+.rom       SHA-1 b41ce467e333ebee5ab41690a4cac3333a431e4a
  cbios_logo_msx2+.rom       SHA-1 645b7a7ca196bc936ee9a30c945ddfb397bf313f
  cbios_sub_msx2+.rom        SHA-1 9d7864cb2ff15bc58c5183dcf17a8d0bfab4391b
  cbios_kanji_driver.rom     SHA-1 3954c64e71305c1c7a57aeef5d2ce180b025d63f
  cbios_music.rom            SHA-1 2dc012784509ec7f5fb0789f28ee13b88af0c9da
  cbios_kanji.rom            SHA-1 849fbd8d938e39f8149a0ca54db0c13d8717a282
  cbios_msxtr.rom            SHA-1 c4c3c37e179c05942e9211b15a2612de3d29ef2a
  cbios_music_msxtr.rom      SHA-1 32837badc75d1b20f6c8b443f1e281b54f0e230e
  cbios_dos2.rom             SHA-1 d222172b383fb8c2ce00ad0120840fc6f6887d25
  cbios_disk.rom             SHA-1 0fe3b5501bc8fff1fee7d5135f7eeaaaed188618
  cbios_music_cart_64k.rom   SHA-1 b867aabfb54ea69c3bff39128151ecd06bcadbf6

Licenses:
  C-BIOS-README.txt          C-BIOS 0.38 notice and BSD 2-Clause license
                             (copy of doc/cbios.txt from the release)
  C-BIOS-KANJI-LICENSE.txt   Kanji font notices (Shinonome 0.9.11 public
                             domain plus own glyphs under BSD 2-Clause; copy
                             of src/kanji16-license.txt from the release)
  RainBIOS-LICENSES.txt      RainBIOS example in assets/sysbios/ (BSD 3-Clause)

The license files are copied into the image under
/home/msx/.openMSX/share/licenses/.
