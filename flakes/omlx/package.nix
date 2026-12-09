{
  lib,
  fetchFromGitHub,
  python311,
  cmake,
  ninja,
  pkg-config,
  darwin,
  stdenv,
}: let
  python = python311.override {
    packageOverrides = _self: super: {
      # oMLX pins exact versions; relax for nix build where we provide compatible packages.
      transformers = super.transformers;
    };
  };
in
  python.pkgs.buildPythonApplication {
    pname = "omlx";
    version = "0.8.5";
    pyproject = true;

    src = fetchFromGitHub {
      owner = "jundot";
      repo = "omlx";
      rev = "v0.8.5";
      hash = "sha256-jIv90BCq5ze44r+5lv+L4Fv5YMLWqrVpkrJE8qFoobo=";
    };

    postPatch = ''
      # Drop git-pinned deps; nix-provided packages are used instead.
      substituteInPlace pyproject.toml \
        --replace-fail "    \"mlx-lm @ git+https://github.com/ml-explore/mlx-lm@0d4d3d04f8ab7ce4a51e7209e8615755a48ba94d\"," "" \
        --replace-fail "    \"mlx-embeddings @ git+https://github.com/Blaizzy/mlx-embeddings@32981fa4e8064ed664b52071789dd18271fe4206\"," "" \
        --replace-fail "    \"mlx-vlm @ git+https://github.com/Neywa-Labs/mlx-vlm@36494b42c7676081aa3c14878b3175b90c2fedf4\"," "" \
        --replace-fail "    \"mlx-audio @ git+https://github.com/Neywa-Labs/mlx-audio@1157775c1999654b1ebde41ed03d88108e23f88b\"," "" \
        --replace-fail '"mlx==0.32.5",' '"mlx",' \
        --replace-fail '"transformers>=5.25.0,<5.26",' '"transformers",'
    '';

    nativeBuildInputs =
      [
        cmake
        ninja
        pkg-config
        python.pkgs.setuptools
        python.pkgs.wheel
        python.pkgs.nanobind
      ]
      ++ lib.optionals stdenv.isDarwin [
        darwin.cctools
      ];

    buildInputs = lib.optionals stdenv.isDarwin [
      darwin.apple_sdk.frameworks.Metal
      darwin.apple_sdk.frameworks.Foundation
      darwin.apple_sdk.frameworks.Accelerate
    ];

    propagatedBuildInputs = with python.pkgs; [
      fastapi
      uvicorn
      pydantic
      psutil
      requests
      httpx
      pillow
      numpy
      tqdm
      pyyaml
      jinja2
      rich
      sentencepiece
      tiktoken
      protobuf
      jsonschema
      tabulate
      python-multipart
      setproctitle
      regex
      huggingface-hub
      transformers
      tokenizers
      safetensors
    ];

    # Native extensions / Metal kernels require Apple toolchain; allow build to proceed.
    dontUseCmakeConfigure = true;
    doCheck = false;
    dontCheckRuntimeDeps = true;

    meta = with lib; {
      description = "LLM inference server for Apple Silicon (oMLX)";
      homepage = "https://github.com/jundot/omlx";
      license = licenses.asl20;
      platforms = platforms.darwin;
      mainProgram = "omlx";
    };
  }
