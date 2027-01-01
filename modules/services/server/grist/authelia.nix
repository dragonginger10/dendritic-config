{
  # Grist's side of Authelia (services/server/authelia): signing in to Grist goes through
  # Authelia over OpenID Connect. Only active on hosts that run Authelia too.
  #
  # Only members of Authelia's `admins` group can sign in. To let someone else in, add
  # their group to the authorization policy below, then share a document with their email.
  flake.modules.nixos.grist =
    { config, lib, ... }:
    let
      owner = "authelia-main";
      baseUrl = "https://sheets.dragonslibrary.xyz";
    in
    lib.mkIf (config.preferences.authelia.enable or false) {
      secrets = {
        # Client secret, plain; made by `agenix generate`.
        grist-oidc-secret = {
          rekeyFile = ./oidc-secret.age;
          mode = "0400";
          generator.script = "alnum";
        };
        # The same secret as the env file Grist reads it from.
        grist-oidc-env = {
          rekeyFile = ./oidc-env.age;
          mode = "0400";
          generator = {
            dependencies = [ config.secrets.grist-oidc-secret ];
            script =
              {
                lib,
                decrypt,
                deps,
                ...
              }:
              ''
                pw=$(${decrypt} ${lib.escapeShellArg (lib.head deps).file})
                [ -n "$pw" ] || { echo "grist-oidc-env: client secret decrypted to nothing" >&2; exit 1; }
                echo "GRIST_OIDC_IDP_CLIENT_SECRET=$pw"
              '';
          };
        };
        # The same secret as a PBKDF2 digest, which is all Authelia keeps.
        grist-oidc-digest = {
          rekeyFile = ./oidc-digest.age;
          inherit owner;
          group = owner;
          mode = "0400";
          generator = {
            dependencies = [ config.secrets.grist-oidc-secret ];
            script = "authelia-digest";
          };
        };
      };

      services.authelia.instances.main.settings.identity_providers.oidc = {
        authorization_policies.grist = {
          default_policy = "deny";
          rules = [
            {
              policy = "two_factor";
              subject = "group:admins";
            }
          ];
        };
        clients = [
          {
            client_id = "grist";
            client_name = "Grist";
            client_secret = ''{{ secret "${config.secrets.grist-oidc-digest.path}" }}'';
            public = false;
            authorization_policy = "grist";
            require_pkce = true;
            pkce_challenge_method = "S256";
            redirect_uris = [ "${baseUrl}/oauth2/callback" ];
            scopes = [
              "openid"
              "email"
              "profile"
            ];
            response_types = [ "code" ];
            grant_types = [ "authorization_code" ];
            access_token_signed_response_alg = "none";
            userinfo_signed_response_alg = "none";
            token_endpoint_auth_method = "client_secret_basic";
          }
        ];
      };

      services.grist = {
        environmentFiles = [ config.secrets.grist-oidc-env.path ];
        environment = {
          GRIST_OIDC_IDP_ISSUER = config.preferences.authelia.url;
          GRIST_OIDC_IDP_CLIENT_ID = "grist";
          # Authelia has no logout endpoint for apps to call.
          GRIST_OIDC_IDP_SKIP_END_SESSION_ENDPOINT = "true";
        };
      };

      # Grist reads Authelia's discovery document at startup.
      systemd.services.grist-core = {
        wants = [ "authelia-main.service" ];
        after = [ "authelia-main.service" ];
      };
    };
}
