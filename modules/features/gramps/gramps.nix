{ self, ... }:
{
  # Desktop Gramps, the genealogy program. It syncs with Gramps Web on hoseki
  # (services/server/gramps-web) through the "Gramps Web Sync" addon: install it from
  # Gramps' addon manager, then Tools → Family Tree Processing → Gramps Web Sync, with
  # https://tree.dragonslibrary.xyz and a local Gramps Web account (Authelia logins
  # can't be used by the addon).
  flake.modules = {
    nixos.gramps =
      { config, ... }:
      {
        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.gramps
        ];
      };

    homeManager.gramps =
      { pkgs, ... }:
      {
        home.packages = [ pkgs.gramps ];
      };
  };
}
