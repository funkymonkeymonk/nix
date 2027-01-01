{
  lib,
  stdenvNoCC,
  fetchurl,
  gnutar,
  gzip,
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

  nativeBuildInputs = [gnutar gzip makeWrapper];
  buildInputs = [nodejs_22];
  dontBuild = true;
  dontStrip = true;
  dontPatchELF = true;
  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/orca-server" "$out/bin"
    tar -xzf "$src" -C "$TMPDIR"
    cp -R "$TMPDIR/orca-server-${version}-linux-x64/." "$out/lib/orca-server/"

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
