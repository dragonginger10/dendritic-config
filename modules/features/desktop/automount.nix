{ self, ... }:
{
  # Removable-drive automounting for bare compositors (niri). udisks2 mounts
  # drives as the logged-in user under /run/media/<user>/<label>; udiskie
  # triggers it on plug-in, and ~/media points there.
  # Full DEs like COSMIC already do this — don't import it there.
  flake.modules.nixos.automount =
    { config, ... }:
    {
      services.udisks2.enable = true;
      services.gvfs.enable = true;

      home-manager.users.${config.preferences.user.name}.imports = [
        self.modules.homeManager.automount
      ];
    };

  flake.modules.homeManager.automount =
    { config, ... }:
    {
      services.udiskie = {
        enable = true;
        automount = true;
        notify = true;
        tray = "auto";
      };

      home.file."media".source = config.lib.file.mkOutOfStoreSymlink "/run/media/${config.home.username}";
    };
}
