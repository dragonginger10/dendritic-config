# Gramps addons that Gramps Web expects, matching the list upstream's Docker image installs
# (gramps-web-api's Dockerfile.base), minus the PostgreSQL backends we don't use:
#   FilterRules  extra person filters; the relationship graph needs DegreesOfSeparation
#   JSON         JSON import and export
# Built addons come from the gramps-project/addons repo (gramps60/download/). To bump, pin
# its newest master commit and update both hashes.
{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  rev = "686d1d6c78f4b7e56b3da710806b0a2cb36d27f6";
  addon =
    name: hash:
    fetchurl {
      url = "https://raw.githubusercontent.com/gramps-project/addons/${rev}/gramps60/download/${name}.addon.tgz";
      inherit hash;
    };
in
stdenvNoCC.mkDerivation {
  pname = "gramps-web-addons";
  version = "0-unstable-2026-12-13";

  srcs = [
    (addon "FilterRules" "sha256-Y2YCR34C8nlzZoqqU8tQ9A90reFzuDRUnxWmZ+aLEbU=")
    (addon "JSON" "sha256-itrMBRyitxlV45ZKEttXzg+hykcTQmguUa/XHCktYSQ=")
  ];
  sourceRoot = ".";

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r FilterRules JSON $out/
    runHook postInstall
  '';

  # Read by check-upstream.py: compare against the addons repo's master branch.
  passthru.src = {
    owner = "gramps-project";
    repo = "addons";
    inherit rev;
  };

  meta = {
    description = "Gramps addons used by Gramps Web (FilterRules, JSON)";
    homepage = "https://github.com/gramps-project/addons";
    license = lib.licenses.gpl2Plus;
    maintainers = with lib.maintainers; [ dragonginger ];
    platforms = lib.platforms.all;
  };
}
