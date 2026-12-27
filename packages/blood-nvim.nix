# Upstream's Neovim support (filetype, indentation, comments, queries), which
# nixpkgs doesn't carry. Follows packages/blood.nix through tree-sitter-blood.
{
  blood,
  tree-sitter-blood,
  vimUtils,
}:

vimUtils.buildVimPlugin {
  pname = "blood-nvim";
  inherit (blood) version;

  inherit (tree-sitter-blood) src;
  sourceRoot = "${tree-sitter-blood.src.name}/editors/nvim";

  passthru.upstreamFollows = "blood";

  meta = {
    description = "Neovim support for the Blood programming language";
    homepage = "https://github.com/anomalyco/blood/tree/main/editors/nvim";
    inherit (blood.meta) license maintainers;
  };
}
