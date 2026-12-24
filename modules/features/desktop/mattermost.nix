let
  # The Calls widget resizes itself to fit its contents, and niri lets a
  # floating window do that whatever min-height says, so raise the floor in the
  # app: from 90 px to three times the 100 px it normally settles at.
  mattermost =
    pkgs:
    pkgs.mattermost-desktop.overrideAttrs (old: {
      postPatch = old.postPatch + ''
        substituteInPlace src/common/utils/constants.ts \
          --replace-fail 'MINIMUM_CALLS_WIDGET_HEIGHT = 90;' 'MINIMUM_CALLS_WIDGET_HEIGHT = 300;'
        substituteInPlace src/app/callsWidgetWindow.ts \
          --replace-fail 'Math.ceil(height * zoomFactor)' \
            'Math.max(Math.ceil(height * zoomFactor), MINIMUM_CALLS_WIDGET_HEIGHT)'
      '';
    });
in
{
  flake.modules.homeManager.gui =
    { pkgs, ... }:
    {
      home.packages = [ (mattermost pkgs) ];
    };

  flake.modules.wrapper.niri =
    { lib, pkgs, ... }:
    {
      menus."Mod+d".m = {
        desc = "mattermost";
        cmd = lib.getExe (mattermost pkgs);
      };

      settings.window-rules = [
        {
          matches = [
            {
              app-id = "^Mattermost\\.Desktop$";
              title = "^Calls Widget$";
            }
          ];
          open-floating = true;
          default-floating-position = _: {
            props = {
              x = 16;
              y = 16;
              relative-to = "top-left";
            };
          };
          # The widget is mostly transparent, and the ring would fill it in.
          focus-ring.off = _: { };
        }
      ];
    };
}
