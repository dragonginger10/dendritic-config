# Prosody trunk, as Snikket runs it: Lua 5.4 and the nightly that
# snikket-server's ansible/snikket.yml pins (prosody.snapshot). nixpkgs ships the
# stable 13.x branch on Lua 5.2, which Snikket's modules aren't tested against.
# The build follows nixpkgs' prosody package, minus its bundled community
# modules (Snikket's set comes from snikket-server).
#
# Bumping: follow snikket-server.nix. The snapshot date names a nightly build of
# https://hg.prosody.im/trunk; pin the revision that nightly was built from. The
# snikket/snikket-server image records it in /usr/lib/prosody/prosody.version
# (2026-12-04 snapshot: "trunk nightly build 2112 (2026-11-29, 2dc91a8d7eb6)").
{
  lib,
  stdenv,
  fetchhg,
  buildPackages,
  icu,
  libidn,
  lua5_4,
  openssl,
  snikket-server,
}:

let
  # luabitop is left out: Lua 5.4 has bitwise operators built in.
  luaEnv = lua5_4.withPackages (
    p: with p; [
      luadbi
      luadbi-sqlite3
      luaexpat
      luafilesystem
      luasec
      luasocket
      luaunbound
      readline
    ]
  );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "prosody-snikket";
  version = "13.99-unstable-2026-11-29";

  src = fetchhg {
    url = "https://hg.prosody.im/trunk";
    rev = "2dc91a8d7eb6";
    hash = "sha256-szcdUOzP/ZzrKYE6Z7hZf+Z3LCrjYmLl8CxqEvktZjM=";
  };

  buildInputs = [
    icu
    libidn
    luaEnv
    openssl
  ];

  configureFlags = [
    "--ostype=linux"
    "--with-lua-bin=${lib.getBin buildPackages.lua5_4}/bin"
    "--with-lua-include=${luaEnv}/include"
    "--with-lua=${luaEnv}"
    "--c-compiler=${stdenv.cc.targetPrefix}cc"
    "--linker=${stdenv.cc.targetPrefix}cc"
  ];
  configurePlatforms = [ ];

  # Don't search for configs in the Nix store when running prosodyctl.
  buildFlags = [
    "INSTALLEDCONFIG=/etc/prosody"
    "INSTALLEDDATA=/var/lib/prosody"
  ];

  postBuild = ''
    make -C tools/migration
  '';

  # mod_snikket_version reports snikket.version as the server version.
  postInstall = ''
    make -C tools/migration install
    echo "Snikket ${snikket-server.version}" > $out/lib/prosody/snikket.version
  '';

  passthru = {
    # The NixOS prosody module enables whatever is listed here; Snikket's
    # modules are enabled by the snikket module instead.
    communityModules = [ ];
    # Trunk moves daily, but the right rev is whichever one snikket-server
    # pins, so .github/check-upstream.py checks snikket-server instead.
    upstreamFollows = "snikket-server";
  };

  meta = {
    description = "Prosody XMPP server, trunk snapshot used by Snikket";
    homepage = "https://prosody.im";
    changelog = "https://hg.prosody.im/trunk/log";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "prosody";
    platforms = lib.platforms.linux;
  };
})
