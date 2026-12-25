{
  flake-file.inputs.eldritch-cursors = {
    url = "github:eldritch-theme/cursors";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.flake-parts.follows = "flake-parts";
  };

  flake.modules.nixos.eldritch-cursors =
    {
      lib,
      options,
      pkgs,
      ...
    }:
    {
      config = lib.mkMerge [
        { environment.systemPackages = [ pkgs.local.eldritch-cursors ]; }
        (lib.optionalAttrs (options ? stylix) {
          stylix.cursor = {
            name = "eldritch-great-old-green-cursors";
            package = pkgs.local.eldritch-cursors;
            size = 32;
          };
        })
      ];
    };

  perSystem =
    { inputs', ... }:
    {
      packages.eldritch-cursors = inputs'.eldritch-cursors.packages.great-old-green;
    };
}
