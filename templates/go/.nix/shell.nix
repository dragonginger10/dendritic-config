{ self', pkgs }:
pkgs.mkShellNoCC {
  packages = with pkgs; [
    self'.packages.go
    gopls
    gotools # goimports, godoc, ...
    golangci-lint
    delve
    just
  ];

  shellHook = ''
    go version
  '';
}
