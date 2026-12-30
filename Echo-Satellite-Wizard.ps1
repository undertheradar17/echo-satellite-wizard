# Echo -> Home Assistant voice satellite wizard (Windows 10/11, PowerShell 5.1+).
# Double-click Start-Wizard.bat. Pick the options, press Start; the rest is done for you.
# Nothing is written to the Echo until you type YES in the console window that opens.
# Optional: -DryRun   shows every step without changing anything.
param([switch]$DryRun)

Set-StrictMode -Off
$ErrorActionPreference = 'Continue'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$AppDir   = Join-Path $env:LOCALAPPDATA 'EchoWizard'
$Settings = Join-Path $AppDir 'settings.json'
$EnvPath  = Join-Path $AppDir 'run.env'
$Worker   = Join-Path $PSScriptRoot 'satellite-worker.sh'
New-Item -ItemType Directory -Force -Path $AppDir | Out-Null

$XdaUrl = 'https://xdaforums.com/t/unlock-root-twrp-unbrick-amazon-echo-dot-2nd-gen-2016-biscuit.4761416/'
$RepoUrl = 'https://github.com/Gamer92000/echo-dot-assist'

# ---------------------------------------------------------------- helpers
function Read-Settings {
    if (Test-Path $Settings) {
        try { return (Get-Content $Settings -Raw | ConvertFrom-Json) } catch { }
    }
    return $null
}

function Get-WslDistro {
    # `wsl -l -q` prints UTF-16; strip the NULs.
    try {
        $raw = (& wsl.exe -l -q 2>$null) -join "`n"
        $names = ($raw -replace "`0", '') -split "[`r`n]+" | Where-Object { $_.Trim() -ne '' }
        $u = $names | Where-Object { $_ -like 'Ubuntu*' } | Select-Object -First 1
        if ($u) { return $u.Trim() }
        if ($names) { return ($names | Select-Object -First 1).Trim() }
    } catch { }
    return $null
}

function Get-UsbDevices {
    $out = @()
    if (-not (Get-Command usbipd -ErrorAction SilentlyContinue)) { return $out }
    $inConnected = $false
    foreach ($line in (& usbipd list 2>$null)) {
        if ($line -match '^Connected:') { $inConnected = $true; continue }
        if ($line -match '^Persisted:') { $inConnected = $false }
        if ($inConnected -and $line -match '^\s*(\d+-[\d.]+)\s+([0-9a-fA-F]{4}:[0-9a-fA-F]{4})\s+(.+?)\s{2,}(\S.*)$') {
            $out += ('{0}   {1}   {2}   [{3}]' -f $Matches[1], $Matches[2], $Matches[3].Trim(), $Matches[4].Trim())
        }
    }
    return $out
}

function Get-WifiNames {
    $names = @()
    try {
        foreach ($l in (& netsh wlan show networks 2>$null)) {
            if ($l -match '^SSID \d+ : (.+)$') { $n = $Matches[1].Trim(); if ($n -and ($names -notcontains $n)) { $names += $n } }
        }
    } catch { }
    return $names
}

function Test-Prereqs {
    $r = @()
    $distro = Get-WslDistro
    if ($distro) { $r += [pscustomobject]@{ Ok = $true;  Text = "WSL Linux found: $distro" } }
    else         { $r += [pscustomobject]@{ Ok = $false; Text = 'WSL Ubuntu missing. Fix: open PowerShell as admin, run  wsl --install -d Ubuntu  then restart the PC and open Ubuntu once to create a Linux user.' } }
    if (Get-Command usbipd -ErrorAction SilentlyContinue) { $r += [pscustomobject]@{ Ok = $true;  Text = 'usbipd-win found (USB passthrough to Linux).' } }
    else { $r += [pscustomobject]@{ Ok = $false; Text = 'usbipd-win missing. Fix: admin PowerShell, run  winget install --id dorssel.usbipd-win -e  then reopen this wizard.' } }
    if (Test-Path $Worker) { $r += [pscustomobject]@{ Ok = $true;  Text = 'Worker script found.' } }
    else { $r += [pscustomobject]@{ Ok = $false; Text = "satellite-worker.sh is missing next to this wizard ($Worker)." } }
    try {
        $null = Invoke-WebRequest -Uri 'https://github.com' -UseBasicParsing -TimeoutSec 8
        $r += [pscustomobject]@{ Ok = $true; Text = 'Internet reachable (GitHub).' }
    } catch { $r += [pscustomobject]@{ Ok = $false; Text = 'Cannot reach github.com from this PC.' } }
    return $r
}

function To-WslPath([string]$distro, [string]$winPath) {
    $p = (& wsl.exe -d $distro -- wslpath -a $winPath 2>$null | Out-String).Trim()
    return $p
}

function Quote-EnvValue([string]$s) { if ($null -eq $s) { return '' } return ($s -replace "[`r`n]", ' ') }

# ---------------------------------------------------------------- form
$saved = Read-Settings
$font  = New-Object System.Drawing.Font('Segoe UI', 10)
$form  = New-Object System.Windows.Forms.Form
$form.Text = 'Echo to Home Assistant voice satellite'
$form.Size = New-Object System.Drawing.Size(760, 780)
$form.StartPosition = 'CenterScreen'
$form.Font = $font
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false

$y = 14
function Add-Label([string]$text) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.Left = 20; $l.Top = $script:y + 3; $l.Width = 200
    $form.Controls.Add($l); return $l
}
function Add-Combo([string[]]$items, [bool]$editable, [string]$default) {
    $c = New-Object System.Windows.Forms.ComboBox
    $c.Left = 225; $c.Top = $script:y; $c.Width = 490
    $c.DropDownStyle = $(if ($editable) { 'DropDown' } else { 'DropDownList' })
    foreach ($i in $items) { [void]$c.Items.Add($i) }
    if ($default) { $c.Text = $default } elseif ($c.Items.Count -gt 0 -and -not $editable) { $c.SelectedIndex = 0 }
    $form.Controls.Add($c); return $c
}

$title = New-Object System.Windows.Forms.Label
$title.Text = 'Turn an Echo into a Home Assistant voice satellite'
$title.Font = New-Object System.Drawing.Font('Segoe UI', 13, [System.Drawing.FontStyle]::Bold)
$title.Left = 20; $title.Top = $y; $title.Width = 700; $title.Height = 28
$form.Controls.Add($title); $y += 40

[void](Add-Label 'Echo model')
$modelItems = @('Echo Dot 2nd gen (2016) - biscuit - tested', 'Echo Dot 3rd gen (2018) - donut - experimental, unlock is manual')
$cbModel = Add-Combo $modelItems $false $null; $y += 40

[void](Add-Label 'Room name')
$rooms = @('Office','Kitchen','Living Room','Dining Room','Family Room','Master Bedroom','Master Bath','Sophia','Dominick','Garage','Lanai','Lego Room')
$cbRoom = Add-Combo $rooms $true $(if ($saved -and $saved.Room) { $saved.Room } else { '' }); $y += 40

[void](Add-Label 'Home Assistant address')
$haItems = @('http://homeassistant.local:8123')
if ($saved -and $saved.HaUrl -and ($haItems -notcontains $saved.HaUrl)) { $haItems += $saved.HaUrl }
$cbHa = Add-Combo $haItems $true $(if ($saved -and $saved.HaUrl) { $saved.HaUrl } else { $haItems[0] }); $y += 40

[void](Add-Label 'Voice pipeline (Assistant)')
$pipeItems = @('preferred')
if ($saved -and $saved.Pipeline -and ($pipeItems -notcontains $saved.Pipeline)) { $pipeItems += $saved.Pipeline }
$cbPipe = Add-Combo $pipeItems $true $(if ($saved -and $saved.Pipeline) { $saved.Pipeline } else { 'preferred' }); $y += 40

[void](Add-Label 'Wi-Fi network')
$cbWifi = Add-Combo (Get-WifiNames) $true $(if ($saved -and $saved.Ssid) { $saved.Ssid } else { '' }); $y += 40

[void](Add-Label 'Wi-Fi password')
$tbPass = New-Object System.Windows.Forms.TextBox
$tbPass.Left = 225; $tbPass.Top = $y; $tbPass.Width = 490; $tbPass.UseSystemPasswordChar = $true
$form.Controls.Add($tbPass); $y += 40
$note = New-Object System.Windows.Forms.Label
$note.Text = 'The Echo only supports WPA2 or open Wi-Fi (no captive portals or enterprise logins). The password is used once and not saved.'
$note.Left = 225; $note.Top = $y - 8; $note.Width = 490; $note.Height = 34; $note.ForeColor = [System.Drawing.Color]::DimGray
$form.Controls.Add($note); $y += 34

[void](Add-Label 'Home Assistant token')
$tbTok = New-Object System.Windows.Forms.TextBox
$tbTok.Left = 225; $tbTok.Top = $y; $tbTok.Width = 490; $tbTok.UseSystemPasswordChar = $true
$form.Controls.Add($tbTok); $y += 28
$note2 = New-Object System.Windows.Forms.Label
$note2.Text = 'Optional. A long-lived access token lets the wizard add the Echo and pick the pipeline for you. Leave empty to do those 3 clicks yourself.'
$note2.Left = 225; $note2.Top = $y; $note2.Width = 490; $note2.Height = 34; $note2.ForeColor = [System.Drawing.Color]::DimGray
$form.Controls.Add($note2); $y += 44

[void](Add-Label 'USB device (the Echo)')
$cbUsb = Add-Combo (Get-UsbDevices) $false $null
$cbUsb.Width = 400
$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = 'Refresh'; $btnRefresh.Left = 635; $btnRefresh.Top = $y - 1; $btnRefresh.Width = 80
$btnRefresh.Add_Click({
    $cbUsb.Items.Clear()
    foreach ($d in (Get-UsbDevices)) { [void]$cbUsb.Items.Add($d) }
    if ($cbUsb.Items.Count -gt 0) { $cbUsb.SelectedIndex = 0 }
})
$form.Controls.Add($btnRefresh); $y += 28
$note3 = New-Object System.Windows.Forms.Label
$note3.Text = 'Plug the Echo into this PC with a data micro-USB cable, then Refresh and pick it (often "Amazon" or "MediaTek"). The list is empty until it is plugged in and powered.'
$note3.Left = 225; $note3.Top = $y; $note3.Width = 490; $note3.Height = 34; $note3.ForeColor = [System.Drawing.Color]::DimGray
$form.Controls.Add($note3); $y += 44

[void](Add-Label 'Firmware files folder')
$tbFw = New-Object System.Windows.Forms.TextBox
$tbFw.Left = 225; $tbFw.Top = $y; $tbFw.Width = 320
$tbFw.Text = $(if ($saved -and $saved.FirmwareDir) { $saved.FirmwareDir } else { (Join-Path $env:USERPROFILE 'Downloads') })
$form.Controls.Add($tbFw)
$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = 'Browse'; $btnBrowse.Left = 553; $btnBrowse.Top = $y - 1; $btnBrowse.Width = 75
$btnBrowse.Add_Click({
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.SelectedPath = $tbFw.Text
    if ($d.ShowDialog() -eq 'OK') { $tbFw.Text = $d.SelectedPath }
})
$form.Controls.Add($btnBrowse)
$btnPages = New-Object System.Windows.Forms.Button
$btnPages.Text = 'Get files'; $btnPages.Left = 635; $btnPages.Top = $y - 1; $btnPages.Width = 80
$btnPages.Add_Click({
    [System.Windows.Forms.MessageBox]::Show("Download these into the folder, then press Start:`n`n1. amonet-biscuit-v2.0.0.zip and boot-root.zip (attachments in the XDA thread that opens)`n2. update-kindle-biscuit_puffin-NS65741_user_8146_0013222531716.bin (FTVDB; linked from the project's biscuit page)`n`nThe wizard checks the firmware checksum before using it.", 'Files needed') | Out-Null
    Start-Process $XdaUrl
    Start-Process ($RepoUrl + '/blob/main/devices/biscuit/README.md')
})
$form.Controls.Add($btnPages); $y += 40

$chkDry = New-Object System.Windows.Forms.CheckBox
$chkDry.Text = 'Dry run (show every step, change nothing)'
$chkDry.Left = 225; $chkDry.Top = $y; $chkDry.Width = 400; $chkDry.Checked = [bool]$DryRun
$form.Controls.Add($chkDry); $y += 36

$btnCheck = New-Object System.Windows.Forms.Button
$btnCheck.Text = 'Check my PC'; $btnCheck.Left = 20; $btnCheck.Top = $y; $btnCheck.Width = 150; $btnCheck.Height = 36
$btnStart = New-Object System.Windows.Forms.Button
$btnStart.Text = 'Start'; $btnStart.Left = 565; $btnStart.Top = $y; $btnStart.Width = 150; $btnStart.Height = 36
$btnStart.BackColor = [System.Drawing.Color]::FromArgb(0, 120, 212); $btnStart.ForeColor = [System.Drawing.Color]::White
$form.Controls.Add($btnCheck); $form.Controls.Add($btnStart); $y += 46

$tbLog = New-Object System.Windows.Forms.TextBox
$tbLog.Left = 20; $tbLog.Top = $y; $tbLog.Width = 695; $tbLog.Height = 110
$tbLog.Multiline = $true; $tbLog.ReadOnly = $true; $tbLog.ScrollBars = 'Vertical'
$tbLog.Font = New-Object System.Drawing.Font('Consolas', 9)
$form.Controls.Add($tbLog)

function Log([string]$m) { $tbLog.AppendText($m + "`r`n") }

$btnCheck.Add_Click({
    $tbLog.Clear()
    foreach ($i in (Test-Prereqs)) { Log ($(if ($i.Ok) { '[ok]  ' } else { '[fix] ' }) + $i.Text) }
    if ($cbUsb.Items.Count -eq 0) { Log '[info] No USB devices listed yet: plug the Echo in and press Refresh.' }
})

$btnStart.Add_Click({
    $tbLog.Clear()
    $bad = @(Test-Prereqs | Where-Object { -not $_.Ok })
    if ($bad.Count -gt 0) { foreach ($i in $bad) { Log ('[fix] ' + $i.Text) }; return }
    if ([string]::IsNullOrWhiteSpace($cbRoom.Text))  { Log 'Pick or type a room name.'; return }
    if ([string]::IsNullOrWhiteSpace($cbWifi.Text))  { Log 'Pick or type the Wi-Fi network.'; return }
    if ([string]::IsNullOrWhiteSpace($tbPass.Text) -and -not $chkDry.Checked) { Log 'Type the Wi-Fi password (leave nothing blank unless the network is open: type a single space then).'; return }
    if ($cbUsb.SelectedItem -eq $null -and -not $chkDry.Checked) { Log 'Pick the Echo in the USB device list (plug it in, press Refresh).'; return }

    $model = if ($cbModel.SelectedIndex -eq 1) { 'donut' } else { 'biscuit' }
    $dry = $chkDry.Checked
    if (-not $dry) {
        $msg = "This will prepare to UNLOCK and WIPE the Echo '" + $cbRoom.Text + "' and install new software. You run the unlock yourself, by hand, as its author asks. It cannot be undone, and interrupting it can brick the Echo.`n`n- The Echo must never have been put on Wi-Fi with Alexa.`n- Do not unplug anything while it runs.`n`nContinue?"
        $ans = [System.Windows.Forms.MessageBox]::Show($msg, 'Before we start', 'YesNo', 'Warning')
        if ($ans -ne 'Yes') { return }
    }

    # Remember the non-secret choices.
    @{ Room = $cbRoom.Text; HaUrl = $cbHa.Text; Pipeline = $cbPipe.Text; Ssid = $cbWifi.Text; FirmwareDir = $tbFw.Text } |
        ConvertTo-Json | Set-Content -Path $Settings -Encoding UTF8

    $distro = Get-WslDistro
    $workerWsl = To-WslPath $distro $Worker
    $envWsl    = To-WslPath $distro $EnvPath
    $fwWsl     = To-WslPath $distro $tbFw.Text
    if (-not $workerWsl -or -not $envWsl) { Log 'Could not translate paths for WSL.'; return }

    $lines = @(
        'MODEL=' + $model,
        'ROOM=' + (Quote-EnvValue $cbRoom.Text),
        'HA_URL=' + (Quote-EnvValue $cbHa.Text),
        'PIPELINE=' + (Quote-EnvValue $cbPipe.Text),
        'SSID=' + (Quote-EnvValue $cbWifi.Text),
        'WIFI_PASS=' + (Quote-EnvValue $tbPass.Text),
        'FIRMWARE_DIR=' + $fwWsl,
        'HA_TOKEN=' + (Quote-EnvValue $tbTok.Text)
    )
    [System.IO.File]::WriteAllText($EnvPath, (($lines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding $false))

    # USB passthrough: one admin prompt for `usbipd bind`, then keep the device attached to WSL (it re-enumerates during the unlock).
    if (-not $dry -and $cbUsb.SelectedItem) {
        $busid = ($cbUsb.SelectedItem.ToString() -split '\s+')[0]
        Log "Sharing USB device $busid with Linux (Windows will ask for administrator permission)..."
        try {
            Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList @('-NoProfile', '-Command', "usbipd bind --busid $busid --force")
        } catch { Log 'Administrator permission was declined; cannot share the USB device.'; Remove-Item $EnvPath -Force -ErrorAction SilentlyContinue; return }
        & wsl.exe -d $distro -- true 2>$null | Out-Null
        Start-Process -FilePath 'powershell.exe' -WindowStyle Minimized -ArgumentList @('-NoProfile', '-Command', "usbipd attach --wsl --busid $busid --auto-attach")
        Log 'USB auto-attach is running in a minimized window. Leave it open until the wizard finishes.'
    }

    $flags = if ($dry) { '--dry-run' } else { '' }
    $cmd = "bash '$workerWsl' '$envWsl' $flags; echo; read -p 'Press Enter to close this window' x"
    Start-Process -FilePath 'wsl.exe' -ArgumentList @('-d', $distro, '--', 'bash', '-c', ('"' + $cmd + '"'))
    Log 'A console window opened. Follow it: it tells you when to do the button press on the Echo and asks for YES before anything risky.'

    # Safety net: the Wi-Fi password file is deleted by the worker as soon as it starts; remove it ourselves after 40 s regardless.
    $until = (Get-Date).AddSeconds(40)
    while ((Test-Path $EnvPath) -and ((Get-Date) -lt $until)) { Start-Sleep -Milliseconds 300; [System.Windows.Forms.Application]::DoEvents() }
    Remove-Item $EnvPath -Force -ErrorAction SilentlyContinue
})

if ($cbUsb.Items.Count -gt 0) { $cbUsb.SelectedIndex = 0 }
if ($cbModel.Items.Count -gt 0) { $cbModel.SelectedIndex = 0 }
[void]$form.ShowDialog()
