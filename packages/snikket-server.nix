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
  version = "stable.20260611.1-unstable-2026-12-11";

  src = fetchFromGitHub {
    owner = "snikket-im";
    repo = "snikket-server";
    rev = "7a0dadf34299ea06ecaa6132ef1ceed9bd822806";
    hash = "sha256-ZXwcrqfAz84jeX4OHaTZ1mfiuAWcP8wXvyxTP5B+71E=";
  };

  # prosody_modules.revision in ansible/snikket.yml.
  prosodyModules = fetchhg {
    url = "https://hg.prosody.im/prosody-modules";
    rev = "4c95ab5c5a1f";
    hash = "sha256-R30sCnd1BMQihbGfsITeWvkeoi+/q3gDfhTj4tTeBFw=";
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
