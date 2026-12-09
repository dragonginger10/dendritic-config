{ self, ... }:
{
  # fazelib: e-book library + reader that searches Z-Library and Anna's Archive
  # through the zlib and anna CLIs (also installed here for terminal use).
  # Z-Library needs a login first: `zlib doctor`, then `zlib login`.
  flake.modules = {
    nixos.fazelib =
      { config, ... }:
      {
        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.fazelib
        ];
      };

    homeManager.fazelib =
      { pkgs, ... }:
      {
        home.packages = with pkgs.local; [
          fazelib
          zlib-cli
          annas-archive-cli
        ];
      };
  };
}
