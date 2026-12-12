{ self, ... }:
let
  # Declared on both the NixOS and home-manager side so the model can be set
  # from a host (`preferences.whisrs.model = ...;`) or from a user/standalone
  # HM config. The NixOS side forwards its values to the primary user's HM.
  whisrsOptions =
    { lib, pkgs, ... }:
    {
      options.preferences.whisrs = {
        package = lib.mkPackageOption pkgs "whisrs" { };

        model = lib.mkOption {
          # The models `whisrs setup` offers (src/config/catalog.rs upstream).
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
            "large-v3-q5_0"
            "large-v3-turbo"
            "large-v3-turbo-q5_0"
            "large-v3-turbo-q8_0"
          ];
          default = "base.en";
          example = "large-v3-turbo-q5_0";
          description = ''
            whisper.cpp model for the offline `local-whisper` backend. It is
            downloaded from Hugging Face on login by the whisrs-model user
            service. `.en` models are English-only but faster and more accurate
            for English.
          '';
        };

        language = lib.mkOption {
          type = lib.types.str;
          default = "en";
          description = ''Spoken language, or "auto" to detect it (needs a non-.en model).'';
        };

        settings = lib.mkOption {
          inherit ((pkgs.formats.toml { })) type;
          default = { };
          example = {
            general.remove_filler_words = true;
          };
          description = ''
            Extra config.toml keys, merged over the defaults this module sets.
            Reference: https://github.com/y0sif/whisrs/blob/main/docs/config-reference.md
          '';
        };
      };
    };
in
{
  # whisrs: voice-to-text daemon (whisrsd) + CLI, run fully offline through
  # whisper.cpp. Mod+V (the shared `dictate` bind, features/dictation) runs
  # `whisrs toggle`; text is typed at the cursor through the Wayland virtual
  # keyboard, with uinput as the fallback. Docs: https://github.com/y0sif/whisrs
  flake.modules = {
    nixos.whisrs =
      { config, ... }:
      {
        # uinput is whisrs' typing fallback; nixpkgs' package leaves out the
        # upstream udev rule in favour of hardware.uinput.enable.
        imports = [
          whisrsOptions
          self.modules.nixos.uinput
        ];

        home-manager.users.${config.preferences.user.name} = {
          imports = [ self.modules.homeManager.whisrs ];
          preferences.whisrs = {
            inherit (config.preferences.whisrs)
              package
              model
              language
              settings
              ;
          };
        };
      };

    homeManager.whisrs =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.preferences.whisrs;
        modelDir = "${config.xdg.dataHome}/whisrs/models";
        modelFile = "${modelDir}/ggml-${cfg.model}.bin";

        configFile = (pkgs.formats.toml { }).generate "whisrs-config.toml" (
          lib.recursiveUpdate {
            general = {
              backend = "local-whisper";
              inherit (cfg) language;
            };
            local-whisper.model_path = modelFile;
          } cfg.settings
        );

        fetchModel = pkgs.writeShellScript "whisrs-fetch-model" ''
          set -eu
          [ -s ${lib.escapeShellArg modelFile} ] && exit 0
          mkdir -p ${lib.escapeShellArg modelDir}
          ${lib.getExe pkgs.curl} -fL --retry 3 \
            -o ${lib.escapeShellArg "${modelFile}.part"} \
            https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-${cfg.model}.bin
          mv ${lib.escapeShellArg "${modelFile}.part"} ${lib.escapeShellArg modelFile}
        '';
      in
      {
        imports = [
          whisrsOptions
          self.modules.homeManager.dictation
        ];

        preferences.dictation.providers.whisrs = [
          (lib.getExe cfg.package)
          "toggle"
        ];

        home.packages = [ cfg.package ];

        # Managed declaratively, so `whisrs config` / `whisrs setup` can't save
        # changes: set them through preferences.whisrs.settings instead.
        xdg.configFile."whisrs/config.toml".source = configFile;

        systemd.user.services = {
          whisrs-model = {
            Unit.Description = "Download the whisrs whisper.cpp model (${cfg.model})";
            Service = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = "${fetchModel}";
              # Login can beat the network; retry instead of leaving no model.
              Restart = "on-failure";
              RestartSec = 30;
            };
            Install.WantedBy = [ "default.target" ];
          };

          whisrs = {
            Unit = {
              Description = "whisrs dictation daemon";
              Documentation = "https://github.com/y0sif/whisrs";
              After = [
                "graphical-session.target"
                "whisrs-model.service"
              ];
              Wants = [ "whisrs-model.service" ];
              PartOf = [ "graphical-session.target" ];
              X-Restart-Triggers = [ "${configFile}" ];
            };
            Service = {
              ExecStart = lib.getExe' cfg.package "whisrsd";
              Restart = "on-failure";
              RestartSec = 3;
              # Compositor variables for window tracking (from upstream's unit).
              PassEnvironment = [
                "NIRI_SOCKET"
                "WAYLAND_DISPLAY"
                "DISPLAY"
                "XAUTHORITY"
                "XDG_SESSION_TYPE"
                "XDG_CURRENT_DESKTOP"
                "XDG_RUNTIME_DIR"
              ];
            };
            Install.WantedBy = [ "graphical-session.target" ];
          };
        };
      };
  };
}
