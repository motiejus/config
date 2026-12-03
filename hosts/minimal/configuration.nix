# Minimal NixOS on a disk, modules/ base only: a start for physical
# machines. The toolshed installs it with no network (hosts/toolshed/iso.nix):
#
#   parted /dev/X -- mklabel gpt mkpart ESP fat32 1MiB 512MiB set 1 esp on \
#     mkpart root btrfs 512MiB 100%
#   mkfs.fat -F32 -n BOOT /dev/X1; mkfs.btrfs -L nixos /dev/X2
#   mount /dev/X2 /mnt; mount -m -o umask=077 /dev/X1 /mnt/boot
#   nixos-install --flake ~/config#minimal --no-root-passwd
#
# Log in as nixos/nixos, ssh too, and change that.
{ lib, ... }:
{
  imports = [ ../../modules ];

  hardware.enableRedistributableFirmware = true;

  mj = {
    stateVersion = "26.05";
    timeZone = "UTC";
    username = "nixos";
    base.users = {
      enable = true;
      user.initialPassword = "nixos";
    };
  };

  boot = {
    # The kernel log on both; systemd logs through the kernel log, as
    # /dev/console is only the last console (tty0).
    kernelParams = [
      "console=ttyS0,115200"
      "console=tty0"
      "systemd.log_target=kmsg"
      "systemd.show_status=false"
    ];
    consoleLogLevel = 7;
    loader = {
      systemd-boot.enable = true;
      # Installed from another machine: boot through the fallback path.
      efi.canTouchEfiVariables = false;
    };
  };

  fileSystems = {
    "/" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "btrfs";
      options = [ "compress=zstd:3" ];
    };
    "/boot" = {
      device = "/dev/disk/by-label/BOOT";
      fsType = "vfat";
      options = [ "umask=077" ];
    };
  };

  # The first login; base/sshd is key-only.
  services.openssh.settings.PasswordAuthentication = lib.mkForce true;

  networking = {
    hostName = "minimal";
    domain = "jakstys.lt";
  };
}
