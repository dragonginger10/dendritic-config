{
  lib,
  config,
  inputs,
  ...
}:
let
  predicate = pkg: builtins.elem (lib.getName pkg) config.nixpkgs.allowedUnfreePackages;
in
{
  options.nixpkgs.allowedUnfreePackages = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
  };

  config = {
    # perSystem pkgs builds `packages/` (and so `pkgs.local.*`); give it the
    # same allow-list so unfree local packages evaluate in flake check and on hosts.
    perSystem =
      { system, ... }:
      {
        _module.args.pkgs = import inputs.nixpkgs {
          inherit system;
          config.allowUnfreePredicate = predicate;
        };
      };

    flake = {
      unfree = config.nixpkgs.allowedUnfreePackages;
      modules = {
        nixos.nix = {
          nixpkgs.config.allowUnfreePredicate = predicate;
        };
        homeManager.nix = {
          nixpkgs.config.allowUnfreePredicate = predicate;
        };
      };
    };
  };
}
