{
  # Gramps Web's side of Authelia (services/server/authelia): "Sign in with Authelia" on
  # Gramps Web's login page, over OpenID Connect. Only active on hosts that run Authelia too.
  #
  # Roles come from Authelia groups on every login, so they're managed in Authelia's users
  # file, not in Gramps (a role changed in Gramps' UI is reset at the next login):
  #   admins          → Admin   (everything, incl. users and server settings)
  #   family-editors  → Editor  (add, edit and delete people, events, media)
  #   family          → Member  (read the tree, private records hidden)
  # Anyone in none of these gets a disabled account. The first login makes the account.
  # Local login stays on as the fallback (accounts from `sudo gramps-web user add`).
  flake.modules.nixos.gramps-web =
    { config, lib, ... }:
    let
      owner = "authelia-main";
      baseUrl = "https://tree.dragonslibrary.xyz";
    in
    lib.mkIf (config.preferences.authelia.enable or false) {
      secrets = {
        # Client secret, plain. Gramps Web sends it to Authelia; made by `agenix generate`.
        gramps-web-oidc-secret = {
          rekeyFile = ./oidc-secret.age;
          mode = "0400";
          generator.script = "alnum";
        };
        # The same secret as a PBKDF2 digest, which is all Authelia keeps.
        gramps-web-oidc-digest = {
          rekeyFile = ./oidc-digest.age;
          inherit owner;
          group = owner;
          mode = "0400";
          generator = {
            dependencies = [ config.secrets.gramps-web-oidc-secret ];
            script = "authelia-digest";
          };
        };
      };

      services.authelia.instances.main.settings.identity_providers.oidc.clients = [
        {
          client_id = "gramps-web";
          client_name = "Gramps Web";
          client_secret = ''{{ secret "${config.secrets.gramps-web-oidc-digest.path}" }}'';
          public = false;
          authorization_policy = "two_factor";
          require_pkce = true;
          pkce_challenge_method = "S256";
          # "custom" is Gramps Web's name for a provider that isn't one of its built-ins.
          redirect_uris = [ "${baseUrl}/api/oidc/callback/custom" ];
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

      systemd.services.gramps-web = {
        environment = {
          GRAMPSWEB_OIDC_ENABLED = "true";
          GRAMPSWEB_OIDC_NAME = "Authelia";
          GRAMPSWEB_OIDC_ISSUER = config.preferences.authelia.url;
          GRAMPSWEB_OIDC_CLIENT_ID = "gramps-web";
          GRAMPSWEB_OIDC_SCOPES = "openid email profile groups";
          GRAMPSWEB_OIDC_PKCE = "true";
          GRAMPSWEB_OIDC_ROLE_CLAIM = "groups";
          GRAMPSWEB_OIDC_GROUP_ADMIN = "admins";
          GRAMPSWEB_OIDC_GROUP_EDITOR = "family-editors";
          GRAMPSWEB_OIDC_GROUP_MEMBER = "family";
        };
        # Read into GRAMPSWEB_OIDC_CLIENT_SECRET by the start script in gramps-web.nix.
        serviceConfig.LoadCredential = [
          "oidc-secret:${config.secrets.gramps-web-oidc-secret.path}"
        ];
      };
    };
}
