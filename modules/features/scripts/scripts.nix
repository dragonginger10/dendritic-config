{
  # Personal scripts: every file in ./bin is linked into ~/.local/bin, except the
  # names in `preferences.scripts.disabled`. The links point at the checkout, not
  # the store, and a systemd path unit re-syncs them when the folder changes, so
  # edits, new scripts and removals are all live. Only changing the list needs a switch.
  flake.modules.homeManager.scripts =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.preferences.scripts;

      # Only ever touches links that point into cfg.dir; files and links that
      # other tools put in ~/.local/bin are left alone.
      sync = pkgs.writeShellApplication {
        name = "sync-local-scripts";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          src=${lib.escapeShellArg cfg.dir}
          dest=${lib.escapeShellArg "${config.home.homeDirectory}/.local/bin"}
          disabled=(${lib.escapeShellArgs cfg.disabled})

          is_disabled() {
            local name
            for name in "''${disabled[@]}"; do
              [[ $name == "$1" ]] && return 0
            done
            return 1
          }

          mkdir -p "$dest"

          for link in "$dest"/*; do
            [[ -L $link && $(readlink "$link") == "$src"/* ]] || continue
            if [[ ! -e $link ]] || is_disabled "''${link##*/}"; then
              rm "$link"
            fi
          done

          for file in "$src"/*; do
            name=''${file##*/}
            if [[ ! -f $file ]] || is_disabled "$name"; then
              continue
            fi
            if [[ -L $dest/$name && $(readlink "$dest/$name") == "$file" ]]; then
              continue
            elif [[ -e $dest/$name || -L $dest/$name ]]; then
              echo "scripts: $dest/$name already exists, not linking $file" >&2
            else
              ln -s "$file" "$dest/$name"
            fi
          done
        '';
      };
    in
    {
      options.preferences.scripts = {
        disabled = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "port_ping" ];
          description = "File names in this feature's bin/ to keep out of ~/.local/bin.";
        };

        dir = lib.mkOption {
          type = lib.types.str;
          default = "${config.home.homeDirectory}/Documents/Projects/dendritic-config/modules/features/scripts/bin";
          defaultText = lib.literalExpression ''"''${config.home.homeDirectory}/Documents/Projects/dendritic-config/modules/features/scripts/bin"'';
          description = "This feature's bin/ in the local checkout; the links point here.";
        };
      };

      config = {
        home.activation.localScripts = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          run ${lib.getExe sync}
        '';

        systemd.user = {
          paths.local-scripts = {
            Unit.Description = "Watch the config repo's scripts folder";
            Path.PathChanged = cfg.dir;
            Install.WantedBy = [ "default.target" ];
          };
          services.local-scripts = {
            Unit = {
              Description = "Link the config repo's scripts into ~/.local/bin";
              # Every save in the folder triggers a run; a burst must not trip the limit.
              StartLimitIntervalSec = 0;
            };
            Service = {
              Type = "oneshot";
              ExecStart = lib.getExe sync;
            };
            # Catches changes made while logged out.
            Install.WantedBy = [ "default.target" ];
          };
        };
      };
    };
}
