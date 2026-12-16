let
  domain = "auth.dragonslibrary.xyz";
  port = 9091;
in
{
  # Authelia: single sign-on at auth.dragonslibrary.xyz, on the upstream NixOS module.
  # Apps sign in through it with OpenID Connect; each app registers its own client
  # (e.g. services/server/forgejo/authelia.nix). Apps with no OpenID Connect support can sit
  # behind Traefik forward-auth instead: add the `authelia` middleware to their router and
  # their own access_control rules (e.g. services/server/changedetection). Never for apps whose
  # git, API or token clients can't pass a browser sign-in, like Forgejo.
  #
  # Off until `users.age` exists beside this file, so hosts build before the secrets are
  # made. Setup (hosts/hoseki/README.md step 9), in the devshell with the YubiKey:
  #   agenix edit modules/services/server/authelia/users.age   # the users file, see below
  #   agenix generate && agenix rekey -a                       # the random keys
  #
  # No mail on hoseki: one-time codes (needed to register a YubiKey or authenticator app)
  # are written to /var/lib/authelia-main/notification.txt instead.
  flake.modules.nixos.authelia =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      instance = "main";
      user = "authelia-${instance}";
      stateDir = "/var/lib/${user}";
      secret = rekeyFile: generator: {
        inherit rekeyFile generator;
        owner = user;
        group = user;
        mode = "0400";
      };
    in
    {
      # Other services (e.g. Forgejo) read these to register as OpenID Connect clients.
      options.preferences.authelia = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = builtins.pathExists ./users.age;
          defaultText = lib.literalExpression "builtins.pathExists ./users.age";
          description = "Whether Authelia runs. On once its users file exists.";
        };
        url = lib.mkOption {
          type = lib.types.str;
          default = "https://${domain}";
          readOnly = true;
          description = "Authelia's public URL, the OpenID Connect issuer.";
        };
      };

      config = lib.mkIf config.preferences.authelia.enable {
        # For apps' client secrets: the PBKDF2 digest Authelia keeps of the plain secret in
        # the generator's one dependency. Use as
        #   generator = { dependencies = [ config.secrets.<app>-oidc-secret ]; script = "authelia-digest"; };
        # Fails instead of writing an empty digest, which Authelia refuses at startup.
        age.generators.authelia-digest =
          {
            pkgs,
            lib,
            decrypt,
            deps,
            ...
          }:
          let
            dep = lib.head deps;
          in
          ''
            pw=$(${decrypt} ${lib.escapeShellArg dep.file})
            if [ -z "$pw" ]; then
              echo ${lib.escapeShellArg "authelia-digest: ${dep.file} decrypted to nothing"} >&2
              exit 1
            fi
            ${pkgs.authelia}/bin/authelia crypto hash generate pbkdf2 --variant sha512 --password "$pw" \
              | ${pkgs.gnused}/bin/sed -n 's/^Digest: //p' | ${pkgs.gnugrep}/bin/grep .
          '';

        secrets = {
          # The users database, YAML. The password is an argon2 hash from
          # `nix run nixpkgs#authelia -- crypto hash generate argon2`:
          #   users:
          #     <username>:
          #       displayname: "<name>"
          #       password: "$argon2id$v=19$..."
          #       email: <email>
          #       groups: [admins]
          authelia-users = secret ./users.age null;

          # Random keys, made by `agenix generate`.
          authelia-jwt = secret ./jwt.age { script = "alnum"; };
          authelia-session = secret ./session.age { script = "alnum"; };
          authelia-storage = secret ./storage.age { script = "alnum"; };
          authelia-oidc-hmac = secret ./oidc-hmac.age { script = "alnum"; };
          # RSA key that signs OpenID Connect tokens.
          authelia-oidc-key = secret ./oidc-key.age {
            script =
              { pkgs, ... }:
              "${pkgs.openssl}/bin/openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 2>/dev/null";
          };
        };

        services.authelia.instances.${instance} = {
          enable = true;
          secrets = with config.secrets; {
            jwtSecretFile = authelia-jwt.path;
            sessionSecretFile = authelia-session.path;
            storageEncryptionKeyFile = authelia-storage.path;
            oidcHmacSecretFile = authelia-oidc-hmac.path;
            oidcIssuerPrivateKeyFile = authelia-oidc-key.path;
          };

          settings = {
            theme = "auto";
            default_2fa_method = "webauthn";
            server.address = "tcp://127.0.0.1:${toString port}/";
            log.level = "info";

            authentication_backend = {
              file.path = config.secrets.authelia-users.path;
              # The users file is read-only (agenix) and there is no mail: change a password
              # with a new hash in users.age.
              password_reset.disable = true;
              password_change.disable = true;
            };

            # OpenID Connect clients set their own policy. Forward-auth apps add their own
            # rules, ending in a deny for their domain, so this default only covers the rest.
            access_control.default_policy = "two_factor";

            session.cookies = [
              {
                domain = "dragonslibrary.xyz";
                authelia_url = "https://${domain}";
              }
            ];

            # SQLite in the state dir, which the backup module picks up.
            storage.local.path = "${stateDir}/db.sqlite3";
            notifier.filesystem.filename = "${stateDir}/notification.txt";

            totp.issuer = "dragonslibrary.xyz";
            webauthn.display_name = "The Dragon's Library";

            # identity_providers.oidc.clients: each app adds its own (see the header).
          };
        };

        # `authelia` CLI for recovery, e.g. removing a lost YubiKey (README step 9).
        environment.systemPackages = [ pkgs.authelia ];

        services.traefik.dynamicConfigOptions.http = {
          # Forward-auth for apps without OpenID Connect: Traefik asks Authelia about each
          # request, and Authelia answers from access_control.rules.
          middlewares.authelia.forwardAuth = {
            address = "http://127.0.0.1:${toString port}/api/authz/forward-auth";
            trustForwardHeader = true;
            authResponseHeaders = [
              "Remote-User"
              "Remote-Groups"
              "Remote-Email"
              "Remote-Name"
            ];
          };
          services.authelia.loadBalancer.servers = [ { url = "http://127.0.0.1:${toString port}"; } ];
          routers.authelia = {
            entryPoints = [ "websecure" ];
            service = "authelia";
            rule = "Host(`${domain}`)";
          };
        };
      };
    };
}
