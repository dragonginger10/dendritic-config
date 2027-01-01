# The Blood compiler, repackaged from upstream's release tarballs: it is
# self-hosting, so a source build would need one of these binaries anyway.
#
# Update: bump `version` and take both hashes from the release's SHA256SUMS.txt
# (`nix hash convert --hash-algo sha256 --to sri <hex>`). No update script,
# because nix-update would only refresh one architecture's hash.
# Then update the hash in tree-sitter-blood.nix, which follows this version.
#
# The `blood` template builds this file from a locked rev of this repo, so
# `update blood` in the devshell moves the template to a new version.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  git,
  llvmPackages,
}:

let
  sources = {
    x86_64-linux = {
      arch = "x86_64";
      hash = "sha256-Y0cJpd89zqC2kirW1IxCbP6SmH8UV8ShPmeKtJFc8as=";
    };
    aarch64-linux = {
      arch = "arm64";
      hash = "sha256-23VckSod5UFSuhy3vrzAz3JmNWQW308p5lDfO66Wo4c=";
    };
  };
  source =
    sources.${stdenv.hostPlatform.system}
      or (throw "blood: no release for ${stdenv.hostPlatform.system}");
in
stdenv.mkDerivation (finalAttrs: {
  pname = "blood";
  version = "0.0.30";
  __structuredAttrs = true;
  strictDeps = true;

  src = fetchurl {
    url = "https://github.com/anomalyco/blood/releases/download/v${finalAttrs.version}/blood-${finalAttrs.version}-linux-${source.arch}.tar.gz";
    inherit (source) hash;
  };
  sourceRoot = ".";

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  # The precompiled standard library in std-store is matched to these exact binaries.
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    # blood looks for std-store beside its own executable.
    mkdir -p $out/lib/blood $out/bin
    cp -r blood blood-dev std-store share $out/lib/blood/
    install -Dm644 -t $out/share/doc/blood LICENSE README.md THIRD-PARTY-NOTICES.md UNICODE-LICENSE.txt

    # blood links what it builds with clang, and `blood pkg` calls git. Suffixed,
    # so a project's own toolchain wins.
    for bin in blood blood-dev; do
      makeWrapper $out/lib/blood/$bin $out/bin/$bin \
        --suffix PATH : ${
          lib.makeBinPath [
            llvmPackages.clang
            llvmPackages.bintools
            git
          ]
        }
    done

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    export HOME=$TMPDIR
    $out/bin/blood new hello
    cd hello
    $out/bin/blood test
    $out/bin/blood run

    runHook postInstallCheck
  '';

  meta = {
    description = "Compiler and tooling for the Blood programming language";
    homepage = "https://blood-lang.org";
    changelog = "https://github.com/anomalyco/blood/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "blood";
    platforms = lib.attrNames sources;
  };
})
