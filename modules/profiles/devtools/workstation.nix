# Heavier dev tools for workstations (../workstation and macworx), not
# servers.
{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    josm
    zbar
    cmake
    tesseract

    (
      let
        py = python3.override {
          packageOverrides = _: pyPrev: {
            # ffmpeg/fish get SIGKILL in nix sandbox on darwin
            imageio-ffmpeg = pyPrev.imageio-ffmpeg.overridePythonAttrs { doCheck = false; };
            imageio = pyPrev.imageio.overridePythonAttrs { doCheck = false; };
          };
        };
      in
      py.withPackages (
        ps:
        with ps;
        [
          numpy
          pyyaml
          plotly
          jupyter
          ipython
          pymodbus
          matplotlib
          fonttools
        ]
        ++ fonttools.optional-dependencies.woff
      )
    )
  ];
}
