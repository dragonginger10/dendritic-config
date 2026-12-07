{
  lib,
  python3Packages,
  fetchFromGitHub,
  nix-update-script,
}:

python3Packages.buildPythonApplication (finalAttrs: {
  pname = "annas-archive-cli";
  # Pinned to the release Fazelib's installer uses.
  version = "0.2.0rc5";
  pyproject = true;
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "meurz";
    repo = "annas-archive-cli";
    tag = "v${finalAttrs.version}";
    hash = "sha256-izbVgGcPx/j7OoUsnNWU0wUt+ecvUKU/6Ohd8s0nQLo=";
  };

  build-system = [ python3Packages.hatchling ];

  dependencies =
    with python3Packages;
    [
      beautifulsoup4
      click
      httpx
    ]
    ++ httpx.optional-dependencies.socks;

  nativeCheckInputs = [ python3Packages.pytestCheckHook ];

  pythonImportsCheck = [ "anna" ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Search Anna's Archive, inspect records, and download files from the terminal";
    homepage = "https://github.com/meurz/annas-archive-cli";
    changelog = "https://github.com/meurz/annas-archive-cli/blob/${finalAttrs.src.tag}/CHANGELOG.md";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "anna";
    platforms = lib.platforms.unix;
  };
})
