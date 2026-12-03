{
  config,
  lib,
  pkgs,
  agenix,
  ...
}:
let
  cfg = config.mj.profiles.devtools;
in
{
  options.mj.profiles.devtools = {
    goPackages = lib.mkOption {
      type = lib.types.raw;
      default = pkgs;
      defaultText = lib.literalExpression "pkgs";
      example = lib.literalExpression "pkgs.pkgs-go";
      description = "Package set providing go and the Go dev tools (delve, staticcheck, gopls, vim-go).";
    };
  };

  config.home-manager.users.${config.mj.username} = {
    imports = [ ../../../shared/home/dev.nix ];
  };
  config.environment.systemPackages = with pkgs; [
    universal-ctags
    cfg.goPackages.go
    cfg.goPackages.delve
    cfg.goPackages.go-tools
    pkgs.zigpkgs."0.17.1"
    binaryen
    fq
    uv
    mdr
    (fio.override { withLibnbd = false; })
    cloc
    ninja
    shfmt
    gnumake
    colordiff
    shellcheck
    virtualenv
    tokei
    caddy
    nginx
    nodejs
    stagit
    bloaty
    skopeo
    gnuplot
    inferno
    binwalk
    undocker
    graphviz
    loccount
    hyperfine
    oath-toolkit
    nixpkgs-review
    git-spice
    git-filter-repo
    deploy-rs
    deadnix
    statix
    nixfmt
    agenix.packages.${pkgs.stdenv.hostPlatform.system}.agenix
  ];
}
