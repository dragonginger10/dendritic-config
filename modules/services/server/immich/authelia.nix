{
  # Immich's side of Authelia (services/server/authelia): registers Immich as an OpenID
  # Connect client. Only active on hosts that run Authelia too.
  #
  # Immich's own OAuth settings live in its admin UI (services.immich.settings is null on
  # purpose), so the Immich half is set by hand once: hosts/hoseki/README.md step 10.
  # Existing accounts are linked from Immich's account settings ("Link to OAuth"), which
  # is what the /user-settings redirect is for.
  flake.modules.nixos.immich =
    { config, lib, ... }:
    let
      owner = "authelia-main";
      url = "https://photos.dragonslibrary.xyz";
    in
    lib.mkIf (config.preferences.authelia.enable or false) {
      secrets = {
        # Client secret, plain. Pasted once into Immich's OAuth settings; read it with
        # `agenix view`. Never deployed: Immich keeps its own copy in its database.
        immich-oidc-secret = {
          rekeyFile = ./oidc-secret.age;
          intermediary = true;
          generator.script = "alnum";
        };
        # The same secret as a PBKDF2 digest, which is all Authelia keeps.
        immich-oidc-digest = {
          rekeyFile = ./oidc-digest.age;
          inherit owner;
          group = owner;
          mode = "0400";
          generator = {
            dependencies = [ config.secrets.immich-oidc-secret ];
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
          client_id = "immich";
          client_name = "Immich";
          client_secret = ''{{ secret "${config.secrets.immich-oidc-digest.path}" }}'';
          public = false;
          authorization_policy = "two_factor";
          require_pkce = true;
          pkce_challenge_method = "S256";
          redirect_uris = [
            "${url}/auth/login"
            "${url}/user-settings"
            # The Immich phone app.
            "app.immich:///oauth-callback"
          ];
          scopes = [
            "openid"
            "profile"
            "email"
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
