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
    # Console and autologin on the serial port too; tty0 last keeps boot
    # messages on screen.
    kernelParams = [
      "console=ttyS0,115200"
      "console=tty0"
    ];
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
    hostName = "vm";
    domain = "jakstys.lt";
    firewall.allowedTCPPorts = [ 22 ];
    hostId = "abefef01";
  };
}
