# The toolshed for iPXE: system.build.netboot is a directory with
# netboot.ipxe, bzImage and an initrd that carries the whole store.
# The initrd is ~3 GiB: it needs UEFI (BIOS iPXE cannot load it) and
# 8 GiB of RAM.
{
  config,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [ "${modulesPath}/installer/netboot/netboot.nix" ];

  networking.hostName = "vm-netboot";
  netboot.squashfsCompression = "zstd";

  system.build.netboot = pkgs.linkFarm "toolshed-netboot" {
    "netboot.ipxe" = "${config.system.build.netbootIpxeScript}/netboot.ipxe";
    bzImage = "${config.system.build.kernel}/${config.system.boot.loader.kernelFile}";
    initrd = "${config.system.build.netbootRamdisk}/initrd";
  };
}
