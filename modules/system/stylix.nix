{
  inputs,
  self,
  lib,
  ...
}:
{
  flake-file.inputs.stylix = {
    url = lib.mkDefault "github:nix-community/stylix";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  # Import `nixos.stylix` to theme a system and its home-manager users. Nothing
  # else may require it: modules that read `stylix` check `options ? stylix`.
  flake.modules = {
    nixos.stylix =
      { config, pkgs, ... }:
      {
        imports = [
          inputs.stylix.nixosModules.stylix
          self.modules.generic.constants
          self.modules.nixos.home-manager
        ];
        stylix = {
          enable = true;
          base16Scheme = "${pkgs.base16-schemes}/share/themes/${config.preferences.theme}.yaml";
          fonts.monospace = {
            package = pkgs.nerd-fonts.fira-code;
            name = "FiraCode Nerd Font Mono";
          };
        };

        home-manager.sharedModules = [ self.modules.homeManager.stylix ];
      };
    homeManager.stylix = {
      stylix.targets = {
        ghostty.opacity.enable = false;
      };
    };
  };
}
