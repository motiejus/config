# The toolshed: a live USB stick that also netboots and serves itself
# (./iso.nix, ./media.nix), and installs hosts/minimal offline.
{
  lib,
  modulesPath,
  pkgs,
  nixpkgs,
  ...
}:
{
  imports = [
    "${modulesPath}/profiles/all-hardware.nix"
    ../../modules
    ../../modules/profiles/btrfs
    ../../modules/profiles/linuxdesktop
    ./iso.nix
  ];

  mj = {
    stateVersion = "25.05";
    timeZone = "UTC";
    username = "nixos";

    base.users = {
      enable = true;
      # Also the ssh password; see services.openssh below.
      user.initialPassword = "nixos";
      root.initialHashedPassword = "";
    };
  };

  boot = {
    # The kernel log and autologin on both; systemd logs through the
    # kernel log, as /dev/console is only the last console (tty0).
    kernelParams = [
      "console=ttyS0,115200"
      "console=tty0"
      "systemd.log_target=kmsg"
      "systemd.show_status=false"
    ];
    consoleLogLevel = 7;
    swraid = {
      enable = true;
      mdadmConf = "PROGRAM ${pkgs.coreutils}/bin/true";
    };
  };
  swapDevices = [ ];

  environment.systemPackages = with pkgs; [
    chntpw # reset Windows passwords
    ms-sys # write Windows boot sectors
  ];

  # Size trims. Each is worth 100+ MiB uncompressed.
  # xfce4-settings needs xapp, whose MATE panel applet pulls in 170 MiB
  # of MATE (libmateweather, mate-panel, marco).
  nixpkgs.overlays = [
    (_: prev: {
      xapp = prev.xapp.overrideAttrs (o: {
        buildInputs = lib.remove prev.mate-panel o.buildInputs;
        mesonFlags = o.mesonFlags ++ [ "-Dmate=false" ];
      });
    })
  ];
  # linuxdesktop has all locales.
  i18n.supportedLocales = lib.mkForce [
    "en_US.UTF-8/UTF-8"
    "lt_LT.UTF-8/UTF-8"
  ];
  # The default registry pins the nixpkgs source into the closure (198
  # MiB). Point `nixpkgs` at the same rev on GitHub instead, so
  # `nix run nixpkgs#foo` reuses the ISO's libraries. It is the global
  # registry: flake inputs, as in a new flake for nixos-install, consult
  # only that one.
  nixpkgs.flake = {
    setFlakeRegistry = false;
    setNixPath = false;
  };
  nix.settings.flake-registry = pkgs.writeText "flake-registry.json" (
    builtins.toJSON {
      version = 2;
      flakes = [
        {
          from = {
            type = "indirect";
            id = "nixpkgs";
          };
          to = {
            type = "github";
            owner = "NixOS";
            repo = "nixpkgs";
            inherit (nixpkgs) rev narHash;
          };
        }
      ];
    }
  );

  services = {
    getty.autologinUser = "nixos";
    # ssh nixos@ with password "nixos" (base/sshd is key-only).
    openssh.settings.PasswordAuthentication = lib.mkForce true;
    tumbler.enable = lib.mkForce false; # thumbnails; pulls in webkitgtk
    xserver.autorun = false;
  };

  security.pam.services.lightdm.text = ''
    auth sufficient pam_succeed_if.so user ingroup wheel
  '';

  networking = {
    hostName = "toolshed";
    domain = "jakstys.lt";
    firewall.allowedTCPPorts = [ 22 ];
    hostId = "abefef01";
  };
}
