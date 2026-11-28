{ self, ... }:
{
  # asryx: push-to-toggle speech-to-clipboard (whisper.cpp).
  # First run needs a model: `asryx --model install base.en`.
  flake.modules = {
    nixos.asryx =
      { config, ... }:
      {
        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.asryx
        ];
      };

    homeManager.asryx =
      { pkgs, ... }:
      {
        home.packages = [ pkgs.local.asryx ];
      };

    # Spawned by name so the shared niri wrapper doesn't pull asryx onto
    # hosts that don't import this feature.
    wrapper.niri.settings.binds."Mod+A".spawn = "asryx";
  };
}
