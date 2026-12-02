# Everyday desktop apps for installed machines; the live ISO skips them.
{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    gimp
    cheese
    gthumb
    calibre
    mplayer
    gcompris
    smplayer
    inkscape
    audacity
    hunspell
    photocollage
    google-chrome
    aspellDicts.en
    aspellDicts.lt
    libreoffice-qt
    gnome-calendar
    signal-desktop # https://github.com/NixOS/nixpkgs/issues/536370
    element-desktop
    kdePackages.okular
    hunspellDicts.en_US
  ];
}
