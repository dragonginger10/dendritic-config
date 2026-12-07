{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "zlib-cli";
  version = "0.0.16";
  __structuredAttrs = true;

  src = fetchFromGitHub {
    owner = "heartleo";
    repo = "zlib";
    tag = "v${finalAttrs.version}";
    hash = "sha256-RPzenQ/fxddo46Wzsij+YVqAOomsSN8meXyFwPC2aAA=";
  };

  vendorHash = "sha256-UmHkKNBEf6Phjnd9UwU7kj31JPKtiqxUazQ6Fov+WXU=";

  subPackages = [ "cmd/zlib" ];

  # Same stamps as upstream's .goreleaser.yml.
  ldflags = [
    "-s"
    "-w"
    "-X github.com/heartleo/zlib/internal/zlib.Version=v${finalAttrs.version}"
    "-X github.com/heartleo/zlib/internal/zlib.Commit=${finalAttrs.src.tag}"
  ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "Z-Library command-line client: search, download, profile and Kindle delivery";
    homepage = "https://github.com/heartleo/zlib";
    changelog = "https://github.com/heartleo/zlib/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "zlib";
    platforms = lib.platforms.unix;
  };
})
