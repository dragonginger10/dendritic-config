{
  inputs,
  lib,
  config,
  ...
}:
let
  inherit (lib) types mkOption;
in
{
  options.homeConfigs =
    with types;
    let
      homeConfigType = submodule {
        options = {
          enable = lib.mkEnableOption "configuration";
          system = mkOption {
            type = str;
            default = "x86_64-linux";
          };
          additionalModules = mkOption {
            type = listOf attrs;
            default = [ ];
          };

        };
      };
    in
    mkOption { type = attrsOf homeConfigType; };

  config.flake.homeConfigurations =
    let
      mkUser =
        user: options:
        if options.enable then
          (inputs.home-manager.lib.homeManagerConfiguration {
            pkgs = inputs.nixpkgs.legacyPackages.${options.system};
            modules = [
              inputs.stylix.homeModules.stylix
              config.flake.modules.homeManager.nix
              (config.flake.modules.homeManager.${user} or { })
              config.flake.modules.generic.constants
              (
                { config, ... }:
                {
                  preferences.user.name = user;
                  home = {
                    username = user;
                    homeDirectory = config.preferences.user.home;
                  };
                }
              )
            ]
            ++ options.additionalModules;
          })
        else
          null;
      userConfigs = lib.mapAttrs mkUser config.homeConfigs;
    in
    lib.filterAttrs (h: v: v != null) userConfigs;
}
