# The toolshed as a bootable ISO: system.build.isoImage.
{
  lib,
  config,
  modulesPath,
  ...
}:
let
  vsn = "${config.system.nixos.release}${lib.trivial.versionSuffix}";
in
{
  imports = [ "${modulesPath}/installer/cd-dvd/iso-image.nix" ];

  networking.hostName = "vm";
  image.fileName = "toolshed-${vsn}.iso";

  isoImage = {
    # zstd -19 saves ~6% but takes 3x longer; xz is no better.
    squashfsCompression = "zstd";
    appendToMenuLabel = " Toolshed ${vsn}";
    makeEfiBootable = true;
    makeUsbBootable = true;
  };
}
