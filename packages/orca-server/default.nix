{
  lib,
  stdenvNoCC,
  fetchurl,
  dpkg,
  gnutar,
  gzip,
  jq,
  makeWrapper,
  nodejs_22,
}:
stdenvNoCC.mkDerivation rec {
  pname = "orca-server";
  version = "1.4.329";

  src = fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-server-linux-x64.tar.gz";
    hash = "sha256-icUghPJs2G+3PZuDgUwJeygxt/u/f3dGFpDFL/Hy+bk=";
  };

  webClientDeb = fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-ide_${version}_amd64.deb";
    hash = "sha256-ylouROI3h+pHm4EBmUKhbCtBYSgCyfY/zws48pyAfTo=";
  };

  nativeBuildInputs = [dpkg gnutar gzip jq makeWrapper];
  buildInputs = [nodejs_22];
  passthru.orcaWebClientRoot = "${placeholder "out"}/lib/orca-server/out/web";
  dontBuild = true;
  dontStrip = true;
  dontPatchELF = true;
  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/orca-server" "$out/bin" "$out/lib/orca-server/out/web"
    tar -xzf "$src" -C "$TMPDIR"
    cp -R "$TMPDIR/orca-server-${version}-linux-x64/." "$out/lib/orca-server/"

    # The server-only tarball omits Orca's official browser client. Extract the
    # unpacked, same-release web bundle from the desktop .deb without installing
    # Electron or its desktop dependencies.
    mkdir -p "$TMPDIR/desktop-package"
    dpkg-deb --extract "${webClientDeb}" "$TMPDIR/desktop-package"
    cp -R "$TMPDIR/desktop-package/opt/Orca/resources/app.asar.unpacked/out/renderer/." "$out/lib/orca-server/out/web/"
    chmod -R u+w "$out/lib/orca-server/out/web"
    ${jq}/bin/jq -c 'map(select(. == "web-index.html" or test("^(assets|cmaps|standard_fonts|wasm)/") and (endswith(".map") | not)))' \
      "$out/lib/orca-server/out/web/.orca-web-client-files.json" \
      > "$out/lib/orca-server/out/web/.orca-web-client-files.json.tmp"
    mv "$out/lib/orca-server/out/web/.orca-web-client-files.json.tmp" "$out/lib/orca-server/out/web/.orca-web-client-files.json"

    # Replace Orca's bundled Node with the Nix-managed runtime to avoid
    # executable references to another machine's dynamic linker.
    rm -rf "$out/lib/orca-server/runtimes/node-a7ec1b37e6ff9d187e4198c5b6df9a4eb1c74dd31804fb3bac55cc4ceca1ac01"
    mkdir -p "$out/lib/orca-server/runtimes/node-a7ec1b37e6ff9d187e4198c5b6df9a4eb1c74dd31804fb3bac55cc4ceca1ac01/bin"
    ln -s ${nodejs_22}/bin/node "$out/lib/orca-server/runtimes/node-a7ec1b37e6ff9d187e4198c5b6df9a4eb1c74dd31804fb3bac55cc4ceca1ac01/bin/node"
    chmod +x "$out/lib/orca-server/bin/orca-ide"
    ln -s "$out/lib/orca-server/bin/orca-ide" "$out/bin/orca-ide"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    "$out/bin/orca-ide" --version
    test -s "$out/lib/orca-server/out/web/web-index.html"
    test -s "$out/lib/orca-server/out/web/.orca-web-client-files.json"
  '';

  meta = {
    description = "Orca headless remote coding server and CLI";
    homepage = "https://orca.dev";
    license = lib.licenses.unfree;
    sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
    platforms = ["x86_64-linux"];
    mainProgram = "orca-ide";
  };
}
