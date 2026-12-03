# Desktop apps for installed machines, too big for the live ISO.
{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    gimp
    cheese
    gthumb
    # No text-to-speech: mbrola voices alone are 645 MiB.
    (calibre.override {
      speechSupport = false;
      espeak-ng = espeak-ng.override { mbrolaSupport = false; };
    })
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

    vlc
    pandoc
  ];
}
