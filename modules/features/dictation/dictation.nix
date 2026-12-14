{
  # Shared Mod+V "dictate" bind for the voice-to-text features (currently voxtype).
  # The niri wrapper is built once for every host, so the bind can't depend on
  # which feature a host imports. Instead Mod+V spawns `dictate`, and each
  # feature registers the command `dictate` runs. Only one may be registered
  # per user, or Mod+V would be ambiguous: that is an eval error.
  flake.modules.homeManager.dictation =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (config.preferences.dictation) providers;
      names = lib.attrNames providers;
    in
    {
      # Imported by every dictation feature; the key dedupes it.
      key = "dendritic#homeManager.dictation";

      options.preferences.dictation.providers = lib.mkOption {
        type = with lib.types; attrsOf (listOf str);
        default = { };
        example = {
          voxtype = [
            "voxtype"
            "record"
            "toggle"
          ];
        };
        description = "Dictation features by name, each with the command Mod+V (`dictate`) runs for it.";
      };

      config = lib.mkIf (names != [ ]) {
        assertions = [
          {
            assertion = lib.length names == 1;
            message = "Mod+V dictation: import only one of ${lib.concatStringsSep ", " names} on a host (each binds Mod+V).";
          }
        ];

        home.packages = [
          (pkgs.writeShellScriptBin "dictate" ''
            exec ${lib.escapeShellArgs providers.${lib.head names}} "$@"
          '')
        ];
      };
    };

  # Spawned by name so hosts without a dictation feature just get a no-op key.
  flake.modules.wrapper.niri.settings.binds."Mod+V".spawn = "dictate";
}
