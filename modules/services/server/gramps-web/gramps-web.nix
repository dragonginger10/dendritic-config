let
  domain = "tree.dragonslibrary.xyz";
  port = 8083;
  stateDir = "/var/lib/gramps-web";
  dumpDir = "/var/backup/gramps-web";
in
{
  # Gramps Web: the family tree in the browser, at tree.dragonslibrary.xyz. Packages
  # gramps-web-api (backend) and gramps-web (frontend) are in packages/; nixpkgs has neither.
  # Sign-in through Authelia is in authelia.nix beside this file.
  #
  # One tree, "Family Tree", made on first start. Gramps keeps it in SQLite under
  # gramps/grampsdb/, with users and the search index in SQLite beside it: no PostgreSQL.
  # A Celery worker (gramps-web-celery) runs the background tasks, with Redis on a Unix socket
  # as its queue. The Gramps Web Sync addon refuses to sync without one; it costs ~250 MB.
  # No mail on hoseki, so no sign-up or password-reset mails; sign-ups are off.
  #
  # Admin CLI: `sudo gramps-web <args>`, e.g. `sudo gramps-web user add <name> <pw> --role 4`
  # for a local owner (roles: 1 member, 2 contributor, 3 editor, 4 owner, 5 admin).
  #
  # Desktop Gramps (features/gramps) syncs with this tree through the Gramps Web Sync addon.
  #
  # Backup: a nightly SQLite-safe copy of the databases (02:45) into /var/backup/gramps-web,
  # plus the media folder, both in the restic backup (services/server/backup).
  flake.modules.nixos.gramps-web =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      user = "gramps-web";
      redis = config.services.redis.servers.gramps-web;
      queue = "redis+socket://${redis.unixSocket}";
      environment = {
        GRAMPSWEB_TREE = "Family Tree";
        GRAMPSWEB_BASE_URL = "https://${domain}";
        GRAMPSWEB_USER_DB_URI = "sqlite:///${stateDir}/users.sqlite";
        GRAMPSWEB_SEARCH_INDEX_DB_URI = "sqlite:///${stateDir}/search_index.db";
        GRAMPSWEB_MEDIA_BASE_DIR = "${stateDir}/media";
        GRAMPSWEB_STATIC_PATH = "${pkgs.local.gramps-web}";
        GRAMPSWEB_THUMBNAIL_CACHE_CONFIG__CACHE_DIR = "/var/cache/gramps-web/thumbnails";
        GRAMPSWEB_REQUEST_CACHE_CONFIG__CACHE_DIR = "/var/cache/gramps-web/requests";
        GRAMPSWEB_PERSISTENT_CACHE_CONFIG__CACHE_DIR = "${stateDir}/persistent_cache";
        GRAMPSWEB_REPORT_DIR = "/var/cache/gramps-web/reports";
        GRAMPSWEB_EXPORT_DIR = "/var/cache/gramps-web/exports";
        # Traefik is the one proxy in front: trust its X-Forwarded-For for rate limits.
        GRAMPSWEB_PROXY_FIX_X_FOR = "1";
        GRAMPSWEB_REGISTRATION_DISABLED = "true";
        GRAMPSWEB_DISABLE_TELEMETRY = "true";
        # The task queue: the web app sends tasks, gramps-web-celery runs them.
        GRAMPSWEB_CELERY_CONFIG__broker_url = queue;
        GRAMPSWEB_CELERY_CONFIG__result_backend = queue;
        # Gramps' own config, plugins and trees: ${stateDir}/gramps (trees in grampsdb/).
        HOME = stateDir;
        GRAMPSHOME = stateDir;
        # yclade's YFull tree download, for the Y-DNA view.
        XDG_CACHE_HOME = "/var/cache/gramps-web";
        LANG = "en_US.UTF-8";
        LOCALE_ARCHIVE = "${config.i18n.glibcLocales}/lib/locale/locale-archive";
      };
      # Reads the secrets from systemd credentials into the environment, then runs the
      # command: the server, `user migrate` before it, the task worker or the admin CLI.
      withSecrets = pkgs.writeShellScript "gramps-web-env" ''
        GRAMPSWEB_SECRET_KEY=$(< "$CREDENTIALS_DIRECTORY/secret-key")
        export GRAMPSWEB_SECRET_KEY
        if [ -e "$CREDENTIALS_DIRECTORY/oidc-secret" ]; then
          GRAMPSWEB_OIDC_CLIENT_SECRET=$(< "$CREDENTIALS_DIRECTORY/oidc-secret")
          export GRAMPSWEB_OIDC_CLIENT_SECRET
        fi
        exec "$@"
      '';
      api = pkgs.local.gramps-web-api;
      unit = config.systemd.services.gramps-web;
      addons = pkgs.local.gramps-web-addons;
      # Gramps' per-user addon folder: $GRAMPSHOME/gramps/gramps<major><minor>/plugins.
      pluginDir = "${stateDir}/gramps/gramps${lib.concatStrings (lib.take 2 (lib.splitVersion pkgs.gramps.version))}/plugins";
    in
    {
      # For the backup module, which can't look for the unit in systemd.services (recursion).
      options.preferences.gramps-web.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        readOnly = true;
        description = "Whether this host runs Gramps Web.";
      };

      config = {
        secrets.gramps-web-secret-key = {
          rekeyFile = ./secret-key.age;
          # Read by systemd as root (LoadCredential), so root-owned is fine.
          mode = "0400";
          # Signs sessions and tokens; changing it signs everyone out.
          generator.script = "alnum";
        };

        users = {
          users.${user} = {
            isSystemUser = true;
            group = user;
            home = stateDir;
            # For the Redis socket, which is mode 660.
            extraGroups = [ redis.group ];
          };
          groups.${user} = { };
        };

        # The task queue, on a Unix socket only (a named server listens on no port).
        services.redis.servers.gramps-web.enable = true;

        # The admin CLI, run in the service's environment and credentials.
        environment.systemPackages = [
          (pkgs.writeShellScriptBin "gramps-web" ''
            exec ${config.systemd.package}/bin/systemd-run --pipe --wait --collect --quiet \
              --uid=${user} --gid=${user} --working-directory=${stateDir} \
              ${
                lib.concatMapStringsSep " " (n: "--setenv=${lib.escapeShellArg "${n}=${unit.environment.${n}}"}") (
                  lib.attrNames unit.environment
                )
              } \
              ${
                lib.concatMapStringsSep " " (
                  c: "--property=${lib.escapeShellArg "LoadCredential=${c}"}"
                ) unit.serviceConfig.LoadCredential
              } \
              ${withSecrets} ${lib.getExe api} "$@"
          '')
        ];

        systemd = {
          services = {
            gramps-web = {
              description = "Gramps Web";
              wantedBy = [ "multi-user.target" ];
              after = [
                "network.target"
                "redis-gramps-web.service"
              ];
              wants = [ "redis-gramps-web.service" ];
              inherit environment;
              # Picks up new addons; tmpfiles relinks them on switch.
              restartTriggers = [ addons ];
              serviceConfig = {
                User = user;
                Group = user;
                StateDirectory = "gramps-web gramps-web/media";
                StateDirectoryMode = "0750";
                CacheDirectory = "gramps-web";
                WorkingDirectory = stateDir;
                LoadCredential = [ "secret-key:${config.secrets.gramps-web-secret-key.path}" ];
                # Upgrades the users database schema after a package bump; a no-op otherwise.
                ExecStartPre = "${withSecrets} ${lib.getExe api} user migrate";
                ExecStart = lib.escapeShellArgs [
                  withSecrets
                  "${api}/bin/gramps-web-api-gunicorn"
                  "--workers"
                  "2"
                  "--bind"
                  "127.0.0.1:${toString port}"
                  # Some imports and exports still run inside the request; match Traefik's
                  # 600 s read timeout so big GEDCOM files finish.
                  "--timeout"
                  "600"
                  "--limit-request-line"
                  "8190"
                  "gramps_webapi.wsgi:app"
                ];
                Restart = "on-failure";
                # Keep it from starving Immich or Forgejo on hoseki's 4 GB. Measured locally: about
                # 250 MB per worker after a few requests, 500 MB in all.
                MemoryMax = "1G";

                NoNewPrivileges = true;
                PrivateTmp = true;
                PrivateDevices = true;
                ProtectSystem = "strict";
                ProtectHome = true;
                ProtectKernelTunables = true;
                ProtectKernelModules = true;
                ProtectControlGroups = true;
                RestrictSUIDSGID = true;
                LockPersonality = true;
              };
            };

            # The background task worker: sync with desktop Gramps, imports, exports, reports and
            # search reindexing. Same user, environment, credentials and files as the web app.
            gramps-web-celery = {
              description = "Gramps Web task worker";
              wantedBy = [ "multi-user.target" ];
              after = [
                "network.target"
                "redis-gramps-web.service"
                # Let `user migrate` finish before the worker opens the users database.
                "gramps-web.service"
              ];
              requires = [ "redis-gramps-web.service" ];
              # Tasks (exports, reports) use the addons' filters too.
              restartTriggers = [ addons ];
              environment = lib.removeAttrs unit.environment [ "PATH" ];
              serviceConfig =
                lib.removeAttrs unit.serviceConfig [
                  "ExecStartPre"
                  "ExecStart"
                  "MemoryMax"
                ]
                // {
                  ExecStart = lib.escapeShellArgs [
                    withSecrets
                    "${api}/bin/gramps-web-api-celery"
                    "--app"
                    "gramps_webapi.celery"
                    "worker"
                    "--loglevel"
                    "INFO"
                    # One task at a time is plenty for one family and keeps it small on 4 GB.
                    "--concurrency"
                    "1"
                  ];
                  MemoryMax = "768M";
                };
            };

            # SQLite-safe copies of the users database and each tree, for restic. Media files are
            # backed up from the state directory directly; the search index and caches rebuild.
            # Restore: stop gramps-web, copy the files back to /var/lib/gramps-web, chown gramps-web.
            gramps-web-dump = {
              description = "Copy Gramps Web's databases for the backup";
              startAt = "02:45";
              path = [ pkgs.sqlite ];
              serviceConfig = {
                Type = "oneshot";
                User = user;
                Group = user;
                UMask = "0077";
              };
              script = ''
                rm -rf ${dumpDir}/new
                mkdir -p ${dumpDir}/new/grampsdb
                sqlite3 ${stateDir}/users.sqlite ".backup ${dumpDir}/new/users.sqlite"
                for tree in ${stateDir}/gramps/grampsdb/*/; do
                  name=$(basename "$tree")
                  mkdir -p ${dumpDir}/new/grampsdb/$name
                  # The tree's other files: its name, backend and undo history.
                  find "$tree" -maxdepth 1 -type f ! -name 'sqlite.db*' -exec cp {} ${dumpDir}/new/grampsdb/$name/ \;
                  sqlite3 "$tree/sqlite.db" ".backup ${dumpDir}/new/grampsdb/$name/sqlite.db"
                done
                rm -rf ${dumpDir}/current
                mv ${dumpDir}/new ${dumpDir}/current
              '';
            };
          };
          tmpfiles.rules = [
            "d ${dumpDir} 0700 ${user} ${user} -"
            # The addons Gramps Web expects (packages/gramps-web-addons.nix); without
            # FilterRules the relationship graph fails with "Not Found". The folder itself is
            # the link: Gramps doesn't follow links to single addons inside it.
            "d ${stateDir}/gramps 0750 ${user} ${user} -"
            "d ${dirOf pluginDir} 0750 ${user} ${user} -"
            "L+ ${pluginDir} - - - - ${addons}"
          ];
        };

        services.traefik.dynamicConfigOptions.http = {
          services.gramps-web.loadBalancer.servers = [ { url = "http://127.0.0.1:${toString port}"; } ];
          routers.gramps-web = {
            entryPoints = [ "websecure" ];
            service = "gramps-web";
            rule = "Host(`${domain}`)";
          };
        };
      };
    };
}
