{ self, ... }:
{
  # labwc: small floating (stacking) Wayland compositor. It reuses the existing
  # wlroots stack and shows up as a second session in the ly greeter, so niri
  # stays untouched and both can be picked per login.
  flake.modules.nixos.labwc =
    { config, ... }:
    {
      programs.labwc.enable = true;

      home-manager.users.${config.preferences.user.name}.imports = [
        self.modules.homeManager.labwc
      ];
    };

  flake.modules.homeManager.labwc =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.fuzzel ];

      # labwc's built-in binds (A-Tab, A-F4, W-a, W-arrows, …) stay enabled via
      # <default />; only the terminal and launcher are pointed at this repo's
      # defaults instead of upstream's `lab-sensible-terminal` guess. Store paths
      # rather than names: ly does not guarantee the HM profile is on PATH.
      xdg.configFile."labwc/rc.xml".text = ''
        <?xml version="1.0"?>
        <labwc_config>
          <keyboard>
            <default />
            <keybind key="W-Return">
              <action name="Execute" command="${pkgs.ghostty}/bin/ghostty" />
            </keybind>
            <keybind key="W-r">
              <action name="Execute" command="${pkgs.fuzzel}/bin/fuzzel" />
            </keybind>
          </keyboard>
        </labwc_config>
      '';
    };
}
