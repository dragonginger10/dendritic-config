# hoseki

Linode VPS (us-central) running Traefik, Immich, Snikket, Forgejo and fail2ban behind `*.dragonslibrary.xyz`. Infra is terranix/OpenTofu; the OS is this flake.

| File | What it is |
|------|-----------|
| `hoseki.nix` | NixOS host: feature imports, agenix host key, SSH keys |
| `hardware.nix` | Linode disk/serial/GRUB layout |
| `linode.nix` | VM, disks, boot config, Cloudflare DNS (`nix run .#hoseki`) |
| `storage.nix` | Backup bucket + restic key, separate state (`nix run .#hoseki-storage`) |

## Prerequisites

- A workstation (phos/wsl/wonderland) importing the `secrets` module, so
  `/run/agenix/linode` and `/run/agenix/cloudapi` exist. The tofu wrappers read them.
- The YubiKey (master identity for `agenix edit` / `agenix rekey`).
- `nix develop` (or direnv) for `agenix` and `just`.
- The NixOS base image `private/40106193` in the Linode account.

## First deploy

All commands run from the repo root.

1. **Storage (once ever).** The bucket has `prevent_destroy` and its own state, so it lives on when the VM is rebuilt.
   ```sh
   nix run .#hoseki-storage
   (cd hoseki-storage && tofu output -raw restic_access_key; echo; tofu output -raw restic_secret_key)
   ```
2. **Backup secrets.** Write the keys from step 1 into `resticEnv`, and a new repo password into
   `resticPass`. Store a copy of that password **somewhere off the server**.
   ```sh
   agenix edit modules/services/server/backup/resticEnv.age   # AWS_ACCESS_KEY_ID=… / AWS_SECRET_ACCESS_KEY=…
   agenix edit modules/services/server/backup/resticPass.age
   ```
   Other secrets you need: `traefik/cfTraefik.age`.
3. **VM + DNS.**
   ```sh
   nix run .#hoseki            # creates the Linode, disks, boot config, A + wildcard CNAME
   dig +short dragonslibrary.xyz   # → the VM's IP
   ```
4. **Host key.** Secrets are decrypted with `cinnabar`'s `~/.ssh/id_ed25519` on the VM. If its
   pubkey differs from `age.rekey.hostPubkey` in `hoseki.nix`, update that value and rekey:
   ```sh
   ssh cinnabar@<ip> cat ~/.ssh/id_ed25519.pub
   agenix rekey && git add .secrets/hoseki
   ```
5. **Deploy.** Builds on the VM and switches.
   ```sh
   just deploy hoseki cinnabar <ip>
   just activate hoseki cinnabar <ip>   # only if the old image's systemd makes `deploy` fail
   ```
6. **Verify.**
   ```sh
   ssh cinnabar@<ip>
   systemctl --failed
   journalctl -u traefik | grep -i acme           # wildcard cert issued
   sudo systemctl start restic-backups-hoseki      # first backup: initialises the repo
   sudo restic-hoseki snapshots
   ```
   Then open `photos.dragonslibrary.xyz` and create the admin account.
   In Immich, set Administration → Settings → Server → External domain to `https://photos.dragonslibrary.xyz`.
7. **Snikket** (`chat.dragonslibrary.xyz`). Needs the `*.chat` CNAME from step 3.
   ```sh
   systemctl status prosody coturn snikket-web-portal
   journalctl -u acme-order-renew-chat.dragonslibrary.xyz   # cert for chat, groups.chat, share.chat
   sudo snikket-create-invite --admin                        # first admin account
   ```
   Open the invite link on a phone with the Snikket app installed. Calls need the TURN ports
   in the Snikket module open; check them with a call between two phones on mobile data.
8. **Forgejo** (`git.dragonslibrary.xyz`). Sign-ups are off, so create your account from the CLI.
   ```sh
   systemctl status forgejo
   sudo -u forgejo env GITEA_WORK_DIR=/var/lib/forgejo forgejo admin user create \
     --admin --username <name> --email <email> --random-password
   ssh -T -p 2222 git@git.dragonslibrary.xyz   # after adding your key in the web UI
   ```
   Git over SSH uses Forgejo's own SSH server on port 2222, not the system sshd on 22.
9. **Authelia** (`auth.dragonslibrary.xyz`, single sign-on). The module stays off until
   `users.age` exists, so make the secrets first, in the devshell with the YubiKey:
   ```sh
   nix run nixpkgs#authelia -- crypto hash generate argon2   # asks for your new password, prints a hash
   agenix edit modules/services/server/authelia/users.age
   agenix generate     # random keys, and Forgejo's client secret + its digest
   agenix rekey -a && git add modules/services .secrets/hoseki
   ```
   `users.age` holds (the hash from the first command):
   ```yaml
   users:
     <username>:
       displayname: "<name>"
       password: "$argon2id$v=19$..."
       email: <email>
       groups: [admins]
   ```
   Deploy, open `https://auth.dragonslibrary.xyz`, sign in and register the YubiKey, then an
   authenticator app as a backup. There is no mail: read the one-time code Authelia asks for with
   ```sh
   sudo cat /var/lib/authelia-main/notification.txt
   systemctl status authelia-main   # if the page doesn't load
   ```
   Lost the YubiKey and the app: clear both, then sign in with the password and register again.
   ```sh
   db="--sqlite.path /var/lib/authelia-main/db.sqlite3 --encryption-key $(sudo cat /run/agenix/authelia-storage)"
   sudo -u authelia-main authelia storage user webauthn delete <username> --all $db
   sudo -u authelia-main authelia storage user totp delete <username> $db
   ```
   Forgotten password: new hash in `users.age`, rekey, deploy.
11. **Miniflux** (`rss.dragonslibrary.xyz`, RSS reader). Make its secrets (the fallback admin
    login, and the client secret for Authelia), rekey, deploy:
    ```sh
    agenix generate && agenix rekey -a && git add modules/services .secrets/hoseki
    ```
    Open `https://rss.dragonslibrary.xyz` and press "Sign in with Authelia". The first time makes
    your Miniflux account, an admin because you're in Authelia's `admins` group. The local `admin`
    account is the fallback for when Authelia is down; its password is in
    `agenix view` → `modules/services/server/miniflux/admin.age`.
    Phone apps: in Miniflux, Settings → API Keys (Miniflux API, e.g. for most Android apps) or
    Settings → Integrations → Fever / Google Reader, then use that key or password in the app.

   Forgejo adds "Sign in with Authelia" on its own (`systemctl status forgejo-authelia`). The first
   time, Forgejo asks for your existing username and password to link the accounts.
10. **Immich sign-in through Authelia.** Immich's OAuth settings live in its admin UI, so this
    part is by hand. Make Immich's client secret, rekey, deploy:
    ```sh
    agenix generate && agenix rekey -a && git add modules/services .secrets/hoseki
    sudo cat /run/agenix/immich-oidc-secret   # on hoseki after deploying; or `agenix view` locally
    ```
    Then in Immich, Administration → Settings → Authentication Settings → OAuth:
    - Issuer URL `https://auth.dragonslibrary.xyz`, Client ID `immich`, Client Secret from above
    - Scope `openid profile email`, Token Endpoint Auth Method `client_secret_basic`
    - Button Text `Login with Authelia`, Auto Register off
    Then link your account: sign in with your Immich password, open Account Settings → OAuth and
    press "Link to OAuth". Keep the password login on as the fallback.

12. **changedetection.io** (`changes.dragonslibrary.xyz`, website change alerts). No secrets. It's
    only published while Authelia runs, and only for Authelia's `admins` group. Deploy, open the
    site and sign in through Authelia. Leave changedetection.io's own password (Settings →
    General) off: Authelia already guards the site.
    - Alerts in Snikket: make an account for the alerts, then point changedetection.io at it.
      ```sh
      sudo snikket-create-invite   # open the link, sign up as `alerts` with a long random password
      ```
      In changedetection.io, Settings → Notifications, add
      `xmpps://alerts:<password>@chat.dragonslibrary.xyz/<you>@chat.dragonslibrary.xyz`
      and press "Send test notification". In the Snikket app, add `alerts@chat.dragonslibrary.xyz`
      as a contact so its messages land in a normal chat.
    - RSS: the feed icon on the watch list gives a `/rss?token=…` URL; it works in Miniflux.
    - API: Settings → API shows the key. `/api/` and `/rss` skip Authelia and check their own key.

13. **Gramps Web** (`tree.dragonslibrary.xyz`, family tree). Make its secrets (session key and
    the client secret for Authelia), rekey, deploy:
    ```sh
    agenix generate && agenix rekey -a && git add modules/services .secrets/hoseki
    ```
    Roles come from Authelia groups at every login: `admins` → Admin, `family-editors` → Editor,
    `family` → Member (reads the tree, private records hidden). Anyone in none of them gets a
    disabled account. Add relatives to Authelia's users file (`agenix edit
    modules/services/server/authelia/users.age`) with one of those groups, then redeploy.
    Open the site and press "Authelia"; the first login makes your account. The tree "Family
    Tree" is made on first start: import a GEDCOM or Gramps XML from the Import page.
    - Desktop sync from phos: make a local account, since the addon can't sign in through
      Authelia: `sudo gramps-web user add <name> '<password>' --role 4` on hoseki. In Gramps on
      phos, install "Gramps Web Sync" from the addon manager, then Tools → Family Tree
      Processing → Gramps Web Sync with `https://tree.dragonslibrary.xyz` and that account.
    - Gramps MCP on phos (Claude Code reads the tree, read-only): pick a password and save it
      with `agenix edit modules/features/gramps/gramps-mcp.age` (plaintext: the password
      alone), then `agenix rekey -a`, `git add`, and switch phos. Make the matching Member
      account on hoseki: `ssh hoseki sudo gramps-web user add claude-mcp "$(cat
      /run/agenix/gramps-mcp)" --role 1`. Check with `/mcp` in Claude Code.

## Day-to-day

- Config change: `just deploy hoseki cinnabar <ip>`
- Infra change: `nix run .#hoseki.plan`, then `nix run .#hoseki`
- Rebuild the VM from scratch: `nix run .#hoseki.destroy`, then steps 3–6. The storage stays.

## TODO

- [ ] **Drop the hardcoded `root_pass`** in `linode.nix`. Generate it with a `random_password`
      resource or pass in `authorized_keys`, since Lish console login uses it.
- [ ] **Make the base image reproducible.** `private/40106193` is a manual upload. Build it from
      this flake (`system.build.images.linode`) and add an upload step.
- [ ] **Decrypt secrets with the SSH host key.** Point `age.identityPaths` at
      `/etc/ssh/ssh_host_ed25519_key` instead of a user key baked into the image.
- [ ] **Back up the tofu state.** `./hoseki` and `./hoseki-storage` exist on one machine only
      (gitignored). Move them to an S3 backend in the backup bucket, or copy them somewhere safe.
- [ ] **Add a tofu `output` for the VM IP** so steps 3–5 don't need `dig`.
- [ ] **Add a Linode Cloud Firewall** as a second layer under the NixOS firewall: 22/80/443, Forgejo's 2222, plus
      Snikket's ports (`networking.firewall` in `services/server/snikket/snikket.nix`).
- [ ] **Alert on failure.** Add `OnFailure=` (ntfy/email) for `restic-backups-hoseki` and failed units.
- [ ] **Rehearse a restore.** Run a test restore of Immich and Snikket from restic.
- [ ] **Configure fail2ban.** Right now it runs only the default sshd jail. Add a Traefik
      auth/404 jail, or keep the defaults on purpose.
- [ ] **Decide on updates.** Choose between `system.autoUpgrade` and a scheduled `just up` + deploy routine.
- [ ] **Clean up `server-tools`.** `lazydocker` has no Docker on this host.
