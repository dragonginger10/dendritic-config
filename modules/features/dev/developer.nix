{
  nixpkgs.allowedUnfreePackages = [
    "claude-code"
    "claude-desktop"
  ];

  flake.modules = {
    wrapper.niri.menus."Mod+d".c = {
      desc = "claude";
      cmd = "claude-desktop";
    };

    # System support for running non-Nix binaries and ~/.local/bin tools.
    nixos.dev = {
      environment.localBinInPath = true;
      programs = {
        fuse.enable = true;
        nix-ld.enable = true;
      };
    };

    homeManager.developer =
      { pkgs, ... }:
      {
        programs = {
          lazygit.enable = true;
          gh.enable = true;
          # Through Home Manager so features can hand it MCP servers (programs.mcp).
          claude-code.enable = true;
        };
        home.packages = with pkgs; [
          local.claude
          devenv
          # `fj`: CLI for Forgejo (repos, issues, PRs, releases, Actions), like gh for GitHub.
          # homeManager.forgejo points it at git.dragonslibrary.xyz by default.
          forgejo-cli
          opencode
        ];
      };
  };
}
