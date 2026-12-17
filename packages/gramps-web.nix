# Gramps Web's frontend: the prebuilt release bundle, served by gramps-web-api
# as its STATIC_PATH.
{
  lib,
  stdenvNoCC,
  fetchzip,
  nix-update-script,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "gramps-web";
  version = "26.12.0";

  src = fetchzip {
    url = "https://github.com/gramps-project/gramps-web/releases/download/v${finalAttrs.version}/grampsjs-v${finalAttrs.version}.tar.gz";
    hash = "sha256-omYnMggVVSuJ6PzRb0YKzg+r9FaHWC2KXxgQ1JLMZwc=";
  };

  installPhase = ''
    runHook preInstall
    cp -r . $out
    runHook postInstall
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Web frontend for the Gramps genealogy database";
    homepage = "https://www.grampsweb.org";
    changelog = "https://github.com/gramps-project/gramps-web/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Plus;
    maintainers = with lib.maintainers; [ dragonginger ];
    platforms = lib.platforms.all;
  };
})
