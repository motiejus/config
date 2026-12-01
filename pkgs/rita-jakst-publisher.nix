{
  zig,
  stdenvNoCC,
  fetchgit,
  removeReferencesTo,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "rita-jakst-publisher";
  version = "0-unstable-2026-12-01";

  src = fetchgit {
    url = "https://git.jakstys.lt/rita.jakstys.lt.git";
    rev = "132dbcdcbf8143c83400ba93978a2e4ae31500cd";
    hash = "sha256-Hy7Qo8O43HzTcRdwG2YeawSeCGYoc9Z3T+ZNQYvx0IY=";
  };

  zigDeps = zig.fetchDeps {
    inherit (finalAttrs) src pname version;
    hash = "sha256-+ltRmf/ZEjM+R1D2Hf/5+lsNYygRquAWN1rA0IwAXt4=";
  };

  postConfigure = ''
    ln -s ${finalAttrs.zigDeps} "$ZIG_GLOBAL_CACHE_DIR/p"
  '';

  nativeBuildInputs = [
    zig
    removeReferencesTo
  ];

  # A static musl binary, so nothing depends on the build machine's libc.
  zigBuildFlags = [
    "-Dtarget=${stdenvNoCC.hostPlatform.parsed.cpu.name}-linux-musl"
  ];
  zigCheckFlags = finalAttrs.zigBuildFlags;
  doCheck = true;

  postInstall = ''
    install -Dm644 deploy/Caddyfile.snippet \
      $out/share/rita-jakst-publisher/Caddyfile.snippet
  '';

  # Unstripped, so panics print symbolized stack traces; the DWARF's
  # paths into the zig store path must not make zig a runtime dependency.
  postFixup = ''
    remove-references-to -t ${zig} $out/bin/ritad
  '';
  disallowedReferences = [ zig ];

  meta.mainProgram = "ritad";

  passthru.caddyfile = "${finalAttrs.finalPackage}/share/rita-jakst-publisher/Caddyfile.snippet";
})
