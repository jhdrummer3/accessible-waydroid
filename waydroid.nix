# waydroid.nix: Android on this computer, through Waydroid.
#
# Waydroid runs a whole Android system in a container. Android needs a
# Wayland screen, and Sona's MATE desktop is X11, so Weston opens a
# window on the desktop and Android draws inside it.
#
# This file adds:
#   android-start   opens the Android window, and says when Android is ready
#   android-stop    shuts Android down and closes its window
#   "Android" in the System Tools menu, which runs android-start
#
# install-android.sh copies this file to /etc/nixos and adds it to the
# imports in configuration.nix. To take it out again, remove the line
# ./waydroid.nix from configuration.nix and rebuild.

{ pkgs, ... }:

let
  android-start = pkgs.writeShellApplication {
    name = "android-start";
    runtimeInputs = [ pkgs.weston pkgs.coreutils pkgs.procps ];
    text = ''
      say() {
        echo "$1"
        if command -v spd-say >/dev/null 2>&1; then spd-say "$1" || true; fi
      }

      runtime="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
      export XDG_RUNTIME_DIR="$runtime"
      export WAYLAND_DISPLAY=waydroid

      if pgrep -u "$(id -u)" -f "^weston .*--socket=waydroid" >/dev/null; then
        say "Android is already open."
        exit 0
      fi

      say "Starting Android. This takes about a minute."

      # Weston in kiosk mode: one window on the desktop, and Android fills it.
      weston --backend=x11 --shell=kiosk --socket=waydroid \
        --width=1280 --height=800 >"$runtime/android-weston.log" 2>&1 &
      weston_pid=$!

      for _ in $(seq 1 50); do
        [ -S "$runtime/waydroid" ] && break
        sleep 0.2
      done
      if [ ! -S "$runtime/waydroid" ]; then
        say "Android could not open its window. The reason is in $runtime/android-weston.log"
        kill "$weston_pid" 2>/dev/null || true
        exit 1
      fi

      waydroid show-full-ui >"$runtime/android-session.log" 2>&1 &

      # Say when Android has finished starting.
      (
        for _ in $(seq 1 180); do
          if [ "$(waydroid prop get sys.boot_completed 2>/dev/null)" = "1" ]; then
            say "Android is ready."
            exit 0
          fi
          kill -0 "$weston_pid" 2>/dev/null || exit 0
          sleep 2
        done
        say "Android is taking a long time to start. The reason may be in $runtime/android-session.log"
      ) &

      # When the Android window is closed, shut Android down too.
      wait "$weston_pid" || true
      waydroid session stop >/dev/null 2>&1 || true
    '';
  };

  android-stop = pkgs.writeShellApplication {
    name = "android-stop";
    runtimeInputs = [ pkgs.procps ];
    text = ''
      waydroid session stop >/dev/null 2>&1 || true
      pkill -u "$(id -u)" -f "^weston .*--socket=waydroid" || true
      echo "Android is stopped."
      if command -v spd-say >/dev/null 2>&1; then spd-say "Android is stopped." || true; fi
    '';
  };

  android-menu-entry = pkgs.makeDesktopItem {
    name = "android";
    desktopName = "Android";
    comment = "Android with the BackTalk screen reader";
    exec = "android-start";
    icon = "phone";
    categories = [ "System" "Emulator" ];
  };
in
{
  # The Waydroid container service and the Android kernel parts it needs.
  virtualisation.waydroid.enable = true;

  # Android's network is set up with nftables. The other choice, the old
  # "legacy" iptables, is missing from new kernels (7.3 and later), and
  # Android then cannot start at all.
  virtualisation.waydroid.package = pkgs.waydroid-nftables;

  environment.systemPackages = [
    pkgs.weston
    android-start
    android-stop
    android-menu-entry
  ];
}
