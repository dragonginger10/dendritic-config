# Gramps Object Query Language, the search syntax gramps-web-api uses.
# Pin the version gramps-web-api's pyproject.toml allows (>=0.5.11,<0.6).
{
  lib,
  python3Packages,
  gramps,
  nix-update-script,
}:

python3Packages.buildPythonPackage (finalAttrs: {
  pname = "gramps-object-query-language";
  version = "0.5.27";
  pyproject = true;

  src = python3Packages.fetchPypi {
    pname = "gramps_object_query_language";
    inherit (finalAttrs) version;
    hash = "sha256-UaXMUU9iSNLV9BWRv4NDVl/sSJtrLJtfFsvpXS4bjms=";
  };

  build-system = [ python3Packages.setuptools ];

  dependencies = [ (python3Packages.toPythonModule gramps) ];

  pythonImportsCheck = [ "gramps_object_query_language" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Query language for Gramps genealogy objects";
    homepage = "https://github.com/dsblank/gramps-object-query-language";
    license = lib.licenses.agpl3Plus;
    maintainers = with lib.maintainers; [ dragonginger ];
  };
})
