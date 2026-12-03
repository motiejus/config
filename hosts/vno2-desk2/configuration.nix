{
  config,
  lib,
  pkgs,
  myData,
  ...
}:
let
  nvme = "/dev/disk/by-id/nvme-WDC_WDS250G2B0C-00PXH0_2043E7802918";
in
{
  imports = [
    ../../modules
    ../../modules/profiles/linuxdesktop
    ../../modules/profiles/desktopapps
    ../../modules/profiles/btrfs
    ../../modules/profiles/physical
    ../../modules/profiles/coding-agent
  ];

  services.xserver.desktopManager.xfce.enableScreensaver = false;

  age.secrets = {
    motiejus-passwd-hash.file = ../../secrets/motiejus_passwd_hash.age;
    root-passwd-hash.file = ../../secrets/root_passwd_hash.age;
    syncthing-key.file = ../../secrets/vno2-desk2/syncthing/key.pem.age;
    syncthing-cert.file = ../../secrets/vno2-desk2/syncthing/cert.pem.age;
  };

  boot = {
    kernelPackages = pkgs.linuxPackages; # LTS
    initrd = {
      availableKernelModules = [
        "xhci_pci"
        "thunderbolt"
        "ahci"
        "usbhid"
        "tpm_tis"
      ];
    };
  };

  swapDevices = [ { device = "${nvme}-part2"; } ];

  fileSystems = {
    "/" = {
      device = "${nvme}-part3";
      fsType = "btrfs";
      options = [ "compress=zstd" ];
    };
    "/boot" = {
      device = "${nvme}-part1";
      fsType = "vfat";
    };
  };

  hardware.cpu.intel.updateMicrocode = true;
  nixpkgs.hostPlatform = "x86_64-linux";

  home-manager.users.${config.mj.username} = {
    # gpg-agent still handles GPG, while ssh-tpm-agent owns SSH_AUTH_SOCK.
    services.gpg-agent.enableSshSupport = lib.mkForce false;
    services.ssh-tpm-agent.enable = true;
  };

  users.users.irena = {
    isNormalUser = true;
    extraGroups = [
      "networkmanager"
      "users"
    ];
    password = "";
  };

  services = {
    displayManager.autoLogin.user = lib.mkForce "irena";

    nsd = {
      enable = true;
      interfaces = [
        "0.0.0.0"
        "::"
      ];
      zones = {
        "jakstys.lt.".data = myData.jakstysLTZone;
      };
    };
  };

  home-manager.users.irena = {
    home = {
      stateVersion = "25.05";
      language.base = "lt_LT.UTF-8";
      sessionVariables = {
        LANGUAGE = "lt:ru:en";
      };
    };

    programs = {
      bash.enable = true;

      firefox = {
        enable = true;
        package = pkgs.firefox-bin; # the agent sandboxes ship it already
        configPath = ".mozilla/firefox";
        languagePacks = [
          "lt"
          "ru"
        ];
        profiles.default = {
          isDefault = true;
          extensions.packages = with pkgs.nur.repos.rycee.firefox-addons; [
            ublock-origin
            consent-o-matic
            multi-account-containers
          ];
          settings = {
            "intl.locale.requested" = "lt,ru,en-US";
          };
        };
      };
    };
  };

  security = {
    tpm2.enable = true;

    polkit = {
      enable = true;
      extraConfig = ''
        polkit.addRule(function(action, subject) {
          if (action.id == "org.freedesktop.login1.power-off" ||
              action.id == "org.freedesktop.login1.power-off-multiple-sessions" ||
              action.id == "org.freedesktop.login1.reboot" ||
              action.id == "org.freedesktop.login1.reboot-multiple-sessions") {

            if (subject.isInGroup("root") || subject.user == "motiejus") {
              return polkit.Result.YES;
            }

            // Deny for everyone else
            return polkit.Result.NO;
          }
        });
      '';
    };
  };

  mj = {
    stateVersion = "25.05";
    timeZone = "Europe/Vilnius";
    username = "motiejus";

    base = {
      users = {
        enable = true;
        root.hashedPasswordFile = config.age.secrets.root-passwd-hash.path;
        user = {
          hashedPasswordFile = config.age.secrets.motiejus-passwd-hash.path;
          extraGroups = [ config.security.tpm2.tssGroup ];
        };
      };
    };

    services = {
      mb-type-fonts.enable = true;

      node_exporter.enable = true;
      ping_exporter.enable = true;

      syncthing = {
        enable = true;
        user = "irena";
        group = "users";
        dataDir = "/home/irena";
      };

      tailscale = {
        enable = true;
        verboseLogs = true;
        acceptDNS = true;
      };

      deployerbot.follower = {
        enable = true;
        uidgid = myData.uidgid.updaterbot-deployee;
        publicKeys = [ myData.hosts."fwminex.jakst.vpn".publicKey ];
        sshAllowSubnets = [ myData.subnets.tailscale.sshPattern ];
      };
    };
  };

  environment = {
    systemPackages = with pkgs; [
      kdePackages.kpat
      kdePackages.kmahjongg
      kdePackages.kmines
      kdePackages.ksudoku
      kdePackages.kblocks
      kdePackages.kbounce
      kdePackages.kbreakout
      kdePackages.kgoldrunner
      kdePackages.klickety
      kdePackages.klines
      kdePackages.kollision
      kdePackages.kreversi
      kdePackages.kshisen
      kdePackages.ksquares
      kdePackages.kfourinline
      kdePackages.kiriki

      josm

      supertux
      supertuxkart
      extremetuxracer
      neverball
      pingus
      supermariowar
    ];
  };

  networking = {
    hostId = "c14cbb01";
    hostName = "vno2-desk2";
    domain = "jakst.vpn";
    firewall.rejectPackets = true;
  };
}
