{ self, ... }:
{
  # Compositor-agnostic graphical desktop. Pair with a WM/DE feature (e.g. niri).
  flake.modules.nixos.desktop =
    { config, pkgs, ... }:
    {
      imports = with self.modules.nixos; [
        fonts
        flatpaks
        sound
      ];

      home-manager.users.${config.preferences.user.name}.imports = [
        self.modules.homeManager.gui
      ];

      services.udev.packages = [ pkgs.vial ];
    };
}
