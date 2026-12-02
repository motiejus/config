# The live ISO parts of ./configuration.nix.
{
  lib,
  pkgs,
  config,
  modulesPath,
  self,
  nixpkgs,
  home-manager,
  agenix,
  flake-utils,
  zig,
  nur,
  ...
}:
let
  home = config.users.users.${config.mj.username}.home;
in
{
  imports = [
    "${modulesPath}/installer/cd-dvd/iso-image.nix"
    ./media.nix
  ];

  image.baseName = lib.mkForce "toolshed-${config.system.nixos.label}";

  isoImage = {
    # zstd -19 saves ~6% but takes 3x longer; xz is no better.
    squashfsCompression = "zstd";
    appendToMenuLabel = " Toolshed";
    makeEfiBootable = true;
    makeUsbBootable = true;
  };

  mj.services.ipxe.enable = true;

  # As in the NixOS installer: nixos-install's mount point and memory.
  systemd.tmpfiles.rules = [ "d /mnt 0755 root root -" ];
  boot.kernel.sysctl."vm.overcommit_memory" = "1";
  # `nixos-install --flake ~/config#minimal` with no network: the system,
  # prebuilt, and the flake inputs its evaluation fetches (as listed by
  # evaluating it into an empty store).
  # NixOS marks its small derivations (etc, units) allowSubstitutes =
  # false; copy them from this store anyway instead of building them.
  nix.settings.always-allow-substitutes = true;
  # Offline, each nix command would retry cache.nixos.org for seconds.
  nix.settings.download-attempts = 1;
  # The installer's build tools come too, for anything slightly different.
  system.extraDependencies = [
    self.nixosConfigurations.minimal.config.system.build.toplevel
    nixpkgs.outPath
    home-manager.outPath
    agenix.outPath
    flake-utils.outPath
    zig.outPath
    nur.outPath
    nur.inputs.flake-parts.outPath
    pkgs.stdenvNoCC
    pkgs.busybox
    pkgs.makeInitrdNGTool
  ]
  ++ pkgs.jq.all;

  home-manager.users.${config.mj.username}.home.file."README.txt".text = ''
    Sync ~/config with upstream (your changes stay staged):
      ~/config/sync-upstream

    Serve this toolshed over PXE, beside the LAN's DHCP:
      sudo systemctl start ipxe-proxy@<nic>
    or as the router of its own network, the NIC away from NetworkManager:
      sudo nmcli device set <nic> managed no
      sudo systemctl start ipxe-router@<nic>
      sudo systemctl stop ipxe-router@<nic>
      sudo nmcli device set <nic> managed yes

    Install minimal NixOS, no network needed: see hosts/minimal
      sudo nixos-install --flake ~/config#minimal --no-root-passwd

    ssh login, password nixos:
      ssh nixos@<ip>
  '';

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
}
