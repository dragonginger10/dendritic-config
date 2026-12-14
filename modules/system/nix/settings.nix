{
  flake.modules.nixos.nix =
    {
      config,
      inputs,
      lib,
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

      nix =
        let
          user = config.preferences.user.name;
        in
        {
          # Leave out `self`: its source changes on every commit, and putting
          # it in the system closure would make CI rebuild every host for any
          # change (see .github/affected-hosts.sh).
          registry = lib.mapAttrs (_: value: { flake = value; }) (removeAttrs inputs [ "self" ]);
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
