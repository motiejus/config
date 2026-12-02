{ pkgs, ... }:
{
  imports = [ ../filetools ];

  environment.systemPackages = with pkgs; [
    scrcpy
    android-tools
    magic-wormhole
    nix-prefetch-git
    age-plugin-yubikey
    (if stdenv.hostPlatform.isDarwin then vlc-bin else vlc)
  ];
}
