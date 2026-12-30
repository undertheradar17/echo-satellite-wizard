#!/usr/bin/env bash
# Echo -> Home Assistant voice satellite worker. Runs inside WSL2 Ubuntu (or any Linux).
# Started by Echo-Satellite-Wizard.ps1. Usage: satellite-worker.sh <run.env> [--dry-run] [--from <stage>]
# Stages: deps repos files unlock install ha
set -u
ENVFILE="${1:-}"; shift || true
DRY=0; FROM="deps"
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1 ;;
    --from) shift; FROM="${1:-deps}" ;;
  esac
  shift || true
done
[ -f "$ENVFILE" ] || { echo "Config file not found: $ENVFILE"; exit 2; }
# Plain KEY=VALUE lines, parsed (not sourced), so passwords and names with spaces or symbols are safe.
while IFS='=' read -r k v || [ -n "$k" ]; do
  case "$k" in MODEL|ROOM|HA_URL|PIPELINE|SSID|WIFI_PASS|FIRMWARE_DIR|HA_TOKEN|KEEP_ENV) v="${v%$'\r'}"; export "$k=$v" ;; esac
done < "$ENVFILE"
# The env file holds the Wi-Fi password and HA token: remove it as soon as it is loaded.
[ "${KEEP_ENV:-0}" = "1" ] || rm -f "$ENVFILE"

STATE_DIR="$HOME/.echo-wizard"; mkdir -p "$STATE_DIR"
STATE="$STATE_DIR/state-${MODEL:-biscuit}-$$"
REPO_DIR="$HOME/echo-dot-assist"
REPO_URL="https://github.com/Gamer92000/echo-dot-assist"
LOG="$STATE_DIR/last-run.log"
: > "$LOG"

say()  { printf '\n\033[1;36m== %s\033[0m\n' "$*" | tee -a "$LOG"; }
info() { printf '   %s\n' "$*" | tee -a "$LOG"; }
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*" | tee -a "$LOG"; }
die()  { printf '\033[1;31mSTOP: %s\033[0m\n' "$*" | tee -a "$LOG"; exit 1; }
run()  { if [ "$DRY" = 1 ]; then info "[dry-run] $*"; else info "\$ $*"; "$@" 2>&1 | tee -a "$LOG"; return "${PIPESTATUS[0]}"; fi; }
confirm_yes() { # $1 = message ; requires typing YES
  printf '\n\033[1;31m%s\033[0m\nType YES to continue, anything else stops: ' "$1"
  if [ "$DRY" = 1 ]; then echo "(dry-run: skipped)"; return 0; fi
  read -r ans; [ "$ans" = "YES" ] || die "Not confirmed. Nothing was changed by this stage."
}
pause() { if [ "$DRY" = 1 ]; then info "[dry-run] would wait: $*"; else printf '\n%s\nPress Enter when ready... ' "$*"; read -r _; fi; }
XDA_URL="https://xdaforums.com/t/unlock-root-twrp-unbrick-amazon-echo-dot-2nd-gen-2016-biscuit.4761416/"
order() { case "$1" in deps) echo 1;; repos) echo 2;; files) echo 3;; unlock) echo 4;; install) echo 5;; ha) echo 6;; *) echo 1;; esac; }
want() { [ "$(order "$1")" -ge "$(order "$FROM")" ]; }

: "${MODEL:=biscuit}"; : "${ROOM:=Echo}"; : "${HA_URL:=http://homeassistant.local:8123}"
: "${PIPELINE:=preferred}"; : "${SSID:=}"; : "${WIFI_PASS:=}"; : "${FIRMWARE_DIR:=}"; : "${HA_TOKEN:=}"

say "Echo satellite wizard: model=$MODEL room=$ROOM dry_run=$DRY"
[ "$MODEL" = "biscuit" ] || warn "Only the Echo Dot 2nd gen (biscuit) is validated. Other models: the project says the unlock is manual (see its device page)."

# ---------------------------------------------------------------- 1 deps
if want deps; then
  say "1/6 Installing tools (asks for your Linux password once)"
  if [ "$DRY" = 1 ]; then info "[dry-run] sudo apt-get update && sudo apt-get install -y git adb fastboot python3 make unzip e2fsprogs expect curl"
  else
    sudo apt-get update 2>&1 | tail -3 | tee -a "$LOG"
    sudo apt-get install -y git adb fastboot python3 make unzip e2fsprogs expect curl 2>&1 | tail -3 | tee -a "$LOG" || die "Tool install failed."
  fi
fi

# ---------------------------------------------------------------- 2 repos
if want repos; then
  say "2/6 Getting the echo-dot-assist project"
  if [ -d "$REPO_DIR/.git" ]; then run git -C "$REPO_DIR" pull --ff-only || warn "git pull failed; using what is already there."
  else run git clone "$REPO_URL" "$REPO_DIR" || die "Could not download the project (network?)."; fi
fi

# ---------------------------------------------------------------- 3 files
FWDIR="$REPO_DIR/firmware/$MODEL"
if want files; then
  say "3/6 Firmware files for $MODEL"
  if [ "$MODEL" = "biscuit" ]; then
    need=("amonet-biscuit-v2.0.0.zip" "boot-root.zip")
    PINNED="update-kindle-biscuit_puffin-NS65741_user_8146_0013222531716.bin"
    mkdir -p "$FWDIR" 2>/dev/null || true
    missing=()
    for f in "${need[@]}" "$PINNED"; do
      if [ -f "$FWDIR/$f" ]; then info "already there: $f"; continue; fi
      src=""
      if [ -n "$FIRMWARE_DIR" ] && [ -f "$FIRMWARE_DIR/$f" ]; then src="$FIRMWARE_DIR/$f"; fi
      if [ -n "$src" ]; then run cp "$src" "$FWDIR/$f"; else missing+=("$f"); fi
    done
    if [ "${#missing[@]}" -gt 0 ]; then
      warn "Missing files (put them in: ${FIRMWARE_DIR:-your firmware folder}):"
      for f in "${missing[@]}"; do info " - $f"; done
      info "amonet-biscuit-v2.0.0.zip and boot-root.zip: attachments in the XDA thread 'Unlock, root, TWRP, unbrick Amazon Echo Dot 2nd gen (2016) biscuit'."
      info "The pinned firmware .bin: FTVDB (listed in devices/biscuit/README.md of the project)."
      [ "$DRY" = 1 ] && info "[dry-run] would stop here until the files are present" || die "Add the files, then run the wizard again (it resumes at this stage)."
    fi
    if [ "$DRY" != 1 ] && [ -f "$FWDIR/$PINNED" ]; then
      sum=$(sha256sum "$FWDIR/$PINNED" | cut -d' ' -f1)
      case "$sum" in 90832e86*) info "firmware checksum OK";; *) die "Firmware checksum does not match the project's pinned file ($sum).";; esac
    fi
  else
    warn "No automatic file list for $MODEL. Follow devices/$MODEL/README.md in the project."
  fi
fi

# ---------------------------------------------------------------- 4 unlock
# The unlock (amonet / fastbrick) is the work of R0rt1z2 and the XDA community, who ask that it is never
# run from an installer or script. So this stage only prepares and checks; YOU run the unlock by hand.
if want unlock; then
  say "4/6 Unlock (amonet) - done by you, by hand. This WIPES the Echo and can brick it if interrupted."
  info "Credit: the unlock is R0rt1z2's amonet work, from the XDA thread. R0rt1z2 asks that it is never run from a script, so this wizard does not run it."
  info "Before continuing: the Echo must be OFF Wi-Fi and the USB device you picked must be attached (the wizard does that)."
  if [ "$DRY" != 1 ]; then
    cd "$FWDIR" || die "Firmware folder missing."
    [ -d amonet ] || { mkdir -p amonet && unzip -o -q amonet-biscuit-v2.0.0.zip -d amonet; }
    fb=$(find amonet -name fastbrick.sh | head -1)
    [ -n "$fb" ] || die "fastbrick.sh not found inside the amonet zip."
    fbdir=$(cd "$(dirname "$fb")" && pwd)
    echo
    echo "  Open a SECOND Ubuntu window (Start menu > Ubuntu) and run, following the XDA thread:"
    echo "      cd '$fbdir'"
    echo "      sudo ./fastbrick.sh"
    echo "  Fastboot mode: unplug power, then plug it in WHILE holding the action button until the ring is GREEN."
    echo "  Read the XDA thread first: $XDA_URL"
    echo
    confirm_yes "Have you read the XDA thread, and are you ready to unlock and wipe the Echo '$ROOM' yourself?"
    pause "When the unlock has finished and the Echo shows TWRP (white LED), press Enter here to continue."
  else info "[dry-run] would print the manual unlock steps and wait for you to finish them in a second window"; fi
fi

# ---------------------------------------------------------------- 5 install
if want install; then
  say "5/6 Installing the satellite software (the project's own setup.sh)"
  confirm_yes "Flash the satellite software onto '$ROOM'? (It may ask for Wi-Fi details; the wizard answers what it can.)"
  if [ "$DRY" = 1 ]; then info "[dry-run] would run: scripts/setup.sh $MODEL   (Wi-Fi '$SSID', answers sent automatically where the prompt is recognized)"
  else
    cd "$REPO_DIR" || die "Project folder missing."
    export WIFI_PASS SSID ROOM MODEL
    expect <<'EXP' 2>&1 | tee -a "$LOG"
set timeout 600
log_user 1
spawn ./scripts/setup.sh $env(MODEL)
expect {
  -re {(?i)(wi-?fi|network).*(ssid|name)[^\n]*[:?] *$}   { send "$env(SSID)\r"; exp_continue }
  -re {(?i)ssid[^\n]*[:?] *$}                           { send "$env(SSID)\r"; exp_continue }
  -re {(?i)(wi-?fi |network )?password[^\n]*[:?] *$}     { send "$env(WIFI_PASS)\r"; exp_continue }
  -re {(?i)type .?yes.? (to|and)[^\n]*$}                 { send "yes\r"; exp_continue }
  -re {(?i)\(yes/no\)[^\n]*$}                            { send "yes\r"; exp_continue }
  timeout { puts "\n(no prompt recognized for a while; you can type below)"; interact }
  eof
}
EXP
  fi
fi

# ---------------------------------------------------------------- 6 home assistant
if want ha; then
  say "6/6 Home Assistant"
  if [ -z "$HA_TOKEN" ] || [ "$DRY" = 1 ]; then
    info "Finish in Home Assistant (about 30 seconds):"
    info " 1. Settings > Devices & services: the Echo appears under 'Discovered' (ESPHome). Click Add."
    info " 2. Rename the device to '$ROOM Voice'."
    info " 3. In the device's Configuration box set Assistant = '$PIPELINE'."
    info " 4. Say 'Alexa' to test."
    [ "$DRY" = 1 ] && info "[dry-run] with a token the wizard would confirm the discovery and set the pipeline for you"
  else
    HA_URL="$HA_URL" HA_TOKEN="$HA_TOKEN" PIPELINE="$PIPELINE" python3 - <<'PY' 2>&1 | tee -a "$LOG"
import json, os, sys, time, urllib.request
base = os.environ["HA_URL"].rstrip("/"); tok = os.environ["HA_TOKEN"]; pipe = os.environ["PIPELINE"]
def call(method, path, body=None):
    req = urllib.request.Request(base + path, method=method, data=None if body is None else json.dumps(body).encode(),
                                 headers={"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=20) as r:
        t = r.read().decode(); return json.loads(t) if t else {}
try:
    call("GET", "/api/")
except Exception as e:
    print("Could not reach Home Assistant with that address/token:", e); sys.exit(0)
done = False
for _ in range(12):
    flows = call("GET", "/api/config/config_entries/flow")
    es = [f for f in flows if f.get("handler") == "esphome"]
    if es:
        f = es[-1]; print("Found discovered Echo:", f.get("context", {}).get("title_placeholders", {}))
        r = call("POST", "/api/config/config_entries/flow/" + f["flow_id"], {})
        print("Confirm step ->", r.get("type"), r.get("title", ""))
        done = True; break
    time.sleep(5)
if not done:
    print("The Echo did not show up as discovered yet. Add it from Settings > Devices & services."); sys.exit(0)
time.sleep(10)
states = call("GET", "/api/states")
sel = [s for s in states if s["entity_id"].startswith("select.") and s["entity_id"].endswith("_assistant")
       and "preferred" in (s.get("attributes", {}).get("options") or [])]
print("Assistant selects found:", [s["entity_id"] for s in sel])
newest = sorted(sel, key=lambda s: s.get("last_changed", ""))[-1:]
for s in newest:
    if pipe in s["attributes"]["options"]:
        call("POST", "/api/services/select/select_option", {"entity_id": s["entity_id"], "option": pipe})
        print("Set", s["entity_id"], "to", pipe)
    else:
        print("Pipeline", pipe, "not in", s["attributes"]["options"], "- set it by hand.")
print("Rename the device to the room name in Home Assistant (Settings > Devices).")
PY
  fi
fi

say "Finished. Full log: $LOG"
[ "$DRY" = 1 ] && info "That was a dry run: nothing was changed."
exit 0
