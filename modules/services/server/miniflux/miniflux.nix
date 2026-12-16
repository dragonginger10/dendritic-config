let
  domain = "rss.dragonslibrary.xyz";
  port = 8081;
in
{
  # Miniflux: RSS reader at rss.dragonslibrary.xyz, on the upstream NixOS module.
  # Sign-in through Authelia is in authelia.nix beside this file. The site is never behind
  # Traefik forward-auth, so phone apps keep using Miniflux's API, Fever and Google Reader
  # endpoints with their own API keys or passwords (made per user in Miniflux's settings).
  #
  # Database: the shared local PostgreSQL over its unix socket. A nightly pg_dump
  # (/var/backup/postgresql, 01:15) goes into the restic backup.
  # Local login stays on as the fallback: the admin account below. Read its password with
  # `agenix view` (modules/services/server/miniflux/admin.age).
  flake.modules.nixos.miniflux =
    { config, ... }:
    {
      secrets.miniflux-admin = {
        rekeyFile = ./admin.age;
        # Read by systemd as root (EnvironmentFile), so root-owned is fine.
        mode = "0400";
        # Made by `agenix generate`: an env file with the fallback admin login.
        generator.script =
          { pkgs, ... }:
          ''
            echo "ADMIN_USERNAME=admin"
            echo "ADMIN_PASSWORD=$(${pkgs.openssl}/bin/openssl rand -base64 33 | tr -d '/+=\n')"
          '';
      };

      services = {
        miniflux = {
          enable = true;
          # Creates the admin on first start only; changing the secret later does nothing.
          adminCredentialsFile = config.secrets.miniflux-admin.path;
          config = {
            LISTEN_ADDR = "127.0.0.1:${toString port}";
            BASE_URL = "https://${domain}/";
            # Secure cookies, since Traefik terminates TLS.
            HTTPS = 1;
            # Trust Traefik's X-Forwarded-For for the client IP in logs.
            TRUSTED_REVERSE_PROXY_NETWORKS = "127.0.0.1/32,::1/128";
            # Polling and cleanup keep Miniflux's defaults: feeds every 60 minutes,
            # read entries removed after 60 days, unread after 180.
          };
        };

        postgresqlBackup = {
          enable = true;
          databases = [ "miniflux" ];
        };

        traefik.dynamicConfigOptions.http = {
          services.miniflux.loadBalancer.servers = [ { url = "http://127.0.0.1:${toString port}"; } ];
          routers.miniflux = {
            entryPoints = [ "websecure" ];
            service = "miniflux";
            rule = "Host(`${domain}`)";
          };
        };
      };
    };
}
