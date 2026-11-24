# Android device tools: adb and fastboot (android-tools). Kept out of base-dev
# because CI and the dev VMs never have a phone attached.
#
# No udev rules or group needed on NixOS: since systemd 258 the uaccess rules
# grant the logged-in seat user access to Android devices, which is why
# nixpkgs removed programs.adb. On macOS, adb needs no setup either.
_: {
  flake.homeModules.android = { pkgs, ... }: {
    home.packages = [ pkgs.android-tools ];
  };
}
