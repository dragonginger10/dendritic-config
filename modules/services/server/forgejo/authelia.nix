{
  # Forgejo's side of Authelia (services/server/authelia): registers Forgejo as an
  # OpenID Connect client. Only active on hosts that run Authelia too.
  #
  # This only makes Authelia accept Forgejo; Forgejo's login page is unchanged until
  # Authelia is added there as a login source.
  flake.modules.nixos.forgejo =
    { config, lib, ... }:
    let
      owner = "authelia-main";
      # The redirect path ends in the login source's name in Forgejo: "authelia".
      redirect = "${config.services.forgejo.settings.server.ROOT_URL}user/oauth2/authelia/callback";
    in
    lib.mkIf (config.preferences.authelia.enable or false) {
      secrets = {
        # Client secret, plain. Forgejo sends it to Authelia; made by `agenix generate`.
        forgejo-oidc-secret = {
          rekeyFile = ./oidc-secret.age;
          generator.script = "alnum";
        };
        # The same secret as a PBKDF2 digest, which is all Authelia keeps.
        forgejo-oidc-digest = {
          rekeyFile = ./oidc-digest.age;
          inherit owner;
          group = owner;
          mode = "0400";
          generator = {
            dependencies = [ config.secrets.forgejo-oidc-secret ];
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
          client_id = "forgejo";
          client_name = "Forgejo";
          # Authelia fills this in from the file when it starts (its "template" config filter).
          client_secret = ''{{ secret "${config.secrets.forgejo-oidc-digest.path}" }}'';
          public = false;
          authorization_policy = "two_factor";
          require_pkce = true;
          pkce_challenge_method = "S256";
          redirect_uris = [ redirect ];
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
    };
}
