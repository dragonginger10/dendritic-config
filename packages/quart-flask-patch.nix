{
  lib,
  python3Packages,
  fetchFromGitHub,
  nix-update-script,
}:

python3Packages.buildPythonPackage (finalAttrs: {
  pname = "quart-flask-patch";
  version = "0.3.0";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "pgjones";
    repo = "quart-flask-patch";
    tag = finalAttrs.version;
    hash = "sha256-ppLpQQum4uouxlDw1RF9RMMzx5pOp2c9WYAOS99KOAo=";
  };

  build-system = [ python3Packages.poetry-core ];

  dependencies = [ python3Packages.quart ];

  # The test suite needs a dozen Flask extensions; importing the patch is the
  # part snikket-web-portal relies on.
  pythonImportsCheck = [ "quart_flask_patch" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Quart extension that patches Quart to work with Flask extensions";
    homepage = "https://github.com/pgjones/quart-flask-patch";
    changelog = "https://github.com/pgjones/quart-flask-patch/blob/${finalAttrs.src.tag}/CHANGELOG.rst";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
  };
})
