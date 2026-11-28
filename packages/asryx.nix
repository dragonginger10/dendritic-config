{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchurl,
  cmake,
  ninja,
  makeWrapper,
  bash,
  curl,
  libnotify,
  pipewire,
  alsa-utils,
  wl-clipboard,
  xclip,
  nix-update-script,
}:

let
  # Pinned in upstream's package/lib/deps/whisper-cpp.sh (DEP_REV).
  whisper-cpp-src = fetchFromGitHub {
    owner = "ggml-org";
    repo = "whisper.cpp";
    rev = "fc674574ca27cac59a15e5b22a09b9d9ad62aafe";
    hash = "sha256-UFp62iUGrB57WZc3/N+L/8+NSeagan9ftAoTz6Yzqlk=";
  };

  # Pinned in upstream's package/lib/_constants.sh (ASRYX_VAD_MODEL_*).
  vad-model = fetchurl {
    url = "https://huggingface.co/ggml-org/whisper-vad/resolve/9ffd54a1e1ee413ddf265af9913beaf518d1639b/ggml-silero-v6.2.0.bin";
    hash = "sha256-KqJpt4XutTqCmDogUB3ffB2cSOM6tjpBORrGyff7aYc=";
  };

  # Tools asryx shells out to at runtime.
  runtimePath = lib.makeBinPath [
    bash
    curl # whisper.cpp's model downloader
    pipewire # pw-record
    alsa-utils # arecord (fallback)
    wl-clipboard # wl-copy
    xclip # X11 fallback
    libnotify # notify-send
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "asryx";
  version = "2.0.1";
  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "rccyx";
    repo = "asryx";
    tag = "v${finalAttrs.version}";
    hash = "sha256-8D+p3+oRX/N76h6hNiQFbF809mn86Sbn25lAWKcUsx4=";
  };

  nativeBuildInputs = [
    cmake
    ninja
    makeWrapper
  ];

  # Upstream expects a mutable whisper.cpp checkout under ~/.local/share/asryx
  # (created by its install script). Point it at the Nix store instead:
  #  - build against the pinned whisper.cpp source,
  #  - look for the downloader and quantizer under $out/share/asryx/whisper.cpp,
  #  - download models straight into ~/.local/share/asryx/models (writable),
  #  - read the VAD model from the store,
  #  - drop -march=native so the binary is reproducible and portable.
  postPatch = ''
    substituteInPlace CMakeLists.txt \
      --replace-fail '"$ENV{HOME}/.local/share/asryx/deps/whisper.cpp"' '"${whisper-cpp-src}"' \
      --replace-fail 'target_compile_options(asryx PRIVATE -march=native)' ""

    substituteInPlace src/model/store.cpp \
      --replace-fail \
        'return dir / std::string(constants::paths::VAD_MODEL_FILE);' \
        '(void)dir; return std::filesystem::path("${vad-model}");' \
      --replace-fail \
        'return platform::get_home_relative_path(std::string(constants::paths::whisper_checkout_rel));' \
        'return yx::ok(std::filesystem::path("${placeholder "out"}/share/asryx/whisper.cpp"));' \
      --replace-fail \
        'return source_dir / "models" / ("ggml-" + name + ".bin");' \
        '(void)source_dir; return model_dir().value_or(std::filesystem::path{"/tmp"}) / ("ggml-" + name + ".bin");'

    substituteInPlace src/model/model.cpp \
      --replace-fail 'std::filesystem::exists(*source_dir / ".git")' 'std::filesystem::exists(*downloader)' \
      --replace-fail \
        'R"(cd "$1" && bash ./models/download-ggml-model.sh "$2")"' \
        'R"(mkdir -p "$3" && bash "$1/models/download-ggml-model.sh" "$2" "$3")"' \
      --replace-fail \
        'source_dir->string(), name});' \
        'source_dir->string(), name, store::model_dir().value_or(std::filesystem::path{"/tmp"}).string()});'
  '';

  cmakeFlags = [
    (lib.cmakeBool "GGML_NATIVE" false)
  ];

  installPhase = ''
    runHook preInstall

    install -Dm755 asryx -t $out/bin
    install -Dm755 bin/whisper-quantize -t $out/share/asryx/whisper.cpp/build/bin
    install -Dm755 ${whisper-cpp-src}/models/download-ggml-model.sh \
      -t $out/share/asryx/whisper.cpp/models

    runHook postInstall
  '';

  postFixup = ''
    wrapProgram $out/bin/asryx --prefix PATH : ${runtimePath}
  '';

  passthru = {
    inherit whisper-cpp-src vad-model;
    updateScript = nix-update-script { };
  };

  meta = {
    description = "Native C++ speech-to-clipboard toggle for Linux, built on whisper.cpp";
    longDescription = ''
      asryx records audio through the active Linux audio stack, runs
      whisper.cpp recognition in-process, copies the transcript to the
      clipboard and emits a desktop notification. First invocation starts
      recording; the second stops, transcribes and copies.

      Install a model once with `asryx --model install base.en`; models are
      stored in ~/.local/share/asryx/models.
    '';
    homepage = "https://github.com/rccyx/asryx";
    changelog = "https://github.com/rccyx/asryx/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "asryx";
    platforms = lib.platforms.linux;
  };
})
