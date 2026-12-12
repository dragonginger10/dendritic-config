{ self, ... }:
let
  # Declared on both the NixOS and home-manager side so the model can be set
  # from a host (`preferences.voxtype.model = ...;`) or from a user/standalone
  # HM config. The NixOS side forwards its values to the primary user's HM.
  voxtypeOptions =
    { lib, pkgs, ... }:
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
    };
in
{
  # voxtype: push-to-talk voice-to-text daemon (whisper.cpp, Vulkan GPU build).
  # Mod+V (the shared `dictate` bind, features/dictation) toggles recording;
  # the transcript is typed at the cursor (wtype), falling back to the
  # clipboard. Docs: https://voxtype.io/docs/
  flake.modules = {
    nixos.voxtype =
      { config, ... }:
      {
        imports = [ voxtypeOptions ];

        home-manager.users.${config.preferences.user.name} = {
          imports = [ self.modules.homeManager.voxtype ];
          preferences.voxtype = {
            inherit (config.preferences.voxtype) package model language;
          };
        };
      };

    homeManager.voxtype =
      { config, ... }:
      let
        cfg = config.preferences.voxtype;
      in
      {
        imports = [
          voxtypeOptions
          self.modules.homeManager.dictation
        ];

        preferences.dictation.providers.voxtype = [
          "voxtype"
          "record"
          "toggle"
        ];

        services.voxtype = {
          enable = true;
          inherit (cfg) package;
          loadModels = [ cfg.model ];
          settings = {
            # Recording is driven by the Mod+V niri bind, not evdev.
            state_file = "auto";
            hotkey.enabled = false;
            whisper = {
              inherit (cfg) model language;
            };
          };
        };
      };
  };
}
