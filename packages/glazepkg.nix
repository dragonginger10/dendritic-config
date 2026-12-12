{
  lib,
  buildGoModule,
  fetchFromGitHub,
  installShellFiles,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "glazepkg";
  version = "0.7.1";

  src = fetchFromGitHub {
    owner = "neur0map";
    repo = "glazepkg";
    tag = "v${finalAttrs.version}";
    hash = "sha256-c89zdHe1SDxk6wxzPgMEEn8bVzFObV302ZIVjSRpKSU=";
  };

  vendorHash = "sha256-QFR5A1EvjMQZrNbiHRXo6DjRL5nyCUWRqk2AZcacfxo=";

  subPackages = [ "cmd/gpk" ];

  ldflags = [
    "-s"
    "-w"
    "-X"
    "main.version=${finalAttrs.version}"
  ];

  # The store is read-only, so `gpk update` must refuse to replace itself.
  tags = [ "noselfupdate" ];

  nativeBuildInputs = [ installShellFiles ];

  postInstall = ''
    installShellCompletion --cmd gpk \
      --bash <($out/bin/gpk completion bash) \
      --zsh <($out/bin/gpk completion zsh) \
      --fish <($out/bin/gpk completion fish)
  '';

  # Tests shell out to real package managers and the user's data dir.
  doCheck = false;

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "One package viewer for every package manager";
    homepage = "https://github.com/neur0map/glazepkg";
    changelog = "https://github.com/neur0map/glazepkg/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.gpl3Only;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "gpk";
    platforms = lib.platforms.linux;
  };
})
