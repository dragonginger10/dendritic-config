{
  lib,
  python3Packages,
  nix-update-script,
}:

python3Packages.buildPythonPackage (finalAttrs: {
  pname = "gedcom7";
  version = "1.4.0";
  pyproject = true;

  src = python3Packages.fetchPypi {
    inherit (finalAttrs) pname version;
    hash = "sha256-no6Ze7vHiUJgJchqITqda6lb0qB7ojKaoILIV5Vj+HI=";
  };

  build-system = with python3Packages; [
    setuptools
    setuptools-scm
  ];

  pythonImportsCheck = [ "gedcom7" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "GEDCOM 7 parser for Python";
    homepage = "https://github.com/DavidMStraub/python-gedcom7";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
  };
})
