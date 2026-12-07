{
  lib,
  rustPlatform,
  fetchFromGitHub,
  nix-update-script,
  pkg-config,
  wrapGAppsHook3,
  glib-networking,
  gtk3,
  libsoup_3,
  webkitgtk_4_1,
  xdg-utils,
  zlib-cli,
  annas-archive-cli,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "fazelib";
  # Upstream's only tag (v1.0) predates the native Linux support merged on main.
  version = "1.0.0-unstable-2026-12-04";
  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "kopykatA";
    repo = "Fazelib";
    rev = "7031be5ad7db5ac3e8fdad40c68140f7255297d1";
    hash = "sha256-eMfek41o0pxAE7IRk+FX5secgots0KVKtZA3QGq59IA=";
  };

  cargoHash = "sha256-9PobLfYY4wrhvAxKh+gUqGItDhmt5jXH6L0//saJK/M=";

  nativeBuildInputs = [
    pkg-config
    wrapGAppsHook3
  ];

  buildInputs = [
    glib-networking
    gtk3
    libsoup_3
    webkitgtk_4_1
  ];

  postPatch = ''
    substituteInPlace packaging/fazelib.desktop \
      --replace-fail 'Exec=/usr/bin/fazelib' 'Exec=fazelib'
  '';

  postInstall = ''
    install -Dm644 packaging/fazelib.desktop $out/share/applications/fazelib.desktop
    install -Dm644 icons/32x32.png $out/share/icons/hicolor/32x32/apps/fazelib.png
    install -Dm644 icons/128x128.png $out/share/icons/hicolor/128x128/apps/fazelib.png
    install -Dm644 icons/128x128@2x.png $out/share/icons/hicolor/256x256/apps/fazelib.png
  '';

  # "Open library folder" shells out to xdg-open. Searches run the zlib and
  # anna CLIs found on PATH; they are suffixed so a user-installed copy wins.
  preFixup = ''
    gappsWrapperArgs+=(
      --prefix PATH : ${lib.makeBinPath [ xdg-utils ]}
      --suffix PATH : ${
        lib.makeBinPath [
          zlib-cli
          annas-archive-cli
        ]
      }
    )
  '';

  passthru.updateScript = nix-update-script {
    extraArgs = [ "--version=branch" ];
  };

  meta = {
    description = "Desktop e-book library, Z-Library & Anna's Archive CLI companion, and reader";
    homepage = "https://github.com/kopykatA/Fazelib";
    changelog = "https://github.com/kopykatA/Fazelib/commits/${finalAttrs.src.rev}";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "fazelib";
    platforms = lib.platforms.linux;
  };
})
