{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.mj;
in
{
  imports = [
    ../base
    ../base/sshd
    ../base/unitstatus
    ../base/users
  ];

  config = {
    i18n.defaultLocale = "en_US.UTF-8";

    boot = {
      # https://github.com/NixOS/nixpkgs/issues/83694#issuecomment-605657381
      kernel.sysctl = {
        "kernel.sysrq" = "438";
        "kernel.perf_event_paranoid" = "-1";
        "kernel.kptr_restrict" = "0";
      };

      kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;

      supportedFilesystems = [
        "btrfs"
        "ext4"
      ];
    };

    # Docs only on workstations (../profiles/workstation).
    documentation = {
      enable = lib.mkDefault false;
      man.enable = lib.mkDefault false;
    };

    system.stateVersion = cfg.stateVersion;

    nix.gc.dates = "weekly";
    nix.buildLogRetention = "30d";

    security = {
      sudo = {
        wheelNeedsPassword = false;
        execWheelOnly = true;
      };
    };

    environment.systemPackages = with pkgs; [
      btdu
      lshw
      iotop
      below
      mdadm
      parted
      dhcpcd
      efivar
      procps
      usbtop
      sysstat
      ethtool
      keyutils
      libkcapi
      cryptsetup
      lm_sensors
      inotify-info
      inotify-tools
      ghostty.terminfo
      ipset
      bridge-utils

      config.boot.kernelPackages.vm-tools
    ];

    programs = {
      nano.enable = false;
      mtr.enable = true;
      compsize.enable = true;
      btrfs-heatmap.enable = true;
      # sshfs (base packages) needs the fusermount3 wrapper.
      fuse.enable = true;

      tmux = {
        enable = true;
        keyMode = "vi";
        historyLimit = 1000000;
      };

      neovim = {
        enable = true;
        vimAlias = true;
        defaultEditor = true;
      };
    };

    networking.firewall.logRefusedConnections = false;

    systemd.services.dbus = {
      restartIfChanged = false;
      reloadIfChanged = lib.mkForce false;
    };

    services = {
      iperf3.enable = true;
      atd.enable = true;

      chrony = {
        enable = true;
        servers = [ "time.cloudflare.com" ];
        initstepslew.threshold = 1;
        extraConfig = ''
          makestep 1 -1
        '';
      };

      locate = {
        enable = true;
        package = pkgs.plocate;
        prunePaths = [ "/home/.btrfs" ];
      };
    };
  };
}
