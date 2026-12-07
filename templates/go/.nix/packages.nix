{ self', pkgs }:
{
  # Pin the toolchain explicitly; bump when nixpkgs gets a newer go_1_XX.
  go = pkgs.go_1_27;
}
