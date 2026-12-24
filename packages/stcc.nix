{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "stcc";
  version = "1.2.6";

  src = fetchFromGitHub {
    owner = "dragonginger10";
    repo = "spacetraders-command-center";
    tag = "v${finalAttrs.version}";
    hash = "sha256-ZdzgCWpSkLhUwBLVIIe8BOM3DrGgmRqIC4UqQLv9FX0=";
  };

  vendorHash = "sha256-9BDbYR1cQsjAO9dd7iLoxkHsIsk8/ek7qzga4iamLq4=";

  subPackages = [ "cmd/stcc" ];

  # Pure-Go SQLite (modernc.org/sqlite), as upstream's flake builds it.
  env.CGO_ENABLED = 0;

  ldflags = [
    "-s"
    "-w"
  ];

  # subPackages limits the default checkPhase to cmd/stcc; upstream runs every package's tests.
  checkPhase = ''
    runHook preCheck
    go test ./...
    runHook postCheck
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Self-hosted dashboard and automation server for SpaceTraders";
    homepage = "https://github.com/dragonginger10/spacetraders-command-center";
    changelog = "https://github.com/dragonginger10/spacetraders-command-center/blob/${finalAttrs.src.tag}/CHANGELOG.md";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "stcc";
    platforms = lib.platforms.linux;
  };
})
