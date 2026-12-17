{
  lib,
  python3Packages,
  nix-update-script,
}:

python3Packages.buildPythonPackage (finalAttrs: {
  pname = "yclade";
  version = "0.7.1";
  pyproject = true;

  src = python3Packages.fetchPypi {
    inherit (finalAttrs) pname version;
    hash = "sha256-XBd9VrXu1PSeMXnZRk6KSUubtzC2X91ecAPsGtgXbZs=";
  };

  build-system = with python3Packages; [
    setuptools
    setuptools-scm
  ];

  # Downloads the YFull tree into the user cache dir on first use.
  dependencies = with python3Packages; [
    networkx
    platformdirs
  ];

  pythonImportsCheck = [ "yclade" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Find Y-DNA clades from SNP test results";
    homepage = "https://github.com/DavidMStraub/yclade";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
  };
})
