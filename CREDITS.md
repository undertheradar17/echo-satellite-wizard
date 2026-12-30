# Credits and acknowledgements

This repository is only a thin Windows front end. **All of the hard work was done by others.** This wizard
contains none of their code or firmware: it downloads their projects at run time, and the person using it
supplies the firmware files from the original sources.

## The people and projects this depends on

- **R0rt1z2** (XDA: Rortiz2) - the bootROM/bootloader exploits (amonet, kamakiri, saiyaku, kaeru) and the TWRP ports that
  make unlocking these Echo devices possible. Without this work nothing here would exist.
  **R0rt1z2 asks that the unlock is never run from an installer or a script, so this wizard does not run it:
  you run the unlock yourself, by hand, following the XDA thread.** Please respect that.
  - XDA thread (Echo Dot 2nd gen "biscuit"): https://xdaforums.com/t/unlock-root-twrp-unbrick-amazon-echo-dot-2nd-gen-2016-biscuit.4761416/
  - amonet is a fork lineage of the original exploit work by **k4y0z** and **xyz**; amonet's brom-payload contains Linux kernel code under GPLv2.
- **Gamer92000** - [echo-dot-assist](https://github.com/Gamer92000/echo-dot-assist) (MIT), the software that turns the unlocked
  Echo into a Home Assistant voice satellite. This wizard only drives its own `scripts/setup.sh`. Its README notes it was
  written with AI assistance and bundles third-party components under their own licences (see its NOTICE file).
- **Home Assistant**, **ESPHome**, **Wyoming**, **Music Assistant** - the platforms the satellite works with.
- **usbipd-win** (dorssel) - USB passthrough from Windows to WSL: https://github.com/dorssel/usbipd-win
- **FTVDB** and the **XDA community** - for hosting and documenting the pinned firmware and the unlock guides.

## Not affiliated

"Amazon", "Alexa" and "Echo" are trademarks of Amazon.com, Inc. This project is not affiliated with or endorsed by Amazon,
Home Assistant / Nabu Casa, Music Assistant, XDA, or any of the authors above. Amazon's firmware is not included and is
not covered by this repository's licence.

## Licence of this repository

The wizard's own files (`Echo-Satellite-Wizard.ps1`, `satellite-worker.sh`, the `.bat` launchers and docs) are MIT-licensed;
see [LICENSE](LICENSE). That licence covers only these files, not the projects above, which keep their own licences.
You are free to share, modify and redistribute this wizard.

Developed with help from Claude (Anthropic).
