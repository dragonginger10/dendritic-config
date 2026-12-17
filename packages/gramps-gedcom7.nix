{
  lib,
  python3Packages,
  gedcom7,
  gramps,
  nix-update-script,
}:

python3Packages.buildPythonPackage (finalAttrs: {
  pname = "gramps-gedcom7";
  version = "0.6.1";
  pyproject = true;

  src = python3Packages.fetchPypi {
    pname = "gramps_gedcom7";
    inherit (finalAttrs) version;
    hash = "sha256-1M/6iZAF1f2UeHkGXJqOLjivxria886zKKIgiG4Ea5U=";
  };

  build-system = with python3Packages; [
    setuptools
    setuptools-scm
  ];

  # Upstream doesn't list Gramps itself, but the importer is built on it.
  dependencies = [
    gedcom7
    python3Packages.click
    (python3Packages.toPythonModule gramps)
  ];

  pythonImportsCheck = [ "gramps_gedcom7" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "GEDCOM 7 import for Gramps";
    homepage = "https://github.com/DavidMStraub/gramps-gedcom7";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
  };
})
