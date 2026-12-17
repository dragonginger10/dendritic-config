{
  flake.modules.nixos.nix =
    {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }:
    {
      # One cleaner: nh keeps the last 5 generations (and anything from the
      # last 7 days) no matter how long since the last switch. Store dedup
      # happens on every build via auto-optimise-store, so no optimise timer.
      programs.nh.enable = true;
      programs.nh.clean = {
        enable = true;
        dates = "weekly";
        extraArgs = "--keep 5 --keep-since 7d";
      };
      # `nh os switch --target-host` diffs by running `dix snapshot` on the
      # target, so every host nh can deploy to needs dix (>= 3.0.0) on PATH.
      environment.systemPackages = [ pkgs.dix ];

      nix =
        let
          user = config.preferences.user.name;
        in
        {
          # Only real flake inputs, and not `self`. `self` and `packages`
          # (`path:./packages`, locked as a subpath of this repo's source)
          # change on every commit; putting either in the system closure
          # makes CI rebuild every host for any change
          # (see .github/affected-hosts.sh).
          registry = lib.mapAttrs (_: value: { flake = value; }) (
            lib.filterAttrs (_: value: (value._type or null) == "flake") (removeAttrs inputs [ "self" ])
          );
          nixPath = lib.mapAttrsToList (key: value: "${key}=${value.to.path}") config.nix.registry;
          channel.enable = false;
          settings = {
            experimental-features = [
              "nix-command"
              "flakes"
            ];
            auto-optimise-store = true;
            warn-dirty = false;
            trusted-users = [
              user
              "root"
            ];
            substituters = [
              "https://cache.nixos.org"
              "https://install.determinate.systems"
              "https://nix-community.cachix.org"
            ];
            trusted-public-keys = [
              "cache.flakehub.com-3:hJuILl5sVK4iKm86JzgdXW12Y2Hwd5G07qKtHTOcDCM="
              "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
            ];
          };
        };
    };
}
