{
  lib,
  fetchFromGitHub,
  fetchurl,
  python312,
  cmake,
  ninja,
  pkg-config,
  darwin,
  stdenv,
  callPackage,
}: let
  mlxVlm = python.pkgs.buildPythonPackage {
    pname = "mlx-vlm";
    version = "0.8.1";
    pyproject = true;
    src = fetchFromGitHub {
      owner = "Neywa-Labs";
      repo = "mlx-vlm";
      rev = "v0.8.1";
      hash = "sha256-xEHl6GMPllitvB+nRdvZdL8Svx75reqrRV3kmMXVpGc=";
    };
    nativeBuildInputs = with python.pkgs; [setuptools wheel];
    build-system = with python.pkgs; [setuptools wheel];
    # Remove opencv-python and datasets to reduce build graph size; use opencv4 instead.
    # These are only needed for training and video processing, not for inference.
    pythonRemoveDeps = ["opencv-python" "datasets"];
    dependencies = with python.pkgs; [
      mlx
      transformers
      jinja2
      sentencepiece
      miniaudio
      tqdm
      pillow
      requests
      httpx
      llguidance
      opencv4
      fastapi
      python-multipart
      starlette
      uvicorn
      websockets
      numpy
      cryptography
      mlxAudio
    ];
    doCheck = false;
    pythonImportsCheck = ["mlx_vlm.embedding_loader" "mlx_vlm.utils"];
    meta = {
      description = "MLX-VLM runtime required by oMLX";
      homepage = "https://github.com/Neywa-Labs/mlx-vlm";
      license = lib.licenses.mit;
      platforms = lib.platforms.darwin;
    };
  };

  mlxAudio = python.pkgs.buildPythonPackage {
    pname = "mlx-audio";
    version = "0.6.5";
    pyproject = true;
    src = fetchFromGitHub {
      owner = "Neywa-Labs";
      repo = "mlx-audio";
      rev = "1157775c1999654b1ebde41ed03d88108e23f88b";
      hash = "sha256-TA7KtIyqpY63SfRzzkenwSmDoHJYCFY2EfASpd76wE8=";
    };
    nativeBuildInputs = with python.pkgs; [setuptools wheel];
    build-system = with python.pkgs; [setuptools wheel];
    dependencies = with python.pkgs; [
      huggingface-hub
      jinja2
      miniaudio
      mlx
      numpy
      scipy
      sentencepiece
      sounddevice
      tqdm
      transformers
    ];
    doCheck = false;
    pythonImportsCheck = ["mlx_audio"];
    meta = {
      description = "MLX audio runtime required by mlx-vlm";
      homepage = "https://github.com/Blaizzy/mlx-audio";
      license = lib.licenses.mit;
      platforms = lib.platforms.darwin;
    };
  };

  mlxEmbeddings = python.pkgs.buildPythonPackage {
    pname = "mlx-embeddings";
    version = "0.1.0";
    pyproject = true;
    src = fetchFromGitHub {
      owner = "Blaizzy";
      repo = "mlx-embeddings";
      rev = "32981fa4e8064ed664b52071789dd18271fe4206";
      hash = "sha256-cuS/lW8y/dZJOEAtZbsM5rrp2ID5bjWBPaQTAOrdHeU=";
    };
    nativeBuildInputs = with python.pkgs; [setuptools wheel];
    build-system = with python.pkgs; [setuptools wheel];
    dependencies = with python.pkgs; [
      mlx
      mlxVlm
      transformers
      huggingface-hub
    ];
    doCheck = false;
    pythonImportsCheck = ["mlx_embeddings"];
    meta = {
      description = "MLX embedding runtime required by oMLX";
      homepage = "https://github.com/Blaizzy/mlx-embeddings";
      license = lib.licenses.gpl3;
      platforms = lib.platforms.darwin;
    };
  };

  cohereMelody = python.pkgs.buildPythonPackage {
    pname = "cohere-melody";
    version = "0.10.0";
    format = "wheel";
    src = fetchurl {
      url = "https://files.pythonhosted.org/packages/ce/c3/94f0ebf78dbb959c97448e776e2b7d90fb2248d178d4d300c7ac92aaf481/cohere_melody-0.10.0-cp312-cp312-macosx_11_0_arm64.whl";
      hash = "sha256-WhUl9tCWbF0nVT+5r2NhJxXQMyXUObcWfMDm8ltzEqU=";
    };
    doCheck = false;
    meta = {
      description = "Cohere Harmony parser used by oMLX";
      homepage = "https://github.com/cohere-ai/melody";
      license = lib.licenses.mit;
      platforms = ["aarch64-darwin"];
    };
  };

  python = python312.override {
    packageOverrides = final: prev: {
      # Use the project MLX wheel built for this exact Python 3.12 package set.
      mlx = callPackage ../../packages/mlx-metal {python3Packages = python312.pkgs;};
      # Work around nixpkgs fastapi build missing pdm-backend in some revisions.
      fastapi = prev.fastapi.overridePythonAttrs (old: {
        nativeBuildInputs = (old.nativeBuildInputs or []) ++ [final."pdm-backend"];
      });
      # Its socket-failure tests depend on host networking and fail in Nix's isolated builder.
      asyncssh = prev.asyncssh.overridePythonAttrs (_: {doCheck = false;});
      # This redirect-chain test intermittently raises an unraisable generator exception in the sandbox.
      openai = prev.openai.overridePythonAttrs (old: {
        disabledTestPaths =
          (old.disabledTestPaths or [])
          ++ [
            "tests/lib/test_azure_redirects.py::test_sync_redirect_options_and_chain"
          ];
      });
      # Mistral Common's upper bound excludes the current NumPy; its runtime has been smoke-tested with this interpreter's NumPy.
      mistral-common = prev.mistral-common.overridePythonAttrs (old: {
        pythonRelaxDeps = (old.pythonRelaxDeps or []) ++ ["numpy"];
      });
      # Its bad-URL test is affected by host proxy redirects in isolated Nix builds.
      websocket-client = prev.websocket-client.overridePythonAttrs (old: {
        disabledTests = (old.disabledTests or []) ++ ["test_bad_urls"];
      });
      # Its multiprocess shared-lock tests use a hardcoded 1.5s timeout that flakes on a slow CI runner.
      portalocker = prev.portalocker.overridePythonAttrs (old: {
        disabledTests = (old.disabledTests or []) ++ ["test_shared_processes"];
      });
      # These GDAL tests need external network/SWIFT configuration and fail in the host build environment.
      gdal = prev.gdal.overrideAttrs (old: {
        disabledTests =
          (old.disabledTests or [])
          ++ ["test_ogr_sqlite_25" "test_vsiswift_real_server_errors_d" "test_vsicurl_streaming_real_resource"];
      });
      # Use an ephemeral port for its local responder so tests don't collide with a host service on 8080.
      pook = prev.pook.overridePythonAttrs (old: {
        __darwinAllowLocalNetworking = true;
        postPatch =
          (old.postPatch or "")
          + ''
            substituteInPlace tests/conftest.py --replace-fail 'make_server("127.0.0.1", 8080, app)' 'make_server("127.0.0.1", 0, app)'
            substituteInPlace tests/conftest.py --replace-fail 'yield HttpbinLike("http://", "127.0.0.1:8080")' 'yield HttpbinLike("http://", f"127.0.0.1:{httpd.server_port}")'
          '';
      });
    };
  };
in
  python.pkgs.buildPythonApplication (let
    runtimeImports = [
      "mlx.core"
      "mlx_lm"
      "mlx_vlm.embedding_loader"
      "cohere_melody"
      "mlx_embeddings"
      "omlx.server"
      "omlx.models.embedding"
    ];
  in {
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
      # Drop git-pinned deps / strict pins; nix-provided packages are used instead.
      substituteInPlace pyproject.toml \
        --replace-fail "    \"mlx-lm @ git+https://github.com/ml-explore/mlx-lm@0d4d3d04f8ab7ce4a51e7209e8615755a48ba94d\"," "" \
        --replace-fail "    \"mlx-embeddings @ git+https://github.com/Blaizzy/mlx-embeddings@32981fa4e8064ed664b52071789dd18271fe4206\"," "" \
        --replace-fail "    \"mlx-vlm @ git+https://github.com/Neywa-Labs/mlx-vlm@36494b42c7676081aa3c14878b3175b90c2fedf4\"," "" \
        --replace-fail "    \"mlx-audio @ git+https://github.com/Neywa-Labs/mlx-audio@1157775c1999654b1ebde41ed03d88108e23f88b\"," "" \
        --replace-fail '"mlx==0.32.5",' '"mlx",' \
        --replace-fail '"transformers>=5.25.0,<5.26",' '"transformers",' \
        --replace-fail '"nanobind==3.1.0",' '"nanobind",'
      # cmake requirement name varies; relax if present.
      sed -i 's/"cmake>=3.27[.0]*",/"cmake",/g' pyproject.toml
    '';

    nativeBuildInputs =
      [
        cmake
        ninja
        pkg-config
        python.pkgs.setuptools
        python.pkgs.wheel
        python.pkgs.nanobind
        python.pkgs.mlx
        python.pkgs.scikit-build-core
        python.pkgs.cmake
      ]
      ++ lib.optionals stdenv.hostPlatform.isDarwin [
        darwin.cctools
      ];

    buildInputs = [];

    propagatedBuildInputs = with python.pkgs; [
      fastapi
      uvicorn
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
      itsdangerous
      socksio
      ddgs
      openai-harmony
      mistral-common
      markitdown
      lxml
      setproctitle
      regex
      huggingface-hub
      transformers
      tokenizers
      mlx
      mlx-lm
      mlxVlm
      mlxEmbeddings
      cohereMelody
    ];

    pythonImportsCheck = runtimeImports;
    passthru = {
      pythonRuntimeImports = runtimeImports;
      pythonRuntimeMlxVersion = python.pkgs.mlx.version;
    };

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
  })
