{
  lib,
  pkgs,
  config,
  ...
}:
{
  config = {
    hardware.enableRedistributableFirmware = true;

    boot = {
      loader.systemd-boot = {
        enable = true;
        # Fall back to the previous generation if a new one fails to boot.
        bootCounting.enable = true;
      };
      supportedFilesystems = [
        "exfat"
        "ntfs"
        "xfs"
      ];
    };

    programs.bcc.enable = true;

    services = {
      fwupd.enable = true;
      acpid.enable = true;
      pcscd.enable = true;

      tlp = {
        enable = lib.mkDefault true;
        settings = {
          START_CHARGE_THRESH_BAT0 = lib.mkDefault 80;
          STOP_CHARGE_THRESH_BAT0 = lib.mkDefault 87;
        };
      };
    };

    environment.systemPackages = with pkgs; [
      iw
      i7z
      acpi
      s-tui
      hdparm
      sdparm
      nvme-cli
      powertop
      efibootmgr
      tpm2-tools
      dmidecode
      stress-ng
      powerstat
      libva-utils # intel video tests
      smartmontools
      intel-gpu-tools
      config.boot.kernelPackages.cpupower
    ];
  };
}
