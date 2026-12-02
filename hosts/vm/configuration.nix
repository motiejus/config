# The live toolshed, shared by ./iso.nix (`vm`) and ./netboot.nix
# (`vm-netboot`).
{
  lib,
  modulesPath,
  pkgs,
  config,
  self,
  nixpkgs,
  ...
}:
let
  home = config.users.users.${config.mj.username}.home;
in
{
  imports = [
    "${modulesPath}/profiles/all-hardware.nix"
    ../../modules
    ../../modules/profiles/btrfs
    ../../modules/profiles/linuxdesktop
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
    kernelPackages = pkgs.linuxPackages_latest;
    # Console and autologin on the serial port too; tty0 last keeps boot
    # messages on screen.
    kernelParams = [
      "console=ttyS0,115200"
      "console=tty0"
    ];
    # The NixOS installer's profiles/base.nix has these too; zfs is left
    # out (does not build for linuxPackages_latest).
    supportedFilesystems = [
      "cifs"
      "f2fs"
    ];
    # The rest of the NixOS installer (profiles/installation-device.nix):
    # mdadm arrays, and the build tools every nixos-install needs.
    swraid = {
      enable = true;
      mdadmConf = "PROGRAM ${pkgs.coreutils}/bin/true";
    };
    kernel.sysctl."vm.overcommit_memory" = "1";
  };
  system.extraDependencies =
    with pkgs;
    [
      stdenvNoCC
      busybox
      makeInitrdNGTool
    ]
    ++ jq.all;

  swapDevices = [ ];

  environment.systemPackages = with pkgs; [
    chntpw # reset Windows passwords
    ms-sys # write Windows boot sectors
  ];

  # A writable git copy of this flake in ~/config, for
  # `nixos-rebuild test --flake ~/config` or `nixos-install`.
  systemd.services.config-to-home =
    let
      sync = pkgs.replaceVars ./sync-upstream {
        rev = self.rev or (lib.removeSuffix "-dirty" self.dirtyRev);
      };
    in
    {
      description = "Copy the config flake to ~/config";
      wantedBy = [ "multi-user.target" ];
      after = [ "local-fs.target" ];
      unitConfig.ConditionPathExists = "!${home}/config";
      path = [ pkgs.git ];
      serviceConfig = {
        Type = "oneshot";
        User = config.mj.username;
      };
      script = ''
        cp -r --reflink=auto ${self} ${home}/config
        chmod -R u+w ${home}/config
        cd ${home}/config
        git init -q -b main
        git add -A
        git -c user.name=nixos -c user.email=nixos@localhost \
          commit -q -m "config ${self.rev or self.dirtyRev}"
        git remote add origin https://git.jakstys.lt/config.git
        install -m 755 ${sync} sync-upstream
        echo /sync-upstream >> .git/info/exclude
      '';
    };

  # Size trims for the ISO. Each is worth 100+ MiB uncompressed.
  programs.bcc.enable = lib.mkForce false; # bundles clang + llvm
  i18n.supportedLocales = lib.mkForce [
    "en_US.UTF-8/UTF-8"
    "lt_LT.UTF-8/UTF-8"
  ];
  # The default registry pins the nixpkgs source into the closure (198
  # MiB). Point `nixpkgs` at the same rev on GitHub instead, so
  # `nix run nixpkgs#foo` reuses the ISO's libraries.
  nixpkgs.flake = {
    setFlakeRegistry = false;
    setNixPath = false;
  };
  nix.registry.nixpkgs.to = {
    type = "github";
    owner = "NixOS";
    repo = "nixpkgs";
    inherit (nixpkgs) rev narHash;
  };

  services = {
    getty.autologinUser = "nixos";
    # ssh nixos@ with password "nixos" (base/sshd is key-only).
    openssh.settings.PasswordAuthentication = lib.mkForce true;
    autorandr.enable = true;
    tumbler.enable = lib.mkForce false; # thumbnails; pulls in webkitgtk
    xserver.autorun = false;
  };

  security.pam.services.lightdm.text = ''
    auth sufficient pam_succeed_if.so user ingroup wheel
  '';

  networking = {
    domain = "jakstys.lt";
    firewall.allowedTCPPorts = [ 22 ];
    hostId = "abefef01";
  };
}
