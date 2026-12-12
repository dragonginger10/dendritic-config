{ self, ... }:
{
  # voxtype: push-to-talk voice-to-text daemon (whisper.cpp, Vulkan GPU build).
  # Mod+V toggles recording; the transcript is typed at the cursor (wtype),
  # falling back to the clipboard. Docs: https://voxtype.io/docs/
  flake.modules = {
    nixos.voxtype =
      { config, ... }:
      {
        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.voxtype
        ];
      };

    homeManager.voxtype =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.preferences.voxtype;
      in
      {
        options.preferences.voxtype = {
          package = lib.mkPackageOption pkgs "voxtype-vulkan" { };

          model = lib.mkOption {
            type = lib.types.enum [
              "tiny"
              "tiny.en"
              "base"
              "base.en"
              "small"
              "small.en"
              "medium"
              "medium.en"
              "large-v3"
              "large-v3-turbo"
            ];
            default = "base.en";
            example = "large-v3-turbo";
            description = ''
              Whisper model to transcribe with. It is downloaded on login by the
              voxtype-model-loader user service. `.en` models are English-only but
              faster and more accurate for English.
            '';
          };

          language = lib.mkOption {
            type = lib.types.str;
            default = "en";
            description = ''Spoken language, or "auto" to detect it (needs a non-.en model).'';
          };
        };

        config.services.voxtype = {
          enable = true;
          inherit (cfg) package;
          loadModels = [ cfg.model ];
          settings = {
            # Recording is driven by the compositor bind below, not evdev.
            state_file = "auto";
            hotkey.enabled = false;
            whisper = {
              inherit (cfg) model language;
            };
          };
        };
      };

    # Spawned by name so the shared niri wrapper doesn't pull voxtype onto
    # hosts that don't import this feature.
    wrapper.niri.settings.binds."Mod+V".spawn = [
      "voxtype"
      "record"
      "toggle"
    ];
  };
}
