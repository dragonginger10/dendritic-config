# Claude Desktop (official Linux beta), repackaged from Anthropic's apt repo.
#
# Update: check the latest Version in
#   https://downloads.claude.ai/claude-desktop/apt/stable/dists/stable/main/binary-amd64/Packages
# bump `version`, and take the hash from that entry's SHA256 field
# (`nix hash convert --hash-algo sha256 --to sri <hex>`).
#
# Chat and Claude Code work. Cowork (its QEMU VM) is not wired up here.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  dpkg,
  makeShellWrapper,
  wrapGAppsHook3,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  atk,
  cairo,
  cups,
  dbus,
  expat,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  libcap_ng,
  libdrm,
  libgbm,
  libGL,
  libglvnd,
  libnotify,
  libseccomp,
  libsecret,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxkbfile,
  libxrandr,
  libxshmfence,
  libxtst,
  nspr,
  nss,
  pango,
  pipewire,
  systemdLibs,
  util-linux,
  vulkan-loader,
  xdg-utils,
}:

let
  appDir = "lib/claude-desktop";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "claude-desktop";
  version = "19.56994.1";

  src = fetchurl {
    url = "https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/claude-desktop/claude-desktop_${finalAttrs.version}_amd64.deb";
    hash = "sha256-biHfmGlmntU1hb8sbRbouNjwel6ybSWfK9OySQ/oh7A=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    dpkg
    makeShellWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libcap_ng
    libdrm
    libgbm
    libGL
    libnotify
    libseccomp
    libsecret
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxkbfile
    libxrandr
    libxshmfence
    libxtst
    nspr
    nss
    pango
    pipewire
    systemdLibs
    util-linux
  ];

  # dlopen'd at runtime, invisible to autoPatchelf.
  runtimeDependencies = [
    systemdLibs
    libglvnd
    libnotify
    libsecret
    vulkan-loader
  ];

  # The setuid chrome-sandbox can't work from the store; without it Chromium
  # falls back to the user-namespace sandbox (enabled by default on NixOS).
  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --fsys-tarfile "$src" |
      tar --extract --no-same-permissions --no-same-owner \
        --exclude=./usr/lib/claude-desktop/chrome-sandbox
    runHook postUnpack
  '';

  # Electron's binary embeds offsets that stripping would break.
  dontStrip = true;
  # Wrap manually below; wrapping the Electron binary directly breaks its zygote re-exec.
  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/${appDir}" "$out/bin" "$out/share"
    cp -r usr/${appDir}/. "$out/${appDir}/"
    cp -r usr/share/icons "$out/share/icons"
    rm -f "$out/${appDir}/LICENSES.chromium.html"

    install -Dm644 usr/share/applications/com.anthropic.Claude.desktop \
      "$out/share/applications/com.anthropic.Claude.desktop"
    substituteInPlace "$out/share/applications/com.anthropic.Claude.desktop" \
      --replace-fail "Exec=claude-desktop" "Exec=$out/bin/claude-desktop"

    runHook postInstall
  '';

  # The app replaces PATH at startup with a fixed list that lacks the per-user profile,
  # so xdg-open can't find a browser installed by Home Manager and links do nothing.
  # Going through the desktop portal keeps the session's own PATH.
  postFixup = ''
    makeShellWrapper "$out/${appDir}/claude-desktop" "$out/bin/claude-desktop" \
      "''${gappsWrapperArgs[@]}" \
      --suffix PATH : ${lib.makeBinPath [ xdg-utils ]} \
      --set-default NIXOS_XDG_OPEN_USE_PORTAL 1 \
      --prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          libglvnd
          vulkan-loader
        ]
      } \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations}}"
  '';

  meta = {
    description = "Official Claude Desktop app for Linux (beta), from Anthropic's apt repository";
    homepage = "https://claude.com/download";
    downloadPage = "https://code.claude.com/docs/en/desktop-linux";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "claude-desktop";
  };
})
