{ inputs, ... }:
{
  flake.modules.nixvim.base.lsp.servers = {
    nushell.enable = true;
    just.enable = true;
    bashls.enable = true;
    ruff.enable = true;
    pylsp.enable = true;
    gopls.enable = true;
    lua_ls.enable = true;
    elixirls.enable = true;
    texlab.enable = true;
    ty.enable = true;

    tinymist = {
      enable = true;
      config = {
        formatterMode = "typstyle";
      };
    };

    nixd = {
      enable = true;
      config = {
        # The flake's locked nixpkgs, not whatever <nixpkgs> is on NIX_PATH.
        nixpkgs.expr = "import ${inputs.nixpkgs} { }";
        formatting.command = "nixfmt";
        options = {
          nixos.expr = "(builtins.getFlake (toString ./.)).nixosConfigurations.phos.options";
        };
      };
    };
  };
}
