{ self, ... }:
{
  flake.modules = {
    nixos.chat =
      { config, ... }:
      {
        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.chat
        ];
      };

    homeManager.chat =
      { pkgs, ... }:
      {
        # XMPP client for the Snikket server on hoseki.
        home.packages = with pkgs; [
          dino
        ];
      };
  };
}
