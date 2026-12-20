{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "redthread";
  version = "0.7.3";

  src = fetchFromGitHub {
    owner = "B33pBeeps";
    repo = "redthread";
    tag = "v${finalAttrs.version}";
    hash = "sha256-Wj/98OYODc8zXd/lZdj1qt1aw1Q5uHNNVN2rHDrw91s=";
  };

  vendorHash = "sha256-4kptp/OEahsOCnJe4gCM1jPevqhSnIB0498DfDQNjOA=";

  subPackages = [ "cmd/redthread" ];

  env.CGO_ENABLED = 0;

  ldflags = [
    "-s"
    "-w"
  ];

  # subPackages limits the default checkPhase to cmd/redthread; the tests live in internal/app.
  checkPhase = ''
    runHook preCheck
    go test ./...
    runHook postCheck
  '';

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Sticky-note pegboard TUI with red strings, meant to live in a tmux pane";
    homepage = "https://github.com/B33pBeeps/redthread";
    changelog = "https://github.com/B33pBeeps/redthread/blob/${finalAttrs.src.tag}/README.md#changelog";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "redthread";
    platforms = lib.platforms.linux;
  };
})
