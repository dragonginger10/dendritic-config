# Blood support from upstream's editors/nvim/README.md. The language server is
# whatever `blood` is on PATH, so it starts inside a `dvt blood` devshell.
{
  flake.modules.nixvim.base =
    { pkgs, ... }:
    {
      extraPlugins = [
        pkgs.local.blood-nvim
        (pkgs.neovimUtils.grammarToPlugin pkgs.local.tree-sitter-blood)
      ];

      autoCmd = [
        {
          event = "FileType";
          pattern = "blood";
          callback.__raw = ''
            function()
              vim.treesitter.start()
              vim.wo[0][0].foldmethod = "expr"
              vim.wo[0][0].foldexpr = "v:lua.vim.treesitter.foldexpr()"
              vim.wo[0][0].foldlevel = 99
            end
          '';
        }
      ];

      lsp.servers.blood = {
        enable = true;
        config = {
          cmd = [
            "blood"
            "lsp"
          ];
          filetypes = [ "blood" ];
          # In order: workspace members attach at the workspace root.
          root_markers = [
            "workspace.blood"
            "package.blood"
            ".git"
          ];
        };
      };
    };
}
