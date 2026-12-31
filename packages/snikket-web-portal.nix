# Snikket's web portal (admin panel, invite and sign-up pages), served by
# Hypercorn. Pin the commit snikket-server's combined/upstreams.lock names.
{
  lib,
  python313Packages,
  fetchFromGitHub,
  sassc,
  quart-flask-patch,
  unstableGitUpdater,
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
python3Packages.buildPythonApplication (finalAttrs: {
  pname = "snikket-web-portal";
  version = "stable.20261222-unstable-2026-12-04";
  # No packaging metadata upstream: the Docker image copies the source tree.
  pyproject = false;

  src = fetchFromGitHub {
    owner = "snikket-im";
    repo = "snikket-web-portal";
    rev = "6be0d3285444d15b7316a8b4b2bae281300a4cd9";
    hash = "sha256-uP1rL+wVLusyP+dJGb4YkQ7IopqtPF+RaUtRciKcsT0=";
  };

  # Upstream reads the version from ./.app_version in the working directory.
  postPatch = ''
    substituteInPlace snikket_web/_version.py \
      --replace-fail 'version = "(unknown)"' 'version = "${finalAttrs.version}"'
  '';

  nativeBuildInputs = [
    python3Packages.babel
    sassc
  ];

  # The default make target builds the CSS from SCSS and compiles the
  # translations, as the image's build stage does. It ignores pybabel's exit
  # code on purpose: a few translations have placeholder errors, and the
  # catalogs are still written.
  buildPhase = ''
    runHook preBuild
    make
    runHook postBuild
  '';

  # requirements.txt pins a few minor versions ahead of nixpkgs (aiohttp,
  # flask-wtf, wtforms); without packaging metadata nothing enforces them.
  dependencies =
    (with python3Packages; [
      aiohttp
      email-validator
      environ-config
      flask-babel
      flask-wtf
      hsluv
      hypercorn
      quart
      toml
      typing-extensions
      werkzeug
      wtforms
    ])
    ++ [ quart-flask-patch ];

  installPhase = ''
    runHook preInstall

    site=$out/${python3Packages.python.sitePackages}
    mkdir -p $site
    cp -r snikket_web $site/

    install -Dm755 /dev/stdin $out/bin/snikket-web-portal <<'EOF'
    #!/usr/bin/env python3
    # Hypercorn with upstream's app factory; extra arguments (bind address,
    # logging) are passed through.
    import sys

    from hypercorn.__main__ import main

    # Hypercorn's worker process re-imports this file; only the parent runs main.
    if __name__ == "__main__":
        sys.exit(main([*sys.argv[1:], "snikket_web:create_app()"]))
    EOF

    runHook postInstall
  '';

  pythonImportsCheck = [ "snikket_web" ];

  passthru.updateScript = unstableGitUpdater { };

  meta = {
    description = "Web portal for Snikket: admin panel, invites and account sign-up";
    homepage = "https://github.com/snikket-im/snikket-web-portal";
    license = lib.licenses.agpl3Plus;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "snikket-web-portal";
    platforms = lib.platforms.linux;
  };
})
