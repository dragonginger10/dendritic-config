let
  domain = "stcc.dragonslibrary.xyz";
  port = 8084;
  stateDir = "/var/lib/stcc";
  dumpDir = "/var/backup/stcc";
in
{
  # SpaceTraders Command Center (stcc): JP's own dashboard and automation server for
  # spacetraders.io, at stcc.dragonslibrary.xyz. One Go binary on loopback, data in SQLite.
  #
  # stcc has no login of its own: it trusts the Remote-User header from Traefik's `authelia`
  # forward-auth middleware and answers 401 without it. So the site is only published while
  # Authelia runs, for Authelia's `admins` group only. The service itself runs either way, so
  # automation keeps going while Authelia is off.
  #
  # Tokens are pasted in the web UI on first visit, never in this config. stcc encrypts them in
  # its database with a key file it makes on first start (<stateDir>/secret.key).
  #
  # Backup: a nightly copy of the database (02:50) into restic, without the key file, as upstream
  # intends (the key never travels with copies of the database). After a restore, paste the
  # tokens again in Settings; the Annals, settings and the rest come back from the copy.
  flake.modules.nixos.stcc =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      # For the backup module, which can't look for the unit in systemd.services (recursion).
      options.preferences.stcc.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        readOnly = true;
        description = "Whether this host runs the SpaceTraders Command Center.";
      };

      config = lib.mkMerge [
        {
          systemd.services = {
            stcc = {
              description = "SpaceTraders Command Center";
              wantedBy = [ "multi-user.target" ];
              wants = [ "network-online.target" ];
              after = [ "network-online.target" ];
              environment = {
                STCC_LISTEN = "127.0.0.1:${toString port}";
                STCC_DATA_DIR = stateDir;
              };
              serviceConfig = {
                ExecStart = lib.getExe pkgs.local.stcc;
                DynamicUser = true;
                StateDirectory = "stcc";
                StateDirectoryMode = "0700";
                UMask = "0077";
                Restart = "on-failure";
                RestartSec = 5;

                CapabilityBoundingSet = "";
                LockPersonality = true;
                MemoryDenyWriteExecute = true;
                NoNewPrivileges = true;
                PrivateDevices = true;
                PrivateUsers = true;
                ProtectClock = true;
                ProtectControlGroups = true;
                ProtectHome = true;
                ProtectHostname = true;
                ProtectKernelLogs = true;
                ProtectKernelModules = true;
                ProtectKernelTunables = true;
                ProtectProc = "invisible";
                ProcSubset = "pid";
                RestrictAddressFamilies = [
                  "AF_INET"
                  "AF_INET6"
                  "AF_UNIX"
                ];
                RestrictNamespaces = true;
                RestrictRealtime = true;
                RestrictSUIDSGID = true;
                SystemCallArchitectures = "native";
                SystemCallFilter = [
                  "@system-service"
                  "~@privileged"
                ];
              };
            };

            # A consistent copy of the live (WAL-mode) database for the 03:00 restic run.
            stcc-dump = {
              description = "Copy the SpaceTraders Command Center database for the backup";
              startAt = "02:50";
              path = [ pkgs.sqlite ];
              serviceConfig = {
                Type = "oneshot";
                UMask = "0077";
              };
              script = ''
                mkdir -p ${dumpDir}
                # DynamicUser: /var/lib/stcc is a symlink into /var/lib/private.
                sqlite3 ${stateDir}/stcc.db ".backup ${dumpDir}/stcc.db.new"
                mv ${dumpDir}/stcc.db.new ${dumpDir}/stcc.db
              '';
            };
          };
        }

        (lib.mkIf (config.preferences.authelia.enable or false) {
          services.authelia.instances.main.settings.access_control.rules = [
            {
              domain = [ domain ];
              policy = "two_factor";
              subject = [ "group:admins" ];
            }
            {
              domain = [ domain ];
              policy = "deny";
            }
          ];

          services.traefik.dynamicConfigOptions.http = {
            services.stcc.loadBalancer.servers = [ { url = "http://127.0.0.1:${toString port}"; } ];
            routers.stcc = {
              entryPoints = [ "websecure" ];
              service = "stcc";
              rule = "Host(`${domain}`)";
              # Sets Remote-User, which stcc trusts as the signed-in user.
              middlewares = [ "authelia" ];
            };
          };
        })
      ];
    };
}
