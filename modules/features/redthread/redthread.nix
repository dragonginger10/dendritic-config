{ self, ... }:
{
  # redthread: sticky-note pegboard TUI, meant to live in a tmux pane.
  # Notes are kept in $XDG_DATA_HOME/redthread/. Copy/paste uses wl-copy (from features/desktop).
  flake.modules = {
    nixos.redthread =
      { config, ... }:
      {
        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.redthread
        ];
      };

    homeManager.redthread =
      { pkgs, ... }:
      {
        home.packages = [ pkgs.local.redthread ];
      };
  };
}
