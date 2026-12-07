{ self', pkgs }:
pkgs.mkShell {
  packages = with pkgs; [
    just
    uv
    self'.packages.python
  ];
}
