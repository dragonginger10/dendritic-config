let
  domain = "git.dragonslibrary.xyz";
  sshPort = 2222;
in
{
  # Forgejo: self-hosted git forge at git.dragonslibrary.xyz, on the upstream NixOS module.
  # Web UI goes through Traefik. Git over SSH uses Forgejo's own built-in SSH server on
  # port 2222, so the system sshd on 22 (admin logins) is untouched:
  #   git clone git@git.dragonslibrary.xyz:<user>/<repo>.git        # with homeManager.forgejo
  #   git clone ssh://git@git.dragonslibrary.xyz:2222/<user>/<repo>.git   # without it
  # Database is the local PostgreSQL (shared with Immich) over its unix socket, so no
  # secrets are needed. Sign-ups are off: create the admin with the command in
  # hosts/hoseki/README.md after the first deploy.
  # The landing page for signed-out visitors ("The Dragon's Library") is in landing/:
  # home.tmpl replaces Forgejo's own, and its CSS, script and fonts are served from
  # /assets/landing/. Both are linked into the custom dir from the Nix store.
  flake.modules.nixos.forgejo =
    { config, pkgs, ... }:
    let
      cfg = config.services.forgejo;
      srv = cfg.settings.server;

      homeTemplate = ./landing/home.tmpl;
      landingAssets = pkgs.runCommand "forgejo-landing-assets" { } ''
        mkdir -p $out/fonts
        cp ${./landing/landing.css} $out/landing.css
        cp ${./landing/landing.js} $out/landing.js
        cp ${pkgs.fraunces}/share/fonts/truetype/Fraunces72pt-Regular.ttf $out/fonts/Fraunces-Regular.ttf
        cp ${pkgs.fraunces}/share/fonts/truetype/Fraunces72pt-SemiBold.ttf $out/fonts/Fraunces-SemiBold.ttf
      '';
    in
    {
      services.forgejo = {
        enable = true;
        # Default package (forgejo-lts): the long-term-support line, for a server that
        # isn't updated often. Switch to pkgs.forgejo for the latest release.

        database.type = "postgres";
        lfs.enable = true;

        # Nightly `forgejo dump` (repos, LFS, attachments, SQL dump of the database) that the
        # backup module's restic job picks up at 03:00. Plain tar so restic can deduplicate
        # it between nights. Restic keeps the history, so only the latest dumps stay on disk.
        dump = {
          enable = true;
          interval = "02:30";
          type = "tar";
          age = "2d";
        };

        settings = {
          server = {
            DOMAIN = domain;
            ROOT_URL = "https://${domain}/";
            HTTP_ADDR = "127.0.0.1";
            HTTP_PORT = 3000;

            # Built-in SSH server instead of sharing the system sshd.
            START_SSH_SERVER = true;
            SSH_DOMAIN = domain;
            SSH_PORT = sshPort;
            SSH_LISTEN_PORT = sshPort;
            # Clone URLs say git@ instead of the service user (forgejo@).
            BUILTIN_SSH_SERVER_USER = "git";
          };

          service.DISABLE_REGISTRATION = true;
          session.COOKIE_SECURE = true;

          # Forgejo Actions on, but no runner on hoseki (4 GB RAM). Workflows wait in
          # the queue until a runner is registered somewhere else.
          actions.ENABLED = true;
          packages.ENABLED = false;

          # No mail: password resets and notifications don't send.
          mailer.ENABLED = false;
        };
      };

      # Landing page: link the template and assets from the store into the custom dir.
      # Forgejo caches templates, so restart it when either changes.
      systemd.tmpfiles.rules = [
        "d '${cfg.customDir}/templates' 0750 ${cfg.user} ${cfg.group} - -"
        "d '${cfg.customDir}/public' 0750 ${cfg.user} ${cfg.group} - -"
        "d '${cfg.customDir}/public/assets' 0750 ${cfg.user} ${cfg.group} - -"
        "L+ '${cfg.customDir}/templates/home.tmpl' - - - - ${homeTemplate}"
        "L+ '${cfg.customDir}/public/assets/landing' - - - - ${landingAssets}"
      ];
      systemd.services.forgejo.restartTriggers = [
        homeTemplate
        landingAssets
      ];

      # The `forgejo` CLI, for `forgejo admin ...` (run it as the forgejo user).
      environment.systemPackages = [ cfg.package ];

      networking.firewall.allowedTCPPorts = [ sshPort ];

      services.traefik.dynamicConfigOptions.http = {
        services.forgejo.loadBalancer.servers = [
          { url = "http://${srv.HTTP_ADDR}:${toString srv.HTTP_PORT}"; }
        ];
        routers.forgejo = {
          entryPoints = [ "websecure" ];
          service = "forgejo";
          rule = "Host(`${domain}`)";
        };
      };
    };

  # Client side: an ~/.ssh/config entry so git can reach Forgejo's SSH server on its own
  # port and as the git user, without :2222 in every remote URL. Also makes this instance
  # the default host for `fj` (forgejo-cli, from homeManager.developer) outside a repo
  # clone; inside one, fj uses the remote's host. The token stays out of the repo: log in
  # once per machine with `fj auth add-token` (stored in ~/.local/share/forgejo-cli/keys.json).
  flake.modules.homeManager.forgejo = {
    home.sessionVariables.FJ_FALLBACK_HOST = "https://${domain}";
    programs.ssh = {
      enable = true;
      settings.${domain} = {
        Port = sshPort;
        User = "git";
      };
    };
  };
}
