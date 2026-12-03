{ lib, pkgs, ... }:
{
  imports = [ ../filetools ];

  environment.systemPackages =
    with pkgs;
    [
      # Full ffmpeg (ffplay, SDL) shadows filetools' ffmpeg-headless.
      (lib.hiPrio ffmpeg)
      scrcpy
      android-tools
      magic-wormhole
      nix-prefetch-git
      age-plugin-yubikey
    ]
    # Linux desktops get vlc from ../desktopapps; the live ISO has mpv.
    ++ lib.optional stdenv.hostPlatform.isDarwin vlc-bin;
}
