# Gramps Web's backend (REST API). The frontend is the gramps-web package;
# modules/services/server/gramps-web/ serves both.
{
  lib,
  python3Packages,
  gramps,
  gramps-object-query-language,
  gramps-gedcom7,
  yclade,
  flask-smorest,
  gobject-introspection,
  wrapGAppsNoGuiHook,
  gtk3,
  pango,
  gexiv2_0_10,
  ffmpeg-headless,
  graphviz,
  poppler-utils,
  tesseract,
  nix-update-script,
}:

python3Packages.buildPythonApplication (finalAttrs: {
  pname = "gramps-web-api";
  version = "3.27.3";
  pyproject = true;

  src = python3Packages.fetchPypi {
    pname = "gramps_webapi";
    inherit (finalAttrs) version;
    hash = "sha256-W81ai2odW8eS7vMZFY0LzfPYlsRuHeU1iiJClBXOHKM=";
  };

  build-system = with python3Packages; [
    setuptools
    setuptools-scm
    wheel
  ];

  nativeBuildInputs = [
    gobject-introspection
    wrapGAppsNoGuiHook
  ];

  # Gramps reads these typelibs: const.py requires Gtk 3.0 to pick the report
  # formats, Pango renders text reports, GExiv2 reads photo metadata.
  buildInputs = [
    gtk3
    pango
    gexiv2_0_10
  ];

  # Upstream pins PyGObject <=3.50 only for its Docker wheel build, and
  # pywebpush >=2.5 for a release nixpkgs doesn't have yet; the API it calls
  # (webpush, WebPushException) is the same in 2.3.
  pythonRelaxDeps = [
    "PyGObject"
    "pywebpush"
    "cryptography"
  ];

  dependencies =
    (with python3Packages; [
      alembic
      authlib
      bleach
      boto3
      celery
      click
      cryptography
      ffmpeg-python
      flask
      flask-caching
      flask-compress
      flask-cors
      flask-jwt-extended
      flask-limiter
      flask-sqlalchemy
      gunicorn
      jsonschema
      limits
      marshmallow
      orjson
      pdf2image
      pillow
      psycopg2-binary
      py-vapid
      pygobject3
      pytesseract
      pywebpush
      redis
      requests
      sqlalchemy
      tinycss2
      typing-extensions
      unidecode
      waitress
      webargs
      # gramps[all]
      imagesize
      pycairo
      pycountry
      pyicu
    ])
    ++ [
      (python3Packages.toPythonModule gramps)
      gramps-object-query-language
      gramps-gedcom7
      yclade
      flask-smorest
    ];

  # `user migrate` runs `python -m alembic` in a subprocess from the source
  # tree, where alembic.ini and alembic_users/ sit (the Docker image cd's
  # there). Run it from the copy installed below, with our sys.path, since the
  # bare interpreter it starts doesn't see the wrapped dependencies.
  postPatch = ''
    substituteInPlace gramps_webapi/__main__.py \
      --replace-fail 'subprocess.run(cmd, env=env, check=True)' \
        'env["PYTHONPATH"] = os.pathsep.join(sys.path); subprocess.run(cmd, env=env, check=True, cwd="${placeholder "out"}/share/gramps-web-api")'
  '';

  # Upstream ships no scripts: the Docker image runs `python -m gramps_webapi`
  # for the CLI, gunicorn for the server and celery for the task worker. Give
  # each a name so the wrapper
  # puts the dependencies, typelibs and tools on their paths.
  postInstall = ''
    mkdir -p $out/share/gramps-web-api
    cp -r alembic.ini alembic_users $out/share/gramps-web-api/
    mkdir -p $out/bin
    cat > $out/bin/gramps-web-api <<PY
    #!${python3Packages.python.interpreter}
    import runpy
    runpy.run_module("gramps_webapi", run_name="__main__", alter_sys=True)
    PY
    cat > $out/bin/gramps-web-api-gunicorn <<PY
    #!${python3Packages.python.interpreter}
    from gunicorn.app.wsgiapp import run
    run()
    PY
    cat > $out/bin/gramps-web-api-celery <<PY
    #!${python3Packages.python.interpreter}
    from celery.__main__ import main
    main()
    PY
    chmod +x $out/bin/*
  '';

  dontWrapGApps = true;
  preFixup = ''
    makeWrapperArgs+=(
      "''${gappsWrapperArgs[@]}"
      --prefix PATH : ${
        lib.makeBinPath [
          ffmpeg-headless
          graphviz
          poppler-utils
          tesseract
        ]
      }
    )
  '';

  # The test suite builds example trees and needs network for some fixtures.
  doCheck = false;
  pythonImportsCheck = [ "gramps_webapi" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "RESTful web API for the Gramps genealogy database";
    homepage = "https://github.com/gramps-project/gramps-web-api";
    changelog = "https://github.com/gramps-project/gramps-web-api/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Plus;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "gramps-web-api";
    platforms = lib.platforms.linux;
  };
})
