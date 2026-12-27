{ pkgs, dendritic }:
{
  # `nix flake update dendritic` moves to a newer Blood.
  blood = pkgs.callPackage "${dendritic}/packages/blood.nix" { };
}
