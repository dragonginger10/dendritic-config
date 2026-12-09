{
  # imports = [];
  perSystem =
    {
      inputs',
      pkgs,
      config,
      lib,
      ...
    }:
    {
      # Features add their own dev tools here instead of editing this file.
      options.devshell.packages = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [ ];
        description = "Extra packages for the default devshell.";
      };

      config.devShells.default = pkgs.mkShell {
        NIX_CONFIG = "experimental-features = nix-command flakes pipe-operators";
        packages =
          with pkgs;
          [
            nh
            gh
            nufmt
            just
            nixd
            nix-update
            nix-init
            statix
            home-manager
            jujutsu
            config.agenix-rekey.package
          ]
          ++ config.devshell.packages;
        shellHook = ''
          ${config.pre-commit.shellHook}
          echo 1>&2 "Entered devshell"
        '';
      };
    };
}
