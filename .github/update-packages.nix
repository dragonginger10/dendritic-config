# Entry point for nix-update in .github/workflows/update-packages.yml.
#
# nix-update's --flake mode can't update this flake's packages: it rebuilds
# the source through `nix flake metadata`'s store path, which Nix never writes
# to disk once a file has been edited. Loading packages/ straight from the
# working tree (against the nixpkgs locked in flake.lock) sidesteps that.
{
  system ? builtins.currentSystem,
}:
let
  lock = builtins.fromJSON (builtins.readFile ../flake.lock);
  node = lock.nodes.${lock.nodes.root.inputs.nixpkgs}.locked;
  nixpkgs = builtins.fetchTree (
    if node.type == "tarball" then { inherit (node) type url narHash; } else node
  );
  pkgs = import nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };
in
# A fixed point, so a package can take a sibling as an argument (prosody-snikket needs
# snikket-server), the same way pkgs-by-name allows it in the flake.
pkgs.lib.fix (
  self:
  pkgs.lib.packagesFromDirectoryRecursive {
    callPackage = pkgs.lib.callPackageWith (pkgs // self);
    directory = ../packages;
  }
)
