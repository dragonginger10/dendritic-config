{ self, ... }:
{
  # labwc: small floating (stacking) Wayland compositor. It reuses the existing
  # wlroots stack and shows up as a second session in the ly greeter, so niri
  # stays untouched and both can be picked per login.
  flake.modules.nixos.labwc =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      options.preferences.labwc.terminal = lib.mkOption {
        type = lib.types.package;
        default = pkgs.foot;
        description = "Terminal that labwc's Super+Return opens.";
      };

      config = {
        programs.labwc.enable = true;

        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.labwc
        ];
      };
    };

  # `config` in here is Home Manager's own; the option above is a NixOS one, so
  # it's read through `osConfig`.
  flake.modules.homeManager.labwc =
    {
      pkgs,
      lib,
      osConfig,
      ...
    }:
    let
      inherit (osConfig.preferences.labwc) terminal;
    in
    {
      home.packages = [
        pkgs.fuzzel
        terminal
      ];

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
              <action name="Execute" command="${lib.getExe terminal}" />
            </keybind>
            <keybind key="W-r">
              <action name="Execute" command="${pkgs.fuzzel}/bin/fuzzel" />
            </keybind>
          </keyboard>
        </labwc_config>
      '';
    };
}
