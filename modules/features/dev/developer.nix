{
  nixpkgs.allowedUnfreePackages = [
    "claude-code"
    "claude-desktop"
  ];

  flake.modules = {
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
        };
        home.packages = with pkgs; [
          local.claude
          claude-code
          devenv
          opencode
        ];
      };
  };
}
