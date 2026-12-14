{ inputs, lib, ... }:
{
  flake-file.inputs.git-hooks-nix = {
    url = lib.mkDefault "github:cachix/git-hooks.nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  imports = [ inputs.git-hooks-nix.flakeModule ];

  perSystem.pre-commit = {
    check.enable = true;
    settings = {
      hooks = {
        nixfmt.enable = true;
        statix.enable = true;
        # Blocks commits that contain tokens/keys (e.g. a decrypted secret or
        # a Linode token pasted into a module).
        ripsecrets.enable = true;
        nufmt = {
          enable = true;
          types = [ "file" ];
        };
      };
    };
  };
}
