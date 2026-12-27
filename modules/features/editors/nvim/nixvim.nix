{ config, lib, ... }:
{
  flake-file.inputs.nixvim = {
    url = lib.mkDefault "github:nix-community/nixvim";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  perSystem =
    { inputs', pkgs, ... }:
    {
      packages.neovim = inputs'.nixvim.legacyPackages.makeNixvimWithModule {
        # For pkgs.local in nixvim modules.
        pkgs = pkgs.extend config.flake.overlays.default;
        module = config.flake.modules.nixvim.base;
      };
    };
}
