{ inputs, ... }:
let
  # The knot's admin and owner: the DID of your account on the PDS below. A DID is public,
  # so it belongs here, not in agenix. The knot stays off while this is null, because the
  # account can only be made once the PDS runs (hosts/hoseki/README.md step 15).
  adminDid = "did:plc:oup3a3rxfskseykb3kmudo27"; # "did:plc:..."

  zone = "dragonslibrary.xyz";
  knotDomain = "knot.${zone}";
  knotPort = 5555;
  # 22 is the system sshd and 2222 is Forgejo.
  knotSshPort = 2223;

  pdsDomain = "pds.${zone}";
  pdsPort = 8085;
  pdsDir = "/var/lib/pds";
  pdsDumpDir = "/var/backup/pds";
in
{
  # Tangled (tangled.org): git hosting on atproto. Two services, plus the client's SSH config:
  #
  #   PDS   pds.dragonslibrary.xyz: holds your atproto account, the identity you sign in to
  #         tangled.org with. Bluesky's reference server, from nixpkgs. Accounts need an
  #         invite, and handles are <name>.dragonslibrary.xyz.
  #   knot  knot.dragonslibrary.xyz: holds the git repos. Tangled's Rust server ("knot-rs"),
  #         on upstream's own NixOS module. Web and API go through Traefik; git over SSH
  #         uses the knot's built-in server on port 2223. Only the admin can make repos.
  #
  # The web UI stays tangled.org: it reads from the knot, nothing of it is hosted here. The
  # knot's own front page is homepage/index.html ("The Dragon's Library", the wilder sibling of
  # Forgejo's landing page), which shows the knot's public repos as books on a shelf.
  #
  # Each part is off until its secret exists beside this file (env files, made in README
  # step 15), and the knot also needs `adminDid` above:
  #   pds.age   PDS_JWT_SECRET=<hex>
  #             PDS_ADMIN_PASSWORD=<hex>
  #             PDS_PLC_ROTATION_KEY_K256_PRIVATE_KEY_HEX=<hex>   # controls the accounts' DIDs
  #   knot.age  KNOT_MASTER_KEY=<base64>   # without it the knot's signing keys are unreadable
  #
  # Backup: the knot's state, the PDS's blobs and a nightly SQLite-safe copy of the rest of
  # the PDS (02:55), all in the restic backup (services/server/backup).

  # Source only (flake = false): its flake would add a dozen inputs to the lock. Pinned to a
  # release. To move to another one, change ref and rev, then `just flake` and `nix flake lock`.
  flake-file.inputs.tangled = {
    url = "git+https://tangled.org/tangled.org/core?ref=refs/tags/v1.20.2&rev=cb737fdd78d9c4efd7d284495df643d204840fe9&shallow=1";
    flake = false;
  };

  perSystem =
    { pkgs, ... }:
    {
      packages = {
        # Upstream's crate2nix build, with our rustc instead of their fenix toolchain. It only
        # fetches the crates the knot itself uses, not the whole workspace's.
        tangled-knot =
          (pkgs.callPackage "${inputs.tangled}/nix/cargo-nix.nix" {
            inherit (pkgs) rustc cargo;
          }).workspaceMembers.knot-server.build.overrideAttrs
            (old: {
              meta = (old.meta or { }) // {
                description = "Tangled's git server (knot)";
                homepage = "https://tangled.org";
                mainProgram = "knot-server";
              };
            });

        # The knot serves a single file, so the fonts (Latin only) go inside the page.
        tangled-homepage =
          pkgs.runCommand "tangled-homepage.html"
            {
              nativeBuildInputs = [
                (pkgs.python3.withPackages (p: [
                  p.fonttools
                  p.brotli
                ]))
              ];
            }
            ''
              font() {
                pyftsubset "${pkgs.fraunces}/share/fonts/truetype/Fraunces$1.ttf" \
                  --unicodes=U+20-7E,U+A0-FF,U+2013,U+2014,U+2018-201D,U+2026 \
                  --flavor=woff2 --output-file=font.woff2
                base64 -w0 font.woff2
              }
              substitute ${./homepage/index.html} $out \
                --replace-fail @FONT_BLACK@ "$(font 144ptSoft-Black)" \
                --replace-fail @FONT_SEMIBOLD@ "$(font 9pt-SemiBold)" \
                --replace-fail @FONT_REGULAR@ "$(font 9pt-Regular)"
            '';

        # `nix run .#tangled-secrets`, once, from the repo root in the devshell: random keys
        # into the two .age files. `agenix generate` can't make them, because it only sees
        # secrets that are declared, and these are declared only once the files exist.
        tangled-secrets = pkgs.writeShellApplication {
          name = "tangled-secrets";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.openssl
          ];
          text = ''
            dir=modules/services/server/tangled
            [ -d "$dir" ] || { echo "Run this from the repo root." >&2; exit 1; }
            for name in pds knot; do
              [ ! -e "$dir/$name.age" ] || { echo "$dir/$name.age already exists." >&2; exit 1; }
            done

            umask 077
            tmp=$(mktemp -d)
            trap 'rm -rf "$tmp"' EXIT

            # The key itself is the 32 bytes after a fixed 7-byte DER header.
            openssl ecparam -name secp256k1 -genkey -noout -outform DER |
              tail -c +8 | head -c 32 > "$tmp/rotation"
            {
              echo "PDS_JWT_SECRET=$(openssl rand -hex 32)"
              echo "PDS_ADMIN_PASSWORD=$(openssl rand -hex 32)"
              echo "PDS_PLC_ROTATION_KEY_K256_PRIVATE_KEY_HEX=$(od -An -v -tx1 "$tmp/rotation" | tr -d ' \n')"
            } > "$tmp/pds"
            echo "KNOT_MASTER_KEY=$(openssl rand -base64 32)" > "$tmp/knot"

            for name in pds knot; do
              agenix edit --input "$tmp/$name" "$dir/$name.age"
            done
          '';
        };
      };
    };

  flake.modules.nixos.tangled =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      pdsEnabled = builtins.pathExists ./pds.age;
      knotEnabled = adminDid != null && builtins.pathExists ./knot.age;
    in
    {
      imports = [ "${inputs.tangled}/nix/modules/knot-rs.nix" ];

      config = lib.mkMerge [
        (lib.mkIf pdsEnabled {
          # Read by systemd as root (EnvironmentFile), so root-owned is fine.
          secrets.tangled-pds.rekeyFile = ./pds.age;

          services.bluesky-pds = {
            enable = true;
            # `sudo pdsadmin account create`, for accounts and invites.
            pdsadmin.enable = true;
            environmentFiles = [ config.secrets.tangled-pds.path ];
            settings = {
              PDS_HOSTNAME = pdsDomain;
              PDS_PORT = pdsPort;
              # <name>.dragonslibrary.xyz rather than <name>.pds.dragonslibrary.xyz, which the
              # wildcard DNS record and certificate don't cover.
              PDS_SERVICE_HANDLE_DOMAINS = ".${zone}";
              # Who to tell about new records: the main relay, and Tangled's own index.
              PDS_CRAWLERS = "https://bsky.network,https://index.tangled.network";
            };
          };

          systemd.services = {
            bluesky-pds.serviceConfig.MemoryMax = "1G";

            # The PDS keeps one SQLite database per account plus a few shared ones. Copy them
            # safely, with the per-account signing keys beside them, for the 03:00 restic run.
            pds-dump = {
              description = "Copy the PDS databases for the backup";
              startAt = "02:55";
              path = [ pkgs.sqlite ];
              serviceConfig = {
                Type = "oneshot";
                UMask = "0077";
              };
              script = ''
                new=${pdsDumpDir}.new
                rm -rf "$new"
                mkdir -p "$new"
                cd ${pdsDir}
                # blocks/ (uploaded blobs) goes into restic as it is; did_cache is only a cache.
                find . -path ./blocks -prune -o -type f \
                  ! -name 'did_cache.sqlite*' ! -name '*-wal' ! -name '*-shm' -print0 |
                  while IFS= read -r -d "" file; do
                    mkdir -p "$new/$(dirname "$file")"
                    case "$file" in
                      *.sqlite) sqlite3 "$file" ".timeout 10000" ".backup '$new/$file'" ;;
                      *) cp -p "$file" "$new/$file" ;;
                    esac
                  done
                rm -rf ${pdsDumpDir}
                mv "$new" ${pdsDumpDir}
              '';
            };
          };

          services.traefik.dynamicConfigOptions.http = {
            services.pds.loadBalancer.servers = [ { url = "http://127.0.0.1:${toString pdsPort}"; } ];
            routers = {
              pds = {
                entryPoints = [ "websecure" ];
                service = "pds";
                rule = "Host(`${pdsDomain}`)";
              };
              # Proves that a handle belongs to its account. Lowest priority, so the
              # subdomains of other services keep going to those services.
              pds-handles = {
                entryPoints = [ "websecure" ];
                service = "pds";
                rule = "HostRegexp(`^[a-z0-9-]+\\.${lib.escapeRegex zone}$`) && Path(`/.well-known/atproto-did`)";
                priority = 1;
              };
            };
          };
        })

        (lib.mkIf knotEnabled {
          secrets.tangled-knot.rekeyFile = ./knot.age;

          services.tangled.knot-rs = {
            enable = true;
            package = pkgs.local.tangled-knot;
            environmentFile = config.secrets.tangled-knot.path;
            # Opens only the SSH port: HTTP listens on loopback.
            openFirewall = true;
            settings = {
              server = {
                hostname = knotDomain;
                admins = [ adminDid ];
                listen_addr = "127.0.0.1:${toString knotPort}";
                ssh_listen_addr = "[::]:${toString knotSshPort}";
              };
              # Only the admin and members they add can make repos.
              acl.admission = "closed";
              # Same as GitHub and Forgejo. Upstream defaults to sha256, which can't take a
              # push of an existing sha1 repo. Only affects repos made after a change.
              git.object_format = "sha1";
              atproto.plc_directory = "https://plc.directory";
              # A one-time upgrade pull from Tangled's servers for knots older than October 2026.
              social.foster_url = "";
              # Shown publicly by the knot.
              contact.email = "admin@${zone}";
              homepage.path = "${pkgs.local.tangled-homepage}";
              # Traefik terminates TLS, so rate limits need the client address from it.
              tls.http3 = false;
              xrpc = {
                trusted_proxy_header = "x-forwarded-for";
                trusted_proxies = [
                  "127.0.0.1"
                  "::1"
                ];
              };
            };
          };

          systemd.services.knot-rs.serviceConfig.MemoryMax = "1G";

          services.traefik.dynamicConfigOptions.http = {
            services.knot.loadBalancer.servers = [ { url = "http://127.0.0.1:${toString knotPort}"; } ];
            routers = {
              knot = {
                entryPoints = [ "websecure" ];
                service = "knot";
                rule = "Host(`${knotDomain}`)";
              };
              knot-homepage = {
                entryPoints = [ "websecure" ];
                service = "knot";
                rule = "Host(`${knotDomain}`) && Path(`/`)";
                middlewares = [ "knot-homepage" ];
              };
            };
            # Every file in the Nix store is dated 1970, so browsers would keep an old homepage
            # for good: drop the date and have them ask each time.
            middlewares.knot-homepage.headers.customResponseHeaders = {
              Last-Modified = "";
              Cache-Control = "no-cache";
            };
          };
        })
      ];
    };

  # Client side: tangled.org shows clone URLs without a port (git@knot.dragonslibrary.xyz:...),
  # so point ssh at the knot's own port. Tangled wants a post-quantum key. ssh would try it
  # last, after the other keys, so offer only that one. Once per machine, make it and add
  # the .pub on tangled.org:
  #   ssh-keygen -t mldsa44-ed25519   # keep the default file name
  flake.modules.homeManager.tangled.programs.ssh = {
    enable = true;
    settings.${knotDomain} = {
      Port = knotSshPort;
      User = "git";
      IdentityFile = "~/.ssh/id_mldsa44_ed25519";
      IdentitiesOnly = true;
    };
  };
}
