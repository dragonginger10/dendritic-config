let
  domain = "changes.dragonslibrary.xyz";
  port = 8082;
in
{
  # changedetection.io: watches web pages and notifies on changes, at changes.dragonslibrary.xyz,
  # on the upstream NixOS module. Plain HTTP fetcher only: the Chromium/Playwright fetcher runs
  # in a container and leaks memory, too much for hoseki's 4 GB.
  #
  # changedetection.io has no OpenID Connect sign-in, only one optional shared password, so the
  # site sits behind Authelia through Traefik forward-auth (the `authelia` middleware), allowed
  # for Authelia's `admins` group only. The site is only published while Authelia runs: without
  # it the app would be open to anyone.
  #
  # Two paths skip Authelia, since they check their own tokens and are called by other programs:
  #   /api/  the REST API, which needs the API key from Settings → API (x-api-key header)
  #   /rss   the RSS feeds, which need the token in their URL (e.g. for Miniflux)
  #
  # Alerts go to Snikket over XMPP from a normal account made with an invite (hosts/hoseki
  # README step 12); its Apprise URL, password included, is set in the web UI.
  #
  # State: JSON files and page snapshots in /var/lib/changedetection-io, in the restic backup.
  flake.modules.nixos.changedetection =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    lib.mkMerge [
      {
        services.changedetection-io = {
          enable = true;
          # Apprise's XMPP notifications (alerts in Snikket) need slixmpp, which nixpkgs leaves
          # out; without it `xmpps://` URLs are refused as unknown.
          package = pkgs.changedetection-io.overridePythonAttrs (old: {
            dependencies = old.dependencies ++ [ pkgs.python3Packages.slixmpp ];
          });
          listenAddress = "127.0.0.1";
          # Not the module's default 5000: Prosody's file-transfer proxy (Snikket) has it.
          inherit port;
          # Used for links in notifications and the RSS feeds.
          baseURL = "https://${domain}";
          # Trust Traefik's X-Forwarded-* headers.
          behindProxy = true;
        };
      }

      (lib.mkIf (config.preferences.authelia.enable or false) {
        services.authelia.instances.main.settings.access_control.rules = [
          {
            domain = [ domain ];
            policy = "bypass";
            resources = [
              "^/api/.*$"
              "^/rss([/?].*)?$"
            ];
          }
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
          services.changedetection.loadBalancer.servers = [
            { url = "http://127.0.0.1:${toString port}"; }
          ];
          routers.changedetection = {
            entryPoints = [ "websecure" ];
            service = "changedetection";
            rule = "Host(`${domain}`)";
            middlewares = [ "authelia" ];
          };
        };
      })
    ];
}
