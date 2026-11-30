{
  buildGoModule,
  compressDrvWeb,
  fetchgit,
  runCommand,
}:

let
  src = fetchgit {
    url = "https://git.jakstys.lt/rita.jakstys.lt.git";
    rev = "3a1936e657bbd87ab702b9daca1983a30f0cb370";
    hash = "sha256-OSl4IXhlVsiZOM2hfVtychQAVNQnfrNguuB1SqZDo/k=";
  };
  compressedAdminAssets = compressDrvWeb (runCommand "rita-jakst-publisher-admin-assets" { } ''
    mkdir -p $out/{static,assets}
    cp ${src}/static/{admin.css,admin.js} $out/static/
    cp ${src}/assets/prose.css $out/assets/
  '') { };
  adminAssets = runCommand "rita-jakst-publisher-admin-assets-etag" { } ''
    cp -rL --no-preserve=mode ${compressedAdminAssets} $out
    find $out -type f ! -name '*.etag' | while read -r f; do
      h=$(sha256sum "$f")
      printf '"%s"' "''${h:0:32}" > "$f.etag"
    done
  '';
in
buildGoModule (finalAttrs: {
  pname = "rita-jakst-publisher";
  version = "0-unstable";
  inherit src;
  vendorHash = "sha256-v5NTABRYrLKNIpYkYy8SDOsx3o5WbHOZ8mRy1fa4/ko=";

  # nixpkgs normally removes -trimpath for tests, invalidating the Go cache and
  # recompiling go-sqlite3's large CGO amalgamation.
  checkPhase = ''
    runHook preCheck

    for pkg in $(getGoDirs test); do
      buildGoDir test "$pkg"
    done

    runHook postCheck
  '';

  postInstall = ''
    install -Dm644 ${src}/deploy/Caddyfile.snippet \
      $out/share/rita-jakst-publisher/Caddyfile.snippet
  '';

  meta.mainProgram = "rita.jakstys.lt";

  passthru = {
    inherit adminAssets;
    caddyfile = "${finalAttrs.finalPackage}/share/rita-jakst-publisher/Caddyfile.snippet";
  };
})
