{
  lib,
  python313Packages,
  fetchFromGitHub,
  nix-update-script,
}:

let
  # Pinned to 3.13: quart-flask-patch swaps in its own task tracking through
  # asyncio.tasks._current_tasks, which Python 3.14 no longer reads, so
  # asyncio.current_task() returns None and Hypercorn dies on startup with
  # "Timeout should be used inside a task". Upstream's image runs 3.11.
  # quart-flask-patch imports quart.ctx.RequestContext, which Quart 0.23 removed.
  python3Packages = python313Packages.override {
    overrides = _: prev: {
      quart = prev.quart.overridePythonAttrs (old: rec {
        version = "0.22.0";
        src = prev.fetchPypi {
          pname = "quart";
          inherit version;
          hash = "sha256-a6Vnuyng6mb3wKApfCtiJbtTHjfb+bddv0puFxPEyTQ=";
        };
        doCheck = false;
      });
    };
  };
in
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
