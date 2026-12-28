# Snikket's server-side Prosody plugins: Snikket's own modules plus the
# community modules it enables, in one plugin directory, as in the Docker image.
#
# Bumping: this pin sets the others. After moving `rev`, check the new
# ansible/snikket.yml and update the prosody-modules rev below and the Prosody
# trunk rev in prosody-snikket.nix to match. Then diff ansible/files/prosody.cfg.lua
# and port any change to modules/services/server/snikket/snikket.nix.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  fetchhg,
  unstableGitUpdater,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "snikket-server";
  version = "stable.20261222-unstable-2026-12-21";

  src = fetchFromGitHub {
    owner = "snikket-im";
    repo = "snikket-server";
    rev = "4276b7f793226376310e5b837ff9ed627f0e2e93";
    hash = "sha256-7K8L5NHgXso+Kwq3jyM7So1bYm/CRne5xNCrfxeAxNU=";
  };

  # prosody_modules.revision in ansible/snikket.yml.
  prosodyModules = fetchhg {
    url = "https://hg.prosody.im/prosody-modules";
    rev = "ab902813457c";
    hash = "sha256-6mzr4XSC7UeRQ/jtyTKcK9kmaY2nxHLBhM6Tpb2Tl6o=";
  };

  dontConfigure = true;
  dontBuild = true;

  # The module lists come from the two "Enable wanted modules" loops in
  # ansible/tasks/prosody.yml, so a bump picks up added or dropped modules.
  # A listed module that doesn't exist fails the build.
  installPhase = ''
    runHook preInstall

    modules_from() {
      awk -v task="$1" '
        index($0, "- name: Enable wanted modules (" task ")") { on = 1; next }
        on && /^- name:/ { exit }
        on && $1 == "-" && $2 ~ /^mod_/ { print $2 }
      ' ansible/tasks/prosody.yml | sort -u
    }

    community=$(modules_from prosody-modules)
    snikket=$(modules_from snikket-modules)
    test -n "$community" && test -n "$snikket"

    mkdir -p $out/lib/prosody/modules $out/share/snikket
    for m in $community; do
      cp -r ${finalAttrs.prosodyModules}/$m $out/lib/prosody/modules/
    done
    for m in $snikket; do
      cp -r snikket-modules/$m $out/lib/prosody/modules/
    done

    install -Dm644 ansible/files/snikket-logo.png $out/share/snikket/logo.png

    runHook postInstall
  '';

  passthru.updateScript = unstableGitUpdater { };

  meta = {
    description = "Snikket's Prosody modules and the community modules it enables";
    homepage = "https://github.com/snikket-im/snikket-server";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [ dragonginger ];
    platforms = lib.platforms.all;
  };
})
