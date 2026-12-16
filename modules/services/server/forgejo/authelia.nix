{
  # Forgejo's side of Authelia (services/server/authelia): "Sign in with Authelia" on
  # Forgejo's login page, over OpenID Connect. Only active on hosts that run Authelia too.
  #
  # The local password login stays on as the fallback. Nobody gets a new account from
  # Authelia: on first use, Forgejo asks for an existing account's username and password
  # and links the two (ACCOUNT_LINKING = login, sign-ups off).
  # Git over SSH, HTTPS tokens and the API never go through Authelia.
  flake.modules.nixos.forgejo =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.forgejo;
      owner = "authelia-main";
      # Forgejo's CLI fetches this when the login source is saved, so Authelia must be up.
      discover = "${config.preferences.authelia.url}/.well-known/openid-configuration";
      # The redirect path ends in the login source's name in Forgejo: "authelia".
      redirect = "${config.services.forgejo.settings.server.ROOT_URL}user/oauth2/authelia/callback";
    in
    lib.mkIf (config.preferences.authelia.enable or false) {
      secrets = {
        # Client secret, plain. Forgejo sends it to Authelia; made by `agenix generate`.
        forgejo-oidc-secret = {
          rekeyFile = ./oidc-secret.age;
          owner = cfg.user;
          inherit (cfg) group;
          mode = "0400";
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

      services.forgejo.settings.oauth2_client = {
        # First Authelia login: link to an existing account with its password.
        ACCOUNT_LINKING = "login";
        ENABLE_AUTO_REGISTRATION = false;
      };

      # Forgejo keeps login sources in its database, not app.ini, so this job writes the
      # "authelia" source with Forgejo's CLI: added the first time, updated after that.
      # Retries until Authelia answers, since saving the source fetches its discovery URL.
      systemd.services.forgejo-authelia = {
        description = "Forgejo: Authelia login source";
        after = [
          "forgejo.service"
          "authelia-main.service"
          "traefik.service"
        ];
        requires = [ "forgejo.service" ];
        wantedBy = [ "multi-user.target" ];
        path = [
          cfg.package
          pkgs.gawk
        ];
        environment = removeAttrs config.systemd.services.forgejo.environment [ "PATH" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = cfg.user;
          Group = cfg.group;
          # The same secrets as Forgejo itself, which its CLI needs to read the config.
          inherit (config.systemd.services.forgejo.serviceConfig) LoadCredential;
          Restart = "on-failure";
          RestartSec = "30s";
        };
        unitConfig.StartLimitIntervalSec = 0;
        # --skip-local-2fa: Authelia already asked for the YubiKey or app code.
        script = ''
          id=$(forgejo admin auth list | awk -F'\t' '$2 == "authelia" { print $1 }')
          args=(
            --name authelia
            --provider openidConnect
            --key forgejo
            --secret "$(cat ${config.secrets.forgejo-oidc-secret.path})"
            --auto-discover-url ${discover}
            --scopes email --scopes profile --scopes groups
            --skip-local-2fa
          )
          if [ -n "$id" ]; then
            forgejo admin auth update-oauth --id "$id" "''${args[@]}"
          else
            forgejo admin auth add-oauth "''${args[@]}"
          fi
        '';
      };
    };
}
