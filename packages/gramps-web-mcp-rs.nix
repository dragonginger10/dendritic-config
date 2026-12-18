{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  aws-lc,
  zstd,
  cacert,
  nix-update-script,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "gramps-web-mcp-rs";
  # The v1.8.2 tag still says 1.8.1 in Cargo.toml; upstream didn't bump it.
  version = "1.8.2";
  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "Alexey-N-Chernyshov";
    repo = "gramps-web-mcp-rs";
    tag = "v${finalAttrs.version}";
    hash = "sha256-6yIci9/idNx/49kZW332+UGneIgRCLhxNV899yJrwSo=";
  };

  cargoHash = "sha256-g09fkB7aWe3nyGdTBcfYSrfzVRKnWmgTsIbFFwgKlig=";

  # nixpkgs' cargo setup makes -sys crates link system libraries rather than build
  # their vendored copies: aws-lc (rustls' crypto) and zstd (reqwest's decompression).
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    aws-lc
    zstd
  ];

  # The HTTP client loads the system CA store at startup (rustls-native-certs), which
  # the build sandbox lacks.
  nativeCheckInputs = [ cacert ];

  # tests/ start a Gramps Web container (testcontainers), so run only the unit tests.
  cargoTestFlags = [
    "--lib"
    "--bins"
  ];

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "MCP server for Gramps Web family trees, with a read-only mode";
    homepage = "https://github.com/Alexey-N-Chernyshov/gramps-web-mcp-rs";
    changelog = "https://github.com/Alexey-N-Chernyshov/gramps-web-mcp-rs/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "gramps-web-mcp-rs";
    platforms = lib.platforms.linux;
  };
})
