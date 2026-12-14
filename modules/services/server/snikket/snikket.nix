{
  # Snikket (XMPP chat server) without Docker: the pieces of the snikket-server
  # image rebuilt on NixOS's own services.
  #
  #   Prosody      services.prosody, running prosody-snikket (Snikket's trunk
  #                snapshot) with Snikket's modules from snikket-server
  #   Web portal   snikket-web-portal (Hypercorn), behind Traefik
  #   TURN/STUN    services.coturn, for audio and video calls
  #   Certificates security.acme by Cloudflare DNS-01, for Prosody and coturn
  #   nginx proxy  Traefik routers reproducing snikket-web-proxy's routes
  #
  # The Prosody config is a translation of snikket-server's
  # ansible/files/prosody.cfg.lua, with its SNIKKET_* settings as options.
  # On a snikket-server bump, diff that file and port the changes here.
  #
  # Internal keys (TURN secret, OAuth2 registration key, portal session key) are
  # generated on first start under /var/lib/snikket, as the Docker image does.
  # To manage one in agenix instead, add its .age file beside this module
  # (see `internalSecrets` below); it is then used in place of the generated one.
  #
  # First admin, after the first deploy: `sudo snikket-create-invite --admin`.
  flake.modules.nixos.snikket =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.snikket;
      inherit (cfg) domain;
      stateDir = "/var/lib/snikket";
      certDir = config.security.acme.certs.${domain}.directory;
      prosodyPort = 5280;
      days = n: n * 86400;
      gib = n: n * 1024 * 1024 * 1024;

      # name -> agenix file that overrides the generated key, if it exists.
      internalSecrets = {
        turn-secret = ./turn-secret.age;
        oauth2-registration-key = ./oauth2-registration-key.age;
        portal-secret-key = ./portal-secret-key.age;
      };
      inAgenix = name: builtins.pathExists internalSecrets.${name};
      generated = lib.filter (name: !inAgenix name) (lib.attrNames internalSecrets);
      secretPath =
        name: if inAgenix name then config.secrets."snikket-${name}".path else "${stateDir}/${name}";
      credential = name: "${name}:${secretPath name}";

      # Prosody's config is passed through envsubst when the service starts
      # (nixpkgs' prosody module), which is how these secrets get in. It also
      # means a literal `$` anywhere in the config is eaten.
      luaList = items: "{ ${lib.concatMapStringsSep "; " (i: ''"${i}"'') items} }";

      # The global modules_enabled list of upstream's prosody.cfg.lua.
      globalModules = [
        # Generally required
        "roster"
        "saslauth"
        "tls"
        "disco"
        # Not essential, but recommended
        "carbons"
        "pep"
        "blocklist"
        "vcard4"
        "vcard_legacy"
        "password_policy"
        # Nice to have
        "uptime"
        "time"
        "ping"
        "register"
        "mam"
        "csi_simple"
        # SASL2/FAST
        "sasl2"
        "sasl2_bind2"
        "sasl2_sm"
        "sasl2_fast"
        "client_management"
        # Event auditing
        "audit"
        "audit_auth"
        "audit_status"
        "audit_user_accounts"
        # Push notifications
        "cloud_notify"
        "cloud_notify_extensions"
        "push2"
        # HTTP modules
        "bosh"
        "websocket"
        "http_host_status_check"
        "http_xep227"
        # Other specific functionality
        "limits"
        "watchregistrations"
        "proxy65"
        "smacks"
        "email"
        "http_altconnect"
        "bookmarks"
        "update_check"
        "update_notify"
        "admin_shell"
        "snikket_client_id"
        "snikket_ios_preserve_push"
        "snikket_restricted_users"
        "admin_blocklist"
        "snikket_server_vcard"
        "snikket_version"
        "snikket_portal_login"
        "account_activity"
        "migrate_lastlog2"
        "protect_last_admin"
        "c2s_limit_sessions"
        # Spam/abuse management
        "spam_reporting"
        "watch_spam_reports"
        "server_contact_info"
        "http_files"
        # Invites
        "invites"
        "invites_adhoc"
        "invites_api"
        "invites_groups"
        "invites_register"
        "invites_register_api"
        "invites_tracking"
        "invites_default_group"
        "invites_bootstrap"
        "firewall"
        # Circles
        "groups_internal"
        "groups_migration"
        "groups_muc_bookmarks"
        # For the web portal
        "http_oauth2"
        "http_admin_api"
        "rest"
        # Monitoring & maintenance
        "measure_process"
        "measure_active_users"
        "measure_lua"
        "measure_malloc"
      ]
      ++ lib.optional cfg.turn.enable "turn_external";

      mucModules = [
        "muc_mam"
        "muc_moderation"
        "muc_local_only"
        "muc_defaults"
        "muc_offline_delivery"
        "snikket_restricted_users"
        "snikket_deprecate_general_muc"
        "muc_auto_reserve_nicks"
      ];

      createInvite = pkgs.writeShellApplication {
        name = "snikket-create-invite";
        runtimeInputs = [
          config.services.prosody.package
          pkgs.qrencode
          pkgs.util-linux
        ];
        text = ''
          # Port of snikket-server's create-invite helper. Run as root:
          #   snikket-create-invite [--qr] [--admin] [--group <id>]
          #   snikket-create-invite [--qr] --reset <user>
          show_qr=0
          if [ "''${1-}" = "--qr" ]; then
            show_qr=1
            shift
          fi

          ctl() { runuser -u ${config.services.prosody.user} -- prosodyctl shell "$@"; }

          if [ "''${1-}" = "--reset" ]; then
            jid="$2"
            if [[ $jid != *@* ]]; then jid="$jid@${domain}"; fi
            url=$(ctl invite create_reset "$jid" | sed -n 's/^OK: //;T;p')
          else
            url=$(ctl invite create_account "$@" "${domain}" | sed -n 's/^OK: //;T;p')
          fi

          echo
          echo "Your invite link: $url"
          echo
          if [ "$show_qr" = 1 ]; then
            qrencode -t ansi <<<"$url"
          fi
        '';
      };

      # The portal reads its session key from this file at startup
      # (SNIKKET_WEB_PYENV), so the key never sits in the environment.
      portalEnv = pkgs.writeText "snikket-web-portal-env.py" ''
        import os

        with open(os.path.join(os.environ["CREDENTIALS_DIRECTORY"], "secret-key")) as f:
            SNIKKET_WEB_SECRET_KEY = f.read().strip()
      '';
    in
    {
      options.services.snikket = {
        domain = lib.mkOption {
          type = lib.types.str;
          example = "chat.example.com";
          description = ''
            Snikket's domain (SNIKKET_DOMAIN). It is part of every user's address,
            so changing it later means new accounts. `groups.<domain>` and
            `share.<domain>` need DNS records too.
          '';
        };
        siteName = lib.mkOption {
          type = lib.types.str;
          default = cfg.domain;
          defaultText = lib.literalExpression "config.services.snikket.domain";
          description = "Name shown in the apps and the web portal (SNIKKET_SITE_NAME).";
        };
        retentionDays = lib.mkOption {
          type = lib.types.ints.positive;
          default = 7;
          description = "Days to keep message archives and shared files (SNIKKET_RETENTION_DAYS).";
        };
        uploads = {
          storageLimitGB = lib.mkOption {
            type = lib.types.nullOr lib.types.ints.positive;
            default = null;
            description = "Total space for shared files, in GiB (SNIKKET_UPLOAD_STORAGE_GB). Null is unlimited.";
          };
          dailyLimitPerUserGB = lib.mkOption {
            type = lib.types.nullOr lib.types.ints.positive;
            default = null;
            description = "Daily upload quota per user, in GiB (SNIKKET_DAILY_UPLOAD_LIMIT_PER_USER_GB). Null is unlimited.";
          };
        };
        maxClientsPerUser = lib.mkOption {
          type = lib.types.ints.positive;
          default = 10;
          description = "Devices one account may have connected at once (SNIKKET_MAX_USER_CLIENTS).";
        };
        abuseEmail = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Published abuse contact (SNIKKET_ABUSE_EMAIL).";
        };
        securityEmail = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Published security contact (SNIKKET_SECURITY_EMAIL).";
        };
        updateCheck = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Check Snikket's release feed over DNS and tell admins about new releases
            (SNIKKET_UPDATE_CHECK). Off by default: this build tracks pinned
            commits, not releases, so the notices wouldn't apply.
          '';
        };
        turn = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Run coturn for audio and video calls (SNIKKET_TWEAK_TURNSERVER).";
          };
          minPort = lib.mkOption {
            type = lib.types.port;
            default = 49152;
            description = "Lowest UDP relay port (SNIKKET_TWEAK_TURNSERVER_MIN_PORT).";
          };
          maxPort = lib.mkOption {
            type = lib.types.port;
            default = 65535;
            description = "Highest UDP relay port (SNIKKET_TWEAK_TURNSERVER_MAX_PORT). A call uses up to 4.";
          };
        };
        portal.port = lib.mkOption {
          type = lib.types.port;
          default = 5765;
          description = "Loopback port of the web portal (SNIKKET_TWEAK_PORTAL_INTERNAL_HTTP_PORT).";
        };
        extraConfig = lib.mkOption {
          type = lib.types.lines;
          default = "";
          description = ''
            Extra global Prosody config (in place of /snikket/prosody/*.cfg.lua).
            Must not contain `$`: the config goes through envsubst.
          '';
        };
      };

      config = {
        services = {
          # hoseki's instance. Other values keep Snikket's defaults.
          snikket = {
            domain = lib.mkDefault "chat.dragonslibrary.xyz";
            turn = {
              # 848 ports is about 200 concurrent calls, plenty for a family server,
              # and keeps the open range small.
              minPort = lib.mkDefault 49152;
              maxPort = lib.mkDefault 49999;
            };
          };

          prosody = {
            enable = true;
            package = pkgs.local.prosody-snikket;
            extraPluginPaths = [ "${pkgs.local.snikket-server}/lib/prosody/modules" ];

            # Snikket's module set replaces nixpkgs' defaults entirely.
            modules = lib.mapAttrs (_: _: false) options.services.prosody.modules;
            extraModules = globalModules;
            # Both components are written out below (Snikket needs settings the
            # muc and httpFileShare options can't express), so the XEP-0423
            # assertion can't see them.
            xmppComplianceSuite = false;

            allowRegistration = true;
            s2sSecureAuth = true;
            httpInterfaces = [
              "127.0.0.1"
              "::1"
            ];
            httpPorts = [ prosodyPort ];
            httpsPorts = [ ];
            ssl = {
              cert = "${certDir}/fullchain.pem";
              key = "${certDir}/key.pem";
            };

            virtualHosts.snikket = {
              inherit domain;
              enabled = true;
              extraConfig = ''
                contact_uri = "https://${domain}/"
                http_files_dir = "${pkgs.emptyDirectory}"
                http_paths = {
                  files = "/";
                  landing_page = "/";
                  invites_page = "/invite";
                  invites_register = "/register";
                }
                modules_enabled = { "restrict_federation" }
              '';
            };

            extraConfig = ''
              network_backend = "epoll"
              admin_shell_prompt = "prosody [${domain}]> "

              max_resources = ${toString cfg.maxClientsPerUser}

              registration_watchers = {}

              contact_info = {
                ${lib.optionalString (cfg.abuseEmail != null) ''abuse = { "mailto:${cfg.abuseEmail}" };''}
                ${lib.optionalString (
                  cfg.securityEmail != null
                ) ''security = { "mailto:${cfg.securityEmail}" };''}
              }

              http_max_content_size = 1024 * 1024
              c2s_direct_tls_ports = { 5223 }
              tls_profile = "modern"
              tls_profile_version = "5.7"
              proxy65_ports = { 5000 }

              registration_invite_only = true
              password_policy = { length = 10; }
              enforce_client_ids = false
              allow_contact_invites = false
              deny_user_invites_by_roles = { "prosody:restricted" }
              custom_roles = { { name = "prosody:restricted"; priority = 15 } }

              invites_page = "https://${domain}/invite/{invite.token}/"
              invites_page_supports = { "account", "contact", "account-and-contact", "password-reset" }
              invites_bootstrap_ttl = ${toString (days 28)}
              invites_bootstrap_recovery = false

              groups_muc_host = "groups.${domain}"

              -- Password grant for the portal itself; authorization codes for the
              -- login links mod_snikket_portal_login hands to apps.
              allowed_oauth2_grant_types = { "password", "authorization_code" }
              allowed_oauth2_response_types = { "code" }
              oauth2_require_code_challenge = false
              oauth2_access_token_ttl = 86400
              oauth2_registration_key = "''${SNIKKET_OAUTH2_REGISTRATION_KEY}"

              add_permissions = {
                ["prosody:registered"] = { "xmpp:federate" };
              }

              archive_expires_after = "${toString cfg.retentionDays}d"
              send_legacy_offline_messages_to_mam_clients = true
              registration_delete_grace_period = "${toString cfg.retentionDays} days"

              authorization = "internal"
              disable_sasl_mechanisms = { "PLAIN", "OAUTHBEARER" }
              storage = "internal"
              statistics = "internal"
              statistics_interval = 60
              use_dnssec = false
              use_dane = false

              group_default_name = "${cfg.siteName}"
              site_name = "${cfg.siteName}"
              site_logo = "${pkgs.local.snikket-server}/share/snikket/logo.png"

              software_name = "Snikket"
              update_notify_version_url = "https://snikket.org/updates/{branch}/{version}"
              update_notify_support_url = "https://snikket.org/notices/{branch}/"
              update_notify_message_url = "https://snikket.org/notices/{branch}/{message}"
              ${lib.optionalString cfg.updateCheck ''
                update_check_dns = "_{branch}.update.snikket.net"
                update_check_interval = 21613
              ''}

              http_default_host = "${domain}"
              http_host = "${domain}"
              http_external_url = "https://${domain}/"

              ${lib.optionalString cfg.turn.enable ''
                turn_external_host = "${domain}"
                turn_external_secret = "''${SNIKKET_TURN_SECRET}"
                turn_external_tcp = true
                turn_external_tls_port = 5349
              ''}

              isolate_except_domains = { "push.snikket.net", "push-ios.snikket.net" }

              ${cfg.extraConfig}

              Component "groups.${domain}" "muc"
                modules_enabled = ${luaList mucModules}
                restrict_room_creation = "local"
                muc_local_only = { "general@groups.${domain}" }
                muc_room_default_allow_member_invites = true
                muc_room_default_persistent = true
                muc_room_default_public = false
                muc_offline_delivery_default = true
                muc_registration_include_form = true

              Component "share.${domain}" "http_file_share"
                http_host = "share.${domain}"
                http_external_url = "https://share.${domain}/"
                -- 100 MB plus a 16-byte GCM tag, so encrypted uploads fit too.
                http_file_share_size_limit = ${toString (100 * 1024 * 1024 + 16)}
                http_file_share_expires_after = ${toString (days cfg.retentionDays)}
                ${lib.optionalString (cfg.uploads.dailyLimitPerUserGB != null) ''
                  http_file_share_daily_quota = ${toString (gib cfg.uploads.dailyLimitPerUserGB)}
                ''}
                ${lib.optionalString (cfg.uploads.storageLimitGB != null) ''
                  http_file_share_global_quota = ${toString (gib cfg.uploads.storageLimitGB)}
                ''}
                http_paths = { file_share = "/upload" }
                modules_disabled = { "s2s" }
            '';
          };

          coturn = lib.mkIf cfg.turn.enable {
            enable = true;
            realm = domain;
            use-auth-secret = true;
            static-auth-secret-file = "/run/credentials/coturn.service/turn-secret";
            listening-port = 3478;
            tls-listening-port = 5349;
            alt-listening-port = 0;
            alt-tls-listening-port = 0;
            min-port = cfg.turn.minPort;
            max-port = cfg.turn.maxPort;
            cert = "/run/credentials/coturn.service/cert.pem";
            pkey = "/run/credentials/coturn.service/key.pem";
            no-cli = true;
            no-dtls = true;
            no-tcp-relay = true;
            extraConfig = ''
              no-multicast-peers
              userdb=:memory:
              # Keep relayed traffic off this host's own services and private networks.
              denied-peer-ip=0.0.0.0-0.255.255.255
              denied-peer-ip=10.0.0.0-10.255.255.255
              denied-peer-ip=100.64.0.0-100.127.255.255
              denied-peer-ip=127.0.0.0-127.255.255.255
              denied-peer-ip=169.254.0.0-169.254.255.255
              denied-peer-ip=172.16.0.0-172.31.255.255
              denied-peer-ip=192.168.0.0-192.168.255.255
              denied-peer-ip=::1
              denied-peer-ip=fc00::-fdff:ffff:ffff:ffff:ffff:ffff:ffff:ffff
              denied-peer-ip=fe80::-febf:ffff:ffff:ffff:ffff:ffff:ffff:ffff
            '';
          };

          # snikket-web-proxy's nginx routes. Traefik's wildcard cert doesn't cover
          # share.<domain> or groups.<domain>, so these routers get their own.
          traefik.dynamicConfigOptions.http =
            let
              tls = {
                certResolver = "le";
                domains = [
                  {
                    main = domain;
                    sans = [ "*.${domain}" ];
                  }
                ];
              };
            in
            {
              services = {
                snikket-portal.loadBalancer.servers = [
                  { url = "http://127.0.0.1:${toString cfg.portal.port}"; }
                ];
                snikket-prosody.loadBalancer.servers = [
                  { url = "http://127.0.0.1:${toString prosodyPort}"; }
                ];
              };
              middlewares.snikket-to-main.redirectRegex = {
                regex = ".*";
                replacement = "https://${domain}/";
                permanent = true;
              };
              # Explicit priorities: Traefik otherwise ranks by rule length, which
              # would put the subdomain redirect above share's upload route.
              routers = {
                # Everything on the main domain that isn't Prosody's is the portal.
                snikket-portal = {
                  entryPoints = [ "websecure" ];
                  service = "snikket-portal";
                  rule = "Host(`${domain}`)";
                  priority = 10;
                  inherit tls;
                };
                snikket-prosody = {
                  entryPoints = [ "websecure" ];
                  service = "snikket-prosody";
                  rule = "Host(`${domain}`) && (${
                    lib.concatStringsSep " || " [
                      "PathPrefix(`/admin_api`)"
                      "PathPrefix(`/invites_api`)"
                      "PathPrefix(`/invites_bootstrap`)"
                      "PathPrefix(`/upload`)"
                      "PathPrefix(`/http-bind`)"
                      "PathPrefix(`/xmpp-websocket`)"
                      "Path(`/.well-known/host-meta`)"
                      "Path(`/.well-known/host-meta.json`)"
                    ]
                  })";
                  priority = 20;
                  inherit tls;
                };
                snikket-share = {
                  entryPoints = [ "websecure" ];
                  service = "snikket-prosody";
                  rule = "Host(`share.${domain}`) && PathPrefix(`/upload/`)";
                  priority = 20;
                  inherit tls;
                };
                snikket-subdomains = {
                  entryPoints = [ "websecure" ];
                  service = "snikket-portal";
                  rule = "Host(`share.${domain}`) || Host(`groups.${domain}`)";
                  middlewares = [ "snikket-to-main" ];
                  priority = 10;
                  inherit tls;
                };
              };
            };

        };

        assertions = [
          {
            assertion = !(lib.hasInfix "$" cfg.extraConfig);
            message = "services.snikket.extraConfig must not contain `$`: Prosody's config goes through envsubst.";
          }
          {
            assertion = cfg.turn.minPort <= cfg.turn.maxPort;
            message = "services.snikket.turn.minPort must not be above maxPort.";
          }
        ];

        secrets = lib.mapAttrs' (name: file: lib.nameValuePair "snikket-${name}" { rekeyFile = file; }) (
          lib.filterAttrs (name: _: inAgenix name) internalSecrets
        );

        environment.systemPackages = [ createInvite ];

        systemd.services = {
          # Generates whichever internal keys aren't in agenix, once.
          snikket-secrets = {
            description = "Generate Snikket's internal keys";
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              StateDirectory = "snikket";
              StateDirectoryMode = "0700";
              UMask = "0077";
            };
            path = [ pkgs.openssl ];
            script = lib.concatMapStrings (name: ''
              [ -s ${stateDir}/${name} ] || openssl rand -hex 32 > ${stateDir}/${name}
            '') generated;
          };

          prosody = {
            requires = [ "snikket-secrets.service" ];
            wants = [ "acme-${domain}.service" ];
            after = [
              "snikket-secrets.service"
              "acme-${domain}.service"
            ];
            # Runs before nixpkgs' envsubst step, in the same script.
            preStart = lib.mkBefore ''
              SNIKKET_OAUTH2_REGISTRATION_KEY=$(< "$CREDENTIALS_DIRECTORY/oauth2-registration-key")
              export SNIKKET_OAUTH2_REGISTRATION_KEY
              ${lib.optionalString cfg.turn.enable ''
                SNIKKET_TURN_SECRET=$(< "$CREDENTIALS_DIRECTORY/turn-secret")
                export SNIKKET_TURN_SECRET
              ''}
            '';
            serviceConfig = {
              LoadCredential = [
                (credential "oauth2-registration-key")
              ]
              ++ lib.optional cfg.turn.enable (credential "turn-secret");
              # The substituted config in /run/prosody holds those secrets.
              RuntimeDirectoryMode = "0750";
            };
          };

          coturn = lib.mkIf cfg.turn.enable {
            requires = [ "snikket-secrets.service" ];
            wants = [ "acme-${domain}.service" ];
            after = [
              "snikket-secrets.service"
              "acme-${domain}.service"
            ];
            serviceConfig.LoadCredential = [
              (credential "turn-secret")
              "cert.pem:${certDir}/fullchain.pem"
              "key.pem:${certDir}/key.pem"
            ];
          };

          snikket-web-portal = {
            description = "Snikket web portal";
            wantedBy = [ "multi-user.target" ];
            requires = [ "snikket-secrets.service" ];
            after = [
              "network.target"
              "prosody.service"
              "snikket-secrets.service"
            ];
            environment = {
              SNIKKET_WEB_DOMAIN = domain;
              SNIKKET_WEB_SITE_NAME = cfg.siteName;
              SNIKKET_WEB_PROSODY_ENDPOINT = "http://127.0.0.1:${toString prosodyPort}/";
              SNIKKET_WEB_PYENV = "${portalEnv}";
            }
            // lib.optionalAttrs (cfg.abuseEmail != null) { SNIKKET_WEB_ABUSE_EMAIL = cfg.abuseEmail; }
            // lib.optionalAttrs (cfg.securityEmail != null) {
              SNIKKET_WEB_SECURITY_EMAIL = cfg.securityEmail;
            };
            serviceConfig = {
              ExecStart = lib.escapeShellArgs [
                (lib.getExe pkgs.local.snikket-web-portal)
                "--bind"
                "127.0.0.1:${toString cfg.portal.port}"
                "--access-logfile"
                "-"
                "--error-logfile"
                "-"
              ];
              LoadCredential = [ "secret-key:${secretPath "portal-secret-key"}" ];
              Restart = "on-failure";
              DynamicUser = true;
              CapabilityBoundingSet = "";
              LockPersonality = true;
              NoNewPrivileges = true;
              PrivateDevices = true;
              PrivateTmp = true;
              ProtectClock = true;
              ProtectControlGroups = true;
              ProtectHome = true;
              ProtectHostname = true;
              ProtectKernelLogs = true;
              ProtectKernelModules = true;
              ProtectKernelTunables = true;
              ProtectSystem = "strict";
              RestrictAddressFamilies = [
                "AF_INET"
                "AF_INET6"
                "AF_UNIX"
              ];
              RestrictNamespaces = true;
              RestrictRealtime = true;
              SystemCallArchitectures = "native";
            };
          };

        };

        security.acme = {
          acceptTerms = true;
          # One certificate for Prosody and coturn, by DNS-01 with the same
          # Cloudflare token and account email as Traefik.
          certs.${domain} = {
            extraDomainNames = [
              "groups.${domain}"
              "share.${domain}"
            ];
            dnsProvider = "cloudflare";
            dnsResolver = "1.1.1.1:53";
            environmentFile = config.secrets."cfTraefik.env".path;
            email = config.services.traefik.staticConfigOptions.certificatesResolvers.le.acme.email;
            group = config.services.prosody.group;
            reloadServices = [ "prosody" ] ++ lib.optional cfg.turn.enable "coturn";
          };
        };

        networking.firewall = {
          allowedTCPPorts = [
            5222 # client connections
            5269 # federation, and push notifications from Snikket's push servers
            5000 # file transfer proxy
          ]
          ++ lib.optionals cfg.turn.enable [
            3478 # STUN/TURN
            5349 # TURN over TLS
          ];
          allowedUDPPorts = lib.optional cfg.turn.enable 3478;
          allowedUDPPortRanges = lib.optional cfg.turn.enable {
            from = cfg.turn.minPort;
            to = cfg.turn.maxPort;
          };
        };

      };
    };
}
