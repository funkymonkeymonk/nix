# Pi - Minimal terminal coding harness
# AI coding agent CLI with extensible skills, extensions, and themes
{
  lib,
  buildNpmPackage,
  fetchurl,
}:
buildNpmPackage rec {
  pname = "pi-coding-agent";
  version = "1.2.0";

  src = fetchurl {
    url = "https://registry.npmjs.org/@earendil-works/pi-coding-agent/-/pi-coding-agent-${version}.tgz";
    hash = "sha256-Hf7TCPRqaa7Aa/ncIHAN3G/iNwsYmPATNLeJg5dUHmY=";
  };
  npmFlags = ["--install-links"];
  npmDepsHash = "sha256-455zP6xmhS2V4V3MMC31q9jpiD4MO545tKlp5tRNyes=";

  postPatch = ''
    cp ${./package-lock.json} package-lock.json
  '';

  dontNpmBuild = true;

  postInstall = ''
    chmod +x $out/lib/node_modules/@earendil-works/pi-coding-agent/dist/bundle/cli.js
  '';

  meta = with lib; {
    description = "Minimal terminal coding harness - extensible AI coding agent CLI";
    longDescription = ''
      Pi is a minimal terminal coding harness. Adapt pi to your workflows,
      not the other way around, without having to fork and modify pi internals.
      Extend it with TypeScript Extensions, Skills, Prompt Templates, and Themes.

      Features:
      - Interactive, print, JSON, and RPC modes
      - Session management with branching and compaction
      - Extensible via npm/git packages
      - Multiple LLM provider support (Anthropic, OpenAI, Google, etc.)
    '';
    homepage = "https://github.com/earendil-works/pi";
    license = licenses.mit;
    maintainers = [];
    mainProgram = "pi";
    platforms = platforms.all;
  };
}
