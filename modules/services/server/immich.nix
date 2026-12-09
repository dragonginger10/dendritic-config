{
  # Immich: self-hosted Google Photos replacement at photos.dragonslibrary.xyz.
  # Uses the upstream NixOS module (`services.immich`), which brings its own local
  # PostgreSQL (with VectorChord) and Redis over unix sockets, so no secrets are needed.
  # The first account created in the web UI becomes the admin: do it right after deploy.
  flake.modules.nixos.immich =
    { config, lib, ... }:
    let
      domain = "photos.dragonslibrary.xyz";
      cfg = config.services.immich;
    in
    {
      services.immich = {
        enable = true;
        host = "127.0.0.1";
        port = 2283;
        # Originals, thumbnails, transcodes and Immich's own nightly DB dumps (backups/)
        # all live here. Override per host to point at a mounted block-storage volume.
        mediaLocation = lib.mkDefault "/var/lib/immich";
        # Face recognition and smart search. Off by default: it needs ~1-2 GB RAM while
        # models are loaded, too much for hoseki's 4 GB next to Paperless and Grist.
        # Set to true on a bigger host.
        machine-learning.enable = lib.mkDefault false;
        # `settings` stays null on purpose: server settings (external domain
        # https://${domain}, storage template, OAuth, ...) are managed in the admin UI.
        # Setting it here would lock the UI's settings page.
      };

      services.traefik = {
        # Traefik's default 60s read timeout cuts off large video uploads.
        staticConfigOptions.entryPoints.websecure.transport.respondingTimeouts.readTimeout = "600s";

        dynamicConfigOptions.http = {
          services.immich.loadBalancer.servers = [
            { url = "http://${cfg.host}:${toString cfg.port}"; }
          ];
          routers.immich = {
            entryPoints = [ "websecure" ];
            service = "immich";
            rule = "Host(`${domain}`)";
          };
        };
      };
    };
}
