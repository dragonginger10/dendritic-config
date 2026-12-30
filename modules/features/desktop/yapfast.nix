{
  # Yapfast, a native Discord client in Rust. Upstream's flake pins its Rust
  # toolchain through rust-overlay, so it can follow our nixpkgs.
  flake-file.inputs.yapfast = {
    url = "github:yapfast/yapfast?rev=584d363ef3c9ee1a756baf487881315575add675"; # v0.5.1
    inputs.nixpkgs.follows = "nixpkgs";
  };

  perSystem =
    { inputs', ... }:
    {
      packages.yapfast = inputs'.yapfast.packages.default;
    };

  flake.modules.homeManager.gui =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.local.yapfast ];
    };

  flake.modules.wrapper.niri.menus."Mod+d".d = {
    desc = "yapfast";
    cmd = "yapfast";
  };
}
