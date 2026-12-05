# Accessible Waydroid for Sona and NixOS

This puts Android 17 on a Sona or NixOS computer. Android runs in a window on
the desktop and talks: BackTalk, an open-source copy of Google's TalkBack, is
the screen reader, and eSpeak is its voice.

It is based on the Accessible waydroid installer from
[NashCentral](https://nashcentral.duckdns.org/projects.html), which sets up
Android 13 on Arch-based systems. This version is rewritten for NixOS and
moves to Android 17.

## What you need

- A Sona computer, or NixOS with an X11 or Wayland desktop.
- An Intel or AMD processor (x86_64) with graphics that work in Linux.
- About 8 GB of free disk space and an internet connection.

## Installing

Download this folder, then in a terminal, in the folder, run:

    sudo bash install-android.sh

It speaks each of its 4 steps. All together it can take 10 to 20 minutes,
mostly downloading.

1. It copies waydroid.nix to /etc/nixos, adds it to configuration.nix and
   rebuilds the system.
2. It downloads Android 17, with Google Play, from the
   [WayDroid-ATV](https://github.com/WayDroid-ATV/waydroid-builds) project.
   Those builds already translate apps made for phone processors (ARM).
3. It starts Android in a window.
4. It installs eSpeak from F-Droid and
   [BackTalk](https://github.com/trypsynth/backtalk), then turns BackTalk on
   with eSpeak as its voice.

You can run it again at any time. Steps that are already done are skipped.
After step 1, the system keeps its own copy of the installer, so from then
on `sudo android-setup` does the same from any folder.

If you do not want any Google apps, use this instead:

    sudo ANDROID_IMAGE=VANILLA bash install-android.sh

## Using Android

- To open Android, type android-start, or pick Android in the System Tools
  menu. It says "Android is ready" when it has finished starting. If Android has not
  been downloaded yet, it says to type `sudo android-setup`.
- To close it, close its window, or type android-stop.
- While the Android window has the keyboard, BackTalk talks. Tab, the arrow
  keys and Enter move around most Android screens. BackTalk's own keyboard
  shortcuts are in its settings, under Keyboard shortcuts.
- BackTalk's main key is the Windows key, which BackTalk calls Action. On
  Sona, Windows+Space and a tap of the Windows key open the Sona Main Menu,
  so BackTalk's click key (Action+Space) does not reach Android. Use Tab and
  Enter, or give "Perform click" new keys, such as Action+Enter, in
  BackTalk's Keyboard shortcuts settings.

[user-guide.txt](user-guide.txt) explains every command: turning Android on
and off, BackTalk's keys, apps, updates, USB drives, and what to do when
something goes wrong.

## Google Play

Android's first-time setup screens ("Hi there") need someone who can see
them, and until they are finished Google Play Protect refuses apps that do
not come from the Play Store. So the installer marks setup as done and
closes those screens. It switches Play Protect's app check off only while
eSpeak and BackTalk install, then puts it back the way it was.

Sign in with your Google account in the Play Store. If Google Play says the
device is not certified, the installer saved a number in
google-device-id.txt. Register that number at
<https://www.google.com/android/uncertified>, wait a few minutes, then close
and reopen Android.

## Taking it out again

1. Remove the line ./waydroid.nix from /etc/nixos/configuration.nix.
2. Rebuild with: sudo nixos-rebuild switch (on Sona: sudo nixos-rebuild switch --flake /etc/nixos#sona)
3. Delete Android and its apps with:
   sudo rm -rf /var/lib/waydroid ~/.local/share/waydroid /etc/nixos/waydroid.nix /etc/nixos/install-android.sh /etc/nixos/user-guide.txt

## How it differs from the NashCentral installer

- Android 17 instead of Android 13.
- Written for NixOS: Waydroid is turned on in the system settings instead of
  installed with a package manager.
- No extra ARM translation is added, because the Android 17 builds have it.
- The device is not made to look like a Samsung phone.
- Termux and its SSH setup are not installed.
- Android does not start by itself at login. Use android-start.

## Tested

On 5 December 2026, on a Sona computer with Intel graphics and Linux 7.3:
Android 17 (LineageOS 24 with Google Play) started, can run ARM apps,
eSpeak and BackTalk installed, and BackTalk was turned on with eSpeak as its
voice. Not tested yet: AMD or NVIDIA graphics, the VANILLA image, and
signing in to Google Play.

## Thanks

- NashCentral, for the original accessible installer.
- WayDroid-ATV, for the Android 17 builds. Please link to their project
  instead of copying their builds.
- The Waydroid, BackTalk and eSpeak projects.
