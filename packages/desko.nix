{
  lib,
  stdenv,
  fetchFromGitHub,
  python3Packages,
  makeWrapper,
  nix-update-script,
  runtimeShell,
  git,
}:

let
  python = python3Packages.python.withPackages (
    ps: with ps; [
      aiohttp
      psutil
      qrcode
      zeroconf
    ]
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "desko";
  version = "0-unstable-2026-08-05";
  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "typewriter03";
    repo = "Desko";
    rev = "c50ad54586bdb684171ce9e2d52ad047c816fd68";
    hash = "sha256-GIQvUWeDtr5pc6a71upSack6GCFwEWDMPk2lhC7WY2M=";
  };

  nativeBuildInputs = [
    makeWrapper
    python
  ];

  # Upstream is a plain checkout: config and the lyric cache are written next
  # to the sources, which is read-only in the store. Redirect both to XDG.
  # Newlines are interpolated rather than literal so `nix fmt` cannot re-indent
  # the exact-match patterns inside these strings.
  postPatch = ''
    substituteInPlace run.py \
      --replace-fail 'BASE_DIR = os.path.dirname(os.path.abspath(__file__))' 'CONFIG_DIR = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config"), "desko")${"\n"}CONFIG_PATH = os.path.join(CONFIG_DIR, "config.json")' \
      --replace-fail '    if not os.path.exists(path):${"\n"}        with open(path, "w", encoding="utf-8") as f:' '    if not os.path.exists(path):${"\n"}        os.makedirs(CONFIG_DIR, exist_ok=True)${"\n"}        with open(path, "w", encoding="utf-8") as f:' \
      --replace-fail '    config = load_config(os.path.join(BASE_DIR, "config.json"))' '    config = load_config(CONFIG_PATH)'

    substituteInPlace desko/server.py \
      --replace-fail '            cfg_path = os.path.join(os.path.dirname(WEB_ROOT), "config.json")${"\n"}            with open(cfg_path, "w", encoding="utf-8") as f:' '            config_dir = os.path.join(${"\n"}                os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config"),${"\n"}                "desko",${"\n"}            )${"\n"}            cfg_path = os.path.join(config_dir, "config.json")${"\n"}            os.makedirs(config_dir, exist_ok=True)${"\n"}            with open(cfg_path, "w", encoding="utf-8") as f:'

    substituteInPlace desko/collectors/lyrics.py \
      --replace-fail 'CACHE_DIR = os.path.join(${"\n"}    os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),${"\n"}    "cache",${"\n"}    "lyrics",${"\n"})' 'CACHE_DIR = os.path.join(${"\n"}    os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache"),${"\n"}    "desko",${"\n"}    "lyrics",${"\n"})'
  '';

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    # server.py resolves WEB_ROOT relative to its own location, so keep the
    # package and web assets in the same tree.
    mkdir -p $out/share/desko $out/bin
    cp -r run.py desko web config.example.json $out/share/desko/

    printf '#!%s${"\n"}exec %s %s/share/desko/run.py "$@"${"\n"}' \
      ${runtimeShell} ${python}/bin/python3 $out > $out/bin/desko
    chmod +x $out/bin/desko

    runHook postInstall
  '';

  postFixup = ''
    wrapProgram $out/bin/desko \
      --prefix PATH : ${lib.makeBinPath [ git ]}
  '';

  passthru.updateScript = nix-update-script {
    # Upstream has no tags/releases; follow the default branch instead.
    extraArgs = [ "--version=branch" ];
  };

  meta = {
    description = "Self-hosted desk dashboard that turns an old phone into a live PC stats display";
    homepage = "https://github.com/typewriter03/Desko";
    changelog = "https://github.com/typewriter03/Desko/commits/${finalAttrs.src.rev}";
    # Upstream is under the custom, non-commercial "Desko Noncommercial License 1.0".
    license = lib.licenses.unfree;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "desko";
    platforms = lib.platforms.linux;
  };
})
