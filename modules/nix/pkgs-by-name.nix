{
  inputs,
  withSystem,
  ...
}:
{
  flake-file.inputs = {
    pkgs-by-name.url = "github:drupol/pkgs-by-name-for-flake-parts";
    packages = {
      url = "path:./packages";
      flake = false;
    };
  };

  imports = [ inputs.pkgs-by-name.flakeModule ];

  perSystem = {
    pkgsDirectory = inputs.packages;
  };

}
