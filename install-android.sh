#!/usr/bin/env bash
# install-android.sh: put Android 17 on a Sona or NixOS computer, talking.
#
# Based on the "Accessible waydroid installer" from NashCentral
# (https://nashcentral.duckdns.org/projects.html), which sets up Android 13
# on Arch-based systems. This version is rewritten for NixOS and Sona, and
# uses Android 17.
#
# What it does:
#   1. Copies waydroid.nix to /etc/nixos, adds it to configuration.nix and
#      rebuilds the system. That turns on Waydroid and adds Weston and the
#      android-start and android-stop commands.
#   2. Downloads Android 17 (LineageOS 24, with Google Play) from the
#      WayDroid-ATV project. It has ARM app translation built in.
#   3. Starts Android in a window on the desktop.
#   4. Installs the eSpeak voice (from F-Droid) and the BackTalk screen
#      reader (an open-source copy of TalkBack), and turns BackTalk on with
#      eSpeak as its voice.
#
# Run it from your own account, in the folder it is in:
#     sudo bash install-android.sh
# Once step 1 is done, the system keeps a copy of it, so from then on this
# works from anywhere:
#     sudo android-setup
# It is safe to run again: steps that are already done are skipped.
#
# Settings you can put in front of the command, for example
#     sudo ANDROID_IMAGE=VANILLA bash install-android.sh
#   ANDROID_IMAGE      GAPPS: with Google Play (the default).
#                      VANILLA: no Google apps at all.
#   NIXOS_CONFIG_NAME  Which system in /etc/nixos/flake.nix to rebuild.
#                      Found by itself; Sona computers use "sona".

set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
image="${ANDROID_IMAGE:-GAPPS}"
ota="https://waydroid-atv.github.io/ota/a17-qpr0"
backtalk_url="https://github.com/trypsynth/backtalk/releases/download/latest/backtalk.apk"

case "$image" in
  GAPPS|VANILLA) ;;
  *) echo "ANDROID_IMAGE must be GAPPS or VANILLA."; exit 1 ;;
esac

if [ "$(id -u)" -ne 0 ] || [ -z "${SUDO_USER:-}" ] || [ "$SUDO_USER" = root ]; then
  echo "Please run this with sudo from your own account:"
  echo "    sudo ${SETUP_COMMAND:-bash $0}"
  exit 1
fi
user="$SUDO_USER"
uid="$(id -u "$user")"
home="$(getent passwd "$user" | cut -d: -f6)"

# Programs started for the user must reach their desktop, so borrow the
# display and session settings from a program already running there.
session_pid=""
for pid in $(pgrep -u "$uid" -f mate-session || true) $(pgrep -u "$uid" || true); do
  if grep -qz '^DISPLAY=' "/proc/$pid/environ" 2>/dev/null; then
    session_pid="$pid"
    break
  fi
done
from_session() {
  if [ -n "$session_pid" ]; then
    sed -z -n "s/^$1=//p" "/proc/$session_pid/environ" 2>/dev/null | tr -d '\0' || true
  fi
}
display="$(from_session DISPLAY)"
xauthority="$(from_session XAUTHORITY)"
bus="$(from_session DBUS_SESSION_BUS_ADDRESS)"
display="${display:-:0}"
xauthority="${xauthority:-$home/.Xauthority}"
bus="${bus:-unix:path=/run/user/$uid/bus}"

as_user() {
  sudo -u "$user" env HOME="$home" DISPLAY="$display" XAUTHORITY="$xauthority" \
    XDG_RUNTIME_DIR="/run/user/$uid" DBUS_SESSION_BUS_ADDRESS="$bus" \
    PATH="/run/current-system/sw/bin:/run/wrappers/bin" "$@"
}

say() {
  echo
  echo "== $1"
  as_user timeout 30 spd-say -w "$1" >/dev/null 2>&1 || true
}

# Run one command inside Android, as Android's root user.
ashell() {
  printf '%s\n' "$*" | waydroid shell 2>/dev/null | tr -d '\r'
}

# ---- 1. Turn on Waydroid ---------------------------------------------------
# waydroid.nix needs install-android.sh (and the guide, user-guide.txt) next
# to it in /etc/nixos: the system keeps a copy of them, as android-setup.
same() { cmp -s "$here/$1" "/etc/nixos/$1"; }
if command -v android-start >/dev/null 2>&1 \
   && systemctl cat waydroid-container.service >/dev/null 2>&1 \
   && same waydroid.nix && same install-android.sh; then
  # Already on, from these same files: this run did it before, or the
  # computer was installed from a Sona disc with Android on it.
  echo "Waydroid is already on."
else
say "Step 1 of 4: turning on Waydroid. Rebuilding the system can take a few minutes."
config=/etc/nixos/configuration.nix
install -m 644 "$here/waydroid.nix" "$here/install-android.sh" /etc/nixos/
if [ -f "$here/user-guide.txt" ]; then
  install -m 644 "$here/user-guide.txt" /etc/nixos/
fi
# (A Sona disc with Android on it adds ./waydroid.nix in flake.nix instead.)
if ! grep -q '\./waydroid\.nix' "$config" /etc/nixos/flake.nix 2>/dev/null; then
  sed -i 's|^\( *\)\./hardware-configuration\.nix|&\n\1./waydroid.nix|' "$config"
fi
if ! grep -q '\./waydroid\.nix' "$config" /etc/nixos/flake.nix 2>/dev/null; then
  echo "Could not add ./waydroid.nix to the imports in $config."
  echo "Add it by hand next to ./hardware-configuration.nix, then run this again."
  exit 1
fi

if [ -e /etc/nixos/flake.nix ]; then
  name="${NIXOS_CONFIG_NAME:-}"
  if [ -z "$name" ]; then
    names="$(nix --extra-experimental-features 'nix-command flakes' eval --raw \
      /etc/nixos#nixosConfigurations \
      --apply 'c: builtins.concatStringsSep " " (builtins.attrNames c)')"
    for n in $names; do
      if [ "$n" = "$(uname -n)" ]; then name="$n"; fi
    done
    name="${name:-${names%% *}}"
  fi
  nixos-rebuild switch --flake "/etc/nixos#$name"
else
  nixos-rebuild switch
fi
fi
export PATH="/run/current-system/sw/bin:/run/wrappers/bin:$PATH"

# ---- 2. Download Android 17 ------------------------------------------------
say "Step 2 of 4: downloading Android 17. It is about 1.7 gigabytes, so this can take a while."
cfg=/var/lib/waydroid/waydroid.cfg
if [ -e /var/lib/waydroid/images/system.img ] && grep -q 'a17-qpr0' "$cfg" 2>/dev/null \
   && grep -q "/$image.json" "$cfg"; then
  echo "Android 17 is already downloaded."
else
  if [ -e "$cfg" ] && [ -d "$home/.local/share/waydroid/data" ]; then
    echo "Note: this computer had an older Android in Waydroid. If Android 17 does"
    echo "not start, its old apps and data must be cleared first, with:"
    echo "    sudo rm -rf $home/.local/share/waydroid /var/lib/waydroid/overlay*"
  fi
  waydroid init -f -c "$ota/system" -v "$ota/vendor" -r lineage -s "$image"
fi
# Restarting Waydroid ends any Android session, so close the Android window
# first. Then step 3 opens a fresh one.
as_user android-stop >/dev/null 2>&1 || true
systemctl restart waydroid-container

# ---- 3. Start Android --------------------------------------------------------
say "Step 3 of 4: starting Android for the first time. A window will open. This can take a few minutes."
log=/var/lib/waydroid/waydroid.log
log_start="$(stat -c %s "$log" 2>/dev/null || echo 0)"
as_user setsid -f android-start >/dev/null 2>&1 </dev/null
booted=""
for _ in $(seq 1 300); do
  if [ "$(ashell getprop sys.boot_completed)" = "1" ]; then
    booted=1
    break
  fi
  # Stop waiting as soon as Waydroid writes down that something failed.
  if tail -c "+$((log_start + 1))" "$log" 2>/dev/null | grep -q -E 'Command failed|Traceback'; then
    echo "Android could not start. The end of Waydroid's log, $log, says:"
    tail -c "+$((log_start + 1))" "$log" | grep -v -E '^\s+(File |~|\^)' | tail -n 15
    say "Android could not start. The reason is in the terminal."
    exit 1
  fi
  sleep 2
done
if [ -z "$booted" ]; then
  echo "Android did not finish starting within 10 minutes."
  echo "Run android-stop, then run this script again."
  exit 1
fi
sleep 15

# ---- 4. Voice and screen reader ----------------------------------------------
say "Step 4 of 4: installing the eSpeak voice and the BackTalk screen reader."
tmp="$(mktemp -d)"
chmod 755 "$tmp"
trap 'rm -rf "$tmp"' EXIT

espeak_version="$(curl -fsSL https://f-droid.org/api/v1/packages/com.reecedunn.espeak \
  | grep -o '"suggestedVersionCode": *[0-9]*' | grep -o '[0-9]*$' || true)"
espeak_version="${espeak_version:-22}"
curl -fL --retry 3 -o "$tmp/espeak.apk" \
  "https://f-droid.org/repo/com.reecedunn.espeak_$espeak_version.apk"
curl -fL --retry 3 -o "$tmp/backtalk.apk" "$backtalk_url"
chmod 644 "$tmp"/*.apk

packages() { ashell pm list packages | sed -n 's/^package://p'; }

# Google's setup screens ("Hi there") wait for someone who can see them,
# and until setup is done Google Play Protect refuses every app that does
# not come from the Play Store. So mark setup as done and close the setup
# screens. You can add your Google account later in the Play Store.
ashell settings put global device_provisioned 1
ashell settings put secure user_setup_complete 1
for wizard in $(packages | grep -i setupwizard || true); do
  ashell pm disable-user --user 0 "$wizard" >/dev/null
done
ashell am start -a android.intent.action.MAIN -c android.intent.category.HOME >/dev/null
sleep 3

# Play Protect's app check is switched off while the two apps install,
# then put back the way it was.
old_verifier="$(ashell settings get global package_verifier_enable)"
old_adb_verify="$(ashell settings get global verifier_verify_adb_installs)"
ashell settings put global package_verifier_enable 0
ashell settings put global verifier_verify_adb_installs 0
put_back() {  # setting name, old value ("null" means it was not set)
  if [ "$2" = null ] || [ -z "$2" ]; then
    ashell settings delete global "$1" >/dev/null
  else
    ashell settings put global "$1" "$2"
  fi
}

# Install an app from a file, unless package $2 is already there.
inside="$home/.local/share/waydroid/data/local/tmp"
install_apk() {
  local list result
  list="$(packages)"
  if grep -qx "$2" <<<"$list"; then
    echo "$2 is already installed."
    return 0
  fi
  cp "$1" "$inside/install.apk"
  chmod 644 "$inside/install.apk"
  result="$(ashell pm install -r -g /data/local/tmp/install.apk)"
  rm -f "$inside/install.apk"
  echo "Installing $2: $result"
  list="$(packages)"
  grep -qx "$2" <<<"$list"
}

espeak_ok=1
install_apk "$tmp/espeak.apk" com.reecedunn.espeak || espeak_ok=""
bt_pkg=com.android.talkback
bt_ok=1
install_apk "$tmp/backtalk.apk" "$bt_pkg" || bt_ok=""
put_back package_verifier_enable "$old_verifier"
put_back verifier_verify_adb_installs "$old_adb_verify"
if [ -z "$espeak_ok" ] || [ -z "$bt_ok" ]; then
  [ -n "$espeak_ok" ] || echo "The eSpeak voice did not install."
  [ -n "$bt_ok" ] || echo "BackTalk did not install."
  say "An app did not install. The reason is in the terminal."
  exit 1
fi
bt_service="$(ashell dumpsys package "$bt_pkg" \
  | grep -o "$bt_pkg/[A-Za-z0-9_.]*TalkBackService" | head -n 1 || true)"
bt_service="${bt_service:-$bt_pkg/com.google.android.marvin.talkback.TalkBackService}"
echo "Screen reader: $bt_service"

# eSpeak as the voice, with its voice files unpacked.
ashell settings put secure tts_default_synth com.reecedunn.espeak
ashell am start -W -n com.reecedunn.espeak/.CheckVoiceData >/dev/null
sleep 3
ashell am start -W -n com.reecedunn.espeak/.DownloadVoiceData >/dev/null
sleep 5

# Speech loud enough to hear: accessibility (10) and media (3) at the top.
for stream in 3 10; do
  ashell cmd media_session volume --stream "$stream" --set 15 >/dev/null
done
ashell settings put system volume_music_speaker 15
ashell settings put system volume_a11y_speaker 15

# Turn BackTalk on.
ashell settings put secure enabled_accessibility_services "$bt_service"
ashell settings put secure accessibility_enabled 1
sleep 10
ashell input keyevent KEYCODE_HOME

# ---- Check and report ---------------------------------------------------------
android_version="$(ashell getprop ro.build.version.release)"
abis="$(ashell getprop ro.product.cpu.abilist)"
enabled="$(ashell settings get secure enabled_accessibility_services)"
running="$(ashell dumpsys accessibility | grep -c "$bt_pkg" || true)"

echo
echo "Android version: $android_version"
echo "App types it can run: $abis"
echo "Screen reader turned on: $enabled"

if [ "$image" = GAPPS ]; then
  gsf_id="$(ashell sqlite3 /data/data/com.google.android.gsf/databases/gservices.db \
    "\"select value from main where name='android_id';\"" 2>/dev/null || true)"
  if [ -n "$gsf_id" ]; then
    # In this folder, or (run as android-setup, from the system's own
    # copy, which can't be changed) in the home folder.
    id_file="$here/google-device-id.txt"
    [ -w "$here" ] || id_file="$home/google-device-id.txt"
    echo "$gsf_id" > "$id_file"
    chown "$user": "$id_file"
    echo "If Google Play says this device is not certified, register this number at"
    echo "https://www.google.com/android/uncertified and restart Android:"
    echo "    $gsf_id   (also saved in $id_file)"
  fi
fi

# The guide, on the Desktop, unless one is there already.
guide="$home/Desktop/Waydroid - read me.txt"
if [ -f "$here/user-guide.txt" ] && [ -d "$home/Desktop" ] && [ ! -e "$guide" ]; then
  install -m 644 -o "$user" "$here/user-guide.txt" "$guide"
  echo "The guide is on the Desktop: Waydroid - read me.txt"
fi

if [ "$enabled" = "$bt_service" ] && [ "$running" -gt 0 ]; then
  say "Android $android_version is set up, and BackTalk is on. From now on, use android start and android stop."
else
  say "Android is set up, but BackTalk may not be running. Please check the messages on screen."
  exit 1
fi
