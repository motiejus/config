# A small xfce desktop with tools to debug a computer or its network,
# in the spirit of debian-live. Anything personal or heavyweight lives
# in ../workstation, ../desktopapps or ../devtools. Command-line basics
# come from modules/base and modules/linuxbase.
{
  lib,
  pkgs,
  config,
  ...
}:
let
  inherit (config.mj) username;
in
{
  imports = [
    ../terminal
    ../basedesktop
  ];

  config = {
    boot.supportedFilesystems = [
      "cifs" # mount -t cifs; Thunar's smb:// is gvfs with samba
      "exfat"
      "ntfs"
      "xfs"
    ];

    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
    };

    networking.networkmanager.enable = true;
    # https://discourse.nixos.org/t/nixos-rebuild-switch-upgrade-networkmanager-wait-online-service-failure/30746
    systemd.services.NetworkManager-wait-online.enable = false;
    # nixpkgs binds /dev/rfkill into it, which exists only with Wi-Fi or
    # Bluetooth hardware; without, skip instead of failing.
    systemd.services.wpa_supplicant.unitConfig.ConditionPathExists = "/dev/rfkill";

    i18n.supportedLocales = [
      "en_US.UTF-8/UTF-8"
      "lt_LT.UTF-8/UTF-8"
      "de_DE.UTF-8/UTF-8"
      "es_ES.UTF-8/UTF-8"
      "uk_UA.UTF-8/UTF-8"
      "ru_RU.UTF-8/UTF-8"
    ];

    security.rtkit.enable = true;

    # The default font set minus noto-fonts-cjk (117 MiB);
    # unifont still covers CJK. workstation adds the broad set.
    fonts.enableDefaultPackages = false;
    fonts.packages = with pkgs; [
      dejavu_fonts
      freefont_ttf
      gyre-fonts
      liberation_ttf
      unifont
      noto-fonts-color-emoji
    ];

    mj.services.printing.enable = true;

    mj.base.users.user.extraGroups = [
      "networkmanager"
      "wireshark"
    ];

    services = {
      # graphical-desktop.nix enables it; mbrola voices alone are 645 MiB.
      speechd.enable = false;
      blueman.enable = true;
      udev.packages = [ pkgs.yubikey-personalization ];
      gnome.gnome-keyring.enable = true;

      pipewire = {
        enable = true;
        alsa.enable = true;
        pulse.enable = true;
      };

      logind.settings.Login = {
        HandlePowerKey = "suspend";
        HandlePowerKeyLongPress = "poweroff";
        HandleLidSwitchExternalPower = "ignore";
      };

      avahi = {
        enable = true;
        nssmdns4 = true;
        openFirewall = true;
      };

      xserver = {
        enable = true;
        xkb = {
          layout = "us,lt";
          options = "grp:alt_shift_toggle";
        };
        desktopManager.xfce.enable = true;
        displayManager.lightdm.enable = true;
      };

      displayManager = {
        defaultSession = lib.mkDefault "xfce";
        autoLogin = {
          enable = true;
          user = username;
        };
      };
    };

    programs = {
      nm-applet.enable = true;
      command-not-found.enable = false;

      firefox = {
        enable = true;
        package = pkgs.firefox-bin;
        languagePacks = [
          "en-US"
          "lt"
        ];
      };

      wireshark = {
        enable = true;
        package = pkgs.wireshark;
      };
    };

    environment.systemPackages = with pkgs; [
      # disks and filesystems
      f3 # flash fraud detection
      nwipe
      ioping
      sdparm
      hdparm
      mtools
      gparted
      gptfdisk
      nvme-cli
      ddrescue
      testdisk # + photorec
      partclone
      fsarchiver
      exfatprogs
      squashfs-tools
      gsmartcontrol
      gnome-disk-utility

      # hardware
      inxi
      hwinfo
      dmidecode
      i2c-tools
      memtester
      stress-ng
      v4l-utils
      alsa-utils
      efibootmgr
      nvtopPackages.amd
      nvtopPackages.intel

      # recovering a system
      gdb
      strace
      rclone

      # network
      iw
      ntp
      bmon
      ipcalc
      picocom
      minicom
      tcpflow
      wavemon
      arp-scan
      nethogs
      iptraf-ng
      miniupnpc
      traceroute
      wirelesstools
      netcat-openbsd

      # remote desktop: remmina is the client (VNC, RDP), x11vnc the server
      x11vnc
      remmina
      freerdp # rdesktop was removed in 26.11

      gnumake

      # desktop basics
      mpv
      imv
      xev
      xclip
      arandr
      evince
      xdotool
      galculator
      pavucontrol
      libqalculate # qalc
    ];

    home-manager.users.${username} = {
      xdg.configFile."gdb/gdbinit".text = ''
        set style address foreground yellow
        set style function foreground cyan
        set style string foreground magenta
      '';

      services.gpg-agent = {
        enable = true;
        enableSshSupport = true;
        pinentry.package = pkgs.pinentry-gnome3;
      };
    };
  };
}
