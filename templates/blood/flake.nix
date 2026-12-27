{
  description = "Blood development environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/release-26.11";
    flake-parts.url = "github:hercules-ci/flake-parts";
    # Only for packages/blood.nix, so none of that repo's inputs are pulled in.
    dendritic = {
      url = "github:dragonginger10/dendritic-config";
      flake = false;
    };
  };

  outputs =
    inputs@{ flake-parts, dendritic, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      perSystem =
        { self', pkgs, ... }:
        {
          packages = import ./.nix/packages.nix { inherit pkgs dendritic; };
          devShells.default = import ./.nix/shell.nix { inherit self' pkgs; };
        };
    };
}
