let
  domain = "sheets.dragonslibrary.xyz";
  port = 8484;
in
{
  # Grist: spreadsheet-database at sheets.dragonslibrary.xyz, on the upstream NixOS module.
  # Documents' Python formulas run in a gVisor sandbox.
  #
  # Sign-in is through Authelia (authelia.nix beside this file), so the module is off on
  # hosts without it: with no login system configured, Grist signs every visitor in as the
  # admin. The site is not behind Traefik forward-auth, so API keys keep working.
  #
  # State is SQLite files under /var/lib/private/grist-core; the backup module stops Grist
  # while restic copies them.
  flake.modules.nixos.grist =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # Node 25 removed SlowBuffer, which Grist's jsonwebtoken dependency still uses, so
      # Grist crashes at startup on nixpkgs' default Node. Keep it on 24 LTS until Grist
      # runs on the default, then drop this, `package`, `path` and `ExecStart` below.
      nodejs = pkgs.nodejs_24;
    in
    lib.mkIf (config.preferences.authelia.enable or false) {
      # An env file with GRIST_SESSION_SECRET, made by `agenix generate`.
      secrets.grist-session = {
        rekeyFile = ./session.age;
        mode = "0400";
        generator.script =
          { pkgs, ... }:
          ''
            echo "GRIST_SESSION_SECRET=$(${pkgs.openssl}/bin/openssl rand -hex 32)"
          '';
      };

      services.grist = {
        enable = true;
        # Yarn runs install scripts with its own Node, and native modules must match ours.
        package = pkgs.grist-core.override {
          inherit nodejs;
          yarn = pkgs.yarn.override { inherit nodejs; };
          node-gyp = pkgs.node-gyp.override { inherit nodejs; };
        };
        environmentFiles = [ config.secrets.grist-session.path ];
        environment = {
          PORT = toString port;
          APP_HOME_URL = "https://${domain}";
          # The instance admin. Must be the email on JP's account in Authelia's users file.
          GRIST_DEFAULT_EMAIL = "dragonginger10@gmail.com";
          # One team site that only the admin creates things in. Others see just what is
          # shared with them.
          GRIST_SINGLE_ORG = "library";
          GRIST_ORG_CREATION_ANYONE = "false";
          GRIST_PERSONAL_ORGS = "false";
          GRIST_FORCE_LOGIN = "true";
          GRIST_ANON_PLAYGROUND = "false";
          # A new install otherwise waits for a setup key from the logs before serving.
          GRIST_IN_SERVICE = "true";
          GRIST_TELEMETRY_LEVEL = "off";
        };
      };

      systemd.services.grist-core = {
        path = lib.mkBefore [ nodejs ];
        serviceConfig = {
          # The upstream module hardcodes pkgs.nodejs here.
          ExecStart = lib.mkForce "${lib.getExe nodejs} ${config.services.grist.package}/grist-core/_build/stubs/app/server/server.js";
          # Grist exits when it can't reach its login provider; don't hammer it.
          RestartSec = 10;
          MemoryMax = "1G";
        };
      };

      services.traefik.dynamicConfigOptions.http = {
        services.grist.loadBalancer.servers = [ { url = "http://127.0.0.1:${toString port}"; } ];
        routers.grist = {
          entryPoints = [ "websecure" ];
          service = "grist";
          rule = "Host(`${domain}`)";
        };
      };
    };
}
