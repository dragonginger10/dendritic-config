{
  # noctalia desktop shell (bar, launcher, lock, wallpaper, screen recorder).
  flake.modules.nixos.niri =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        noctalia
        mpvpaper
        gpu-screen-recorder-gtk
      ];
      programs.gpu-screen-recorder.enable = true;
    };

  flake.modules.wrapper.niri =
    { lib, ... }:
    let
      msg =
        cmd:
        [
          "noctalia"
          "msg"
        ]
        ++ lib.splitString " " cmd;
      recorder = event: "noctalia msg plugin noctalia/screen_recorder:service all ${event}";
      # replay-toggle is a silent no-op while the plugin's replay_enabled setting is
      # off (its default). Settings live in ~/.local/state, not this repo, so the bind
      # turns it on first. The plugin then shows its "replay active" notification and
      # switches the bar's recorder widget to the replay glyph.
      enableReplay = ''noctalia msg config-set 'plugin_settings."noctalia/screen_recorder".replay_enabled' true'';
    in
    {
      settings = {
        spawn-at-startup = [ "noctalia" ];

        layer-rules = [
          {
            matches = [ { namespace = "^noctalia-wallpaper"; } ];
            place-within-backdrop = true;
          }
        ];
        # The backdrop sits behind each workspace's (opaque grey) background, so the
        # workspace background must be transparent for the wallpaper to show through.
        layout.background-color = "transparent";

        binds = {
          "Mod+Ctrl+L".spawn = msg "session lock";
          "Mod+R".spawn = msg "panel-open launcher";
        };
      };

      menus."Mod+S" = {
        r = {
          desc = "toggle recording";
          cmd = recorder "toggle";
        };
        a = {
          desc = "toggle replay";
          cmd = "${enableReplay} && ${recorder "replay-toggle"}";
        };
        s = {
          desc = "save replay";
          cmd = recorder "replay-save";
        };
      };
    };
}
