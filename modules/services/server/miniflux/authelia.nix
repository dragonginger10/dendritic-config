{
  # Miniflux's side of Authelia (services/server/authelia): "Sign in with Authelia" on
  # Miniflux's login page, over OpenID Connect. Only active on hosts that run Authelia too.
  #
  # The first Authelia login makes a Miniflux account with the same username. Members of
  # Authelia's `admins` group are Miniflux admins, checked on every login. An existing
  # local account links instead from Settings → Authentication → "Link my Authelia account".
  # The API, Fever and Google Reader endpoints never go through Authelia.
  flake.modules.nixos.miniflux =
    { config, lib, ... }:
    let
      owner = "authelia-main";
      # Same as BASE_URL in miniflux.nix. Reading it from services.miniflux.config here
      # recurses, since this file sets that option too.
      baseUrl = "https://rss.dragonslibrary.xyz/";
      # Miniflux runs as a DynamicUser, so it gets the client secret through LoadCredential.
      credential = "oidc-secret";
    in
    lib.mkIf (config.preferences.authelia.enable or false) {
      secrets = {
        # Client secret, plain. Miniflux sends it to Authelia; made by `agenix generate`.
        miniflux-oidc-secret = {
          rekeyFile = ./oidc-secret.age;
          mode = "0400";
          generator.script = "alnum";
        };
        # The same secret as a PBKDF2 digest, which is all Authelia keeps.
        miniflux-oidc-digest = {
          rekeyFile = ./oidc-digest.age;
          inherit owner;
          group = owner;
          mode = "0400";
          generator = {
            dependencies = [ config.secrets.miniflux-oidc-secret ];
            script =
              {
                pkgs,
                lib,
                decrypt,
                deps,
                ...
              }:
              ''
                ${pkgs.authelia}/bin/authelia crypto hash generate pbkdf2 --variant sha512 \
                  --password "$(${decrypt} ${lib.escapeShellArg (lib.head deps).file})" \
                  | ${pkgs.gnused}/bin/sed -n 's/^Digest: //p'
              '';
          };
        };
      };

      services.authelia.instances.main.settings.identity_providers.oidc.clients = [
        {
          client_id = "miniflux";
          client_name = "Miniflux";
          # Authelia fills this in from the file when it starts (its "template" config filter).
          client_secret = ''{{ secret "${config.secrets.miniflux-oidc-digest.path}" }}'';
          public = false;
          authorization_policy = "two_factor";
          require_pkce = true;
          pkce_challenge_method = "S256";
          redirect_uris = [ "${baseUrl}oauth2/oidc/callback" ];
          scopes = [
            "openid"
            "email"
            "profile"
            "groups"
          ];
          response_types = [ "code" ];
          grant_types = [ "authorization_code" ];
          access_token_signed_response_alg = "none";
          userinfo_signed_response_alg = "none";
          token_endpoint_auth_method = "client_secret_basic";
        }
      ];

      services.miniflux.config = {
        OAUTH2_PROVIDER = "oidc";
        OAUTH2_OIDC_PROVIDER_NAME = "Authelia";
        OAUTH2_OIDC_DISCOVERY_ENDPOINT = config.preferences.authelia.url;
        OAUTH2_CLIENT_ID = "miniflux";
        OAUTH2_CLIENT_SECRET_FILE = "/run/credentials/miniflux.service/${credential}";
        OAUTH2_REDIRECT_URL = "${baseUrl}oauth2/oidc/callback";
        OAUTH2_USER_CREATION = 1;
        OAUTH2_ADDITIONAL_SCOPES = "groups";
        OAUTH2_GROUP_CLAIM = "groups";
        OAUTH2_ADMIN_GROUP = "admins";
      };

      # Miniflux reads Authelia's discovery document on each sign-in, not at startup, so it
      # needs no ordering against Authelia.
      systemd.services.miniflux.serviceConfig.LoadCredential = [
        "${credential}:${config.secrets.miniflux-oidc-secret.path}"
      ];
    };
}
