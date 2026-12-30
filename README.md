# Echo -> Home Assistant voice satellite wizard

Turns an old Echo Dot into a Home Assistant voice satellite using the community project
[echo-dot-assist](https://github.com/Gamer92000/echo-dot-assist). This wizard is a front end: you pick options
from dropdowns, it sets up the Linux side (WSL), shares the Echo's USB connection with it, downloads the project,
and walks through the install, stopping for your OK before anything risky. **It does not run the unlock for you** (see Credits).

## What the person using it needs
- Windows 10/11 with **WSL2 + Ubuntu** (`wsl --install -d Ubuntu`, restart, open Ubuntu once to create a user) and
  **usbipd-win** (`winget install --id dorssel.usbipd-win -e`). "Check my PC" tells you what is missing.
- An Echo Dot 2nd gen (2016, model RS03QR "biscuit") that was **never put on Wi-Fi with Alexa** and a **micro-USB data cable**.
- Three downloads in one folder (the wizard has a "Get files" button that opens the pages):
  `amonet-biscuit-v2.0.0.zip`, `boot-root.zip` (XDA thread) and the pinned Fire OS file
  `update-kindle-biscuit_puffin-NS65741_user_8146_0013222531716.bin` (checksum verified).
- Home Assistant 2026.8+ with an Assist pipeline.

## Use
1. Double-click `Start-Wizard-DryRun.bat` first. It prints every step and changes nothing.
2. Double-click `Start-Wizard.bat`, press **Check my PC**, fill the dropdowns, plug in the Echo, **Refresh**, pick it, **Start**.
3. A console window opens. At the unlock step it shows you the exact commands to run yourself in a second Ubuntu window
   (hold the Echo's action button while plugging in power; green ring = fastboot), then waits. It asks you to type `YES` before the install.
4. Finish in Home Assistant: accept the discovered ESPHome device (or give the wizard a token and it does it), name it, pick the pipeline.

## Safety
- Unlocking **wipes the Echo and can brick it** if interrupted. Do not unplug anything while it runs.
- Wi-Fi password and token are written to a temp file only for the hand-off, deleted by the worker when it starts, and never saved in settings.
- `secrets/update.key` is created by the project inside `~/echo-dot-assist/secrets/` in WSL. **Back it up** and never share it.

## Known limits (be honest with whoever you hand this to)
- Not yet run against real hardware. The project's README says WSL/VMs are not officially supported; USB passthrough through usbipd
  can fail during the unlock when the Echo re-enumerates. If the unlock cannot see the Echo, boot a Linux live USB and run
  `satellite-worker.sh` there (`bash satellite-worker.sh run.env`).
- The install step auto-answers the project's prompts by pattern (Wi-Fi name, password, yes). If a prompt is not recognised, you can type in the same window.
- Only the Dot 2nd gen is a tested path. Other models are listed for convenience; their unlock is manual.
- The wizard cannot rename the device in Home Assistant; do that from the device page.

## Credits and licence
Built on the work of R0rt1z2 (the unlock), Gamer92000 (echo-dot-assist) and others: see [CREDITS.md](CREDITS.md).
R0rt1z2 asks that the unlock is never run from a script, so this wizard leaves that step to you.
The wizard's own files are MIT licensed: see [LICENSE](LICENSE). Not affiliated with Amazon.
