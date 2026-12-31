# Blood's Tree-sitter grammar, from the release that packages/blood.nix pins so it
# parses what that compiler accepts. Upstream doesn't commit the generated parser.
#
# Update: after bumping blood.nix, set `hash` to lib.fakeHash, build, and copy the
# real one from the error. blood-nvim shares this source.
{
  blood,
  fetchFromGitHub,
  tree-sitter,
}:

tree-sitter.buildGrammar {
  language = "blood";
  inherit (blood) version;

  src = fetchFromGitHub {
    owner = "anomalyco";
    repo = "blood";
    tag = "v${blood.version}";
    sparseCheckout = [ "editors" ];
    hash = "sha256-Pk3ifejQE8wE9R2pqDJzUcRyTcSlEpMfG0c3ISvHqwA=";
  };
  location = "editors/tree-sitter";
  generate = true;

  # These queries are Zed's; the Neovim ones come with blood-nvim.
  postInstall = ''
    rm -rf $out/queries
  '';

  passthru.upstreamFollows = "blood";

  meta.description = "Tree-sitter grammar for the Blood programming language";
}
