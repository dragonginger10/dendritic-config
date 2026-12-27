{ self', pkgs }:
pkgs.mkShellNoCC {
  packages = [
    self'.packages.blood
    pkgs.llvmPackages.clang
    pkgs.llvmPackages.bintools
    pkgs.just
  ];

  # Ignore a project's toolchain pin: the compilers blood downloads for one don't
  # run on NixOS, and the version here comes from flake.lock.
  BLOOD_TOOLCHAIN = "local";

  shellHook = ''
    blood --version
  '';
}
