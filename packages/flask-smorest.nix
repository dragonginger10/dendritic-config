{
  lib,
  python3Packages,
  nix-update-script,
}:

python3Packages.buildPythonPackage (finalAttrs: {
  pname = "flask-smorest";
  version = "0.47.0";
  pyproject = true;

  src = python3Packages.fetchPypi {
    pname = "flask_smorest";
    inherit (finalAttrs) version;
    hash = "sha256-pBXOfbPX5j3YVOsW1ZBHaG2/XTHEkT4kX6Vlf4jneI0=";
  };

  build-system = [ python3Packages.flit-core ];
  # Upstream caps flit_core below the 4.x in nixpkgs.
  pythonRelaxBuildSystem = [ "flit-core" ];

  dependencies = with python3Packages; [
    apispec
    flask
    marshmallow
    webargs
    werkzeug
  ];

  pythonImportsCheck = [ "flask_smorest" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "DB agnostic framework to build auto-documented REST APIs with Flask and marshmallow";
    homepage = "https://github.com/marshmallow-code/flask-smorest";
    changelog = "https://github.com/marshmallow-code/flask-smorest/blob/${finalAttrs.version}/CHANGELOG.rst";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
  };
})
