---
name: dendritic-module
description: Create, extend or restructure flake-parts modules in this dendritic-config flake — new features under `modules/features/`, services under `modules/services/` (incl. homelab services with Traefik + agenix secrets), system pieces, hosts, users, niri binds/menus, flake inputs, unfree allow-lists and `perSystem.packages`. Use this whenever the user wants to add, enable, install, configure, set up or "turn on" a program, service, setting or app on one of their hosts or users (phos, wonderland, mini, wsl, hoseki; dragon, cinnabar), move config between system and home-manager, split a feature into files, add a new host or user, or asks where something should live in the config — even if they never say "module" or "dendritic". For packaging software that isn't in nixpkgs, use the nix-package skill first, then this one to wire it in.
---

# Writing dendritic modules for dendritic-config

Every `.nix` file under `modules/` is imported automatically by import-tree as its **own flake-parts module**. There is no import list. A file's job is to contribute to flake-level options — mostly `flake.modules.<class>.<name>` — and hosts/users then pick named modules out of `self.modules.<class>`.

The goal is a module that follows the house conventions so the feature lives in **one place**, hosts stay a plain list of feature names, and `nix flake check` plus a dry build pass.

## 0. Decide where it goes before writing

Answer these, in order:

1. **Does it already exist?** `grep -rn '<program>' modules/` — it may be one line away (an existing feature's `home.packages`, a `programs.<x>` block). Extending an existing feature beats a new file.
2. **Is the software in nixpkgs?** `nix search nixpkgs <name>`. If not, run the `nix-package` skill to create `packages/<name>.nix`, then come back and consume it as `pkgs.local.<name>`.
3. **Which class(es)?**
   - **System (`nixos`)**: services, daemons, drivers, udev, kernel, firewall, `programs.<x>.enable` that need system integration (steam, niri, nix-ld, gamemode), secrets, users/groups.
   - **Home-manager (`homeManager`)**: user apps and CLI tools, dotfiles, `programs.<x>.enable` (prefer this over `home.packages` whenever HM has a module for it).
   - **Wrapper (`wrapper.niri`)**: niri settings, keybinds, which-key menu entries.
   - **Flake level**: `flake-file.inputs.*`, `nixpkgs.allowedUnfreePackages`, `perSystem.packages.*`.
4. **Which directory?**

   | Kind | Path |
   |---|---|
   | Desktop/user-facing feature | `modules/features/<feature>/<feature>.nix` (or a new file inside an existing feature dir) |
   | Generic service (any host) | `modules/services/<name>.nix` |
   | Server/homelab service | `modules/services/server/<name>.nix`, or `…/<name>/<name>.nix` when it has secrets |
   | Core system piece | `modules/system/…` |
   | Flake plumbing | `modules/nix/…` |
   | Host | `modules/hosts/<host>/<host>.nix` (+ `hardware.nix`) |
   | User | `modules/users/<user>/<user>.nix` |

   Paths containing `/_` (e.g. `features/dev/_comfyui.nix`) are **skipped** by import-tree — use this for WIP, and remember it when a module "doesn't exist" at eval time.

5. **Module name.** The attribute name (`flake.modules.nixos.<name>`) is what hosts import, so pick it deliberately: short, lowercase, matching the file/feature. The *same name* may be used in several classes (`nixos.media` + `homeManager.media`) — that's the normal pairing. Check it isn't taken: `grep -rn 'modules\.\(nixos\|homeManager\)\.<name>\b' modules/`.

## 1. Templates (match these exactly in style)

The outer function only takes what it uses (`{ self, ... }`, `{ inputs, ... }`, or nothing at all). Inner modules are separate functions with their own `{ config, pkgs, lib, ... }`. Note: inside the outer flake-parts scope, `config` is the *flake* config — the NixOS/HM `config` only exists inside the inner function.

### HM-only feature (user apps / CLI tools)

```nix
{
  flake.modules.homeManager.<name> =
    { pkgs, ... }:
    {
      programs.<tool>.enable = true;
      home.packages = with pkgs; [
        foo
        local.bar      # from packages/
      ];
    };
}
```

Wire it in by adding `<name>` to a user's `homeManager.<user>.imports` (`modules/users/dragon/dragon.nix`) or to an aggregate like `homeManager.shell` (see `features/shell/import.nix`). HM-only features reach every host that user is on, plus standalone `just home`.

### System feature with user-side parts (most common for desktop features)

Reference: `modules/features/media/media.nix`, `modules/features/asryx/asryx.nix`.

```nix
{ self, ... }:
{
  flake.modules = {
    nixos.<name> =
      { config, pkgs, ... }:
      {
        # system bits: services, udev, programs.<x>.enable needing integration …
        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.<name>
        ];
      };

    homeManager.<name> =
      { pkgs, ... }:
      {
        home.packages = [ pkgs.<thing> ];
      };
  };
}
```

The host then imports only `<name>` from `self.modules.nixos`; the HM half follows automatically. Use this shape when the feature should be **per-host** (asryx is on phos only) even if it's purely user-side — the nixos half is the on/off switch.

### Feature split across several files

Every file contributes to the same option, and the module system merges them. Either have each file define its own named module and an aggregator file import them (`features/shell/import.nix` → `homeManager.shell.imports = [ nushell git tmux ]`), or have several files contribute directly to the same `flake.modules.<class>.<name>` (the niri dir does this for `wrapper.niri`). Prefer the aggregator when the pieces are independently useful.

### Feature with options

Options go inside the inner module, under `preferences.<feature>.*`; give defaults derived from `config`, never hardcoded paths. Reference: `features/gaming/steam.nix`.

```nix
flake.modules.nixos.<name> =
  { config, lib, ... }:
  {
    options.preferences.<name>.dir = lib.mkOption {
      type = lib.types.str;
      default = "${config.users.users.${config.preferences.user.name}.home}/<x>";
      description = "…";
    };
    config = { … };   # once `options` is present, everything else must be under `config`
  };
```

### Server service (owns its whole surface)

Reference: `modules/services/server/paperless/paperless.nix`, `…/grist/grist.nix`. One module declares the service, its secret, its Traefik router, its ports and any groups:

```nix
{
  flake.modules.nixos.<name> =
    { config, ... }:
    let
      domain = "<sub>.dragonslibrary.xyz";
      port = 1234;
    in
    {
      secrets.<name>Env.rekeyFile = ./<name>Env.age;   # `secrets` aliases `age.secrets`

      services.<name> = {
        enable = true;
        # bind to 127.0.0.1 where the module allows it; Traefik fronts it
        environmentFile = config.secrets.<name>Env.path;
      };

      services.traefik.dynamicConfigOptions.http = {
        services.<name>.loadBalancer.servers = [ { url = "http://127.0.0.1:${toString port}"; } ];
        routers.<name> = {
          entryPoints = [ "websecure" ];
          service = "<name>";
          rule = "Host(`${domain}`)";
        };
      };
    };
}
```

- If Traefik itself reads the secret, set `owner = "traefik"; group = "traefik"; mode = "0400";`.
- Comment above each secret what its plaintext looks like (`# GRIST_SESSION_SECRET=<…>`) — the `.age` file is opaque later.
- Only open firewall ports for things *not* behind Traefik, and do it in this module.
- Secrets need the host to import `agenix` (hoseki and the `dragon` user already pull it in) and a host `age.rekey.hostPubkey`.

**Creating the `.age` file** is the user's job, since it needs their YubiKey and the plaintext: tell them to run, in the devshell, `agenix edit modules/services/server/<name>/<secret>.age` then `agenix rekey -a`. Never write a secret's plaintext into the repo, and never invent a placeholder `.age` file.

### Flake input, unfree, and perSystem packages

These live in the feature file that needs them, at the **outer** level:

```nix
{ inputs, ... }:
{
  flake-file.inputs.<input> = {
    url = "github:<owner>/<repo>";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  nixpkgs.allowedUnfreePackages = [ "<pname>" ];   # lib.getName of the package

  perSystem =
    { inputs', ... }:
    {
      packages.<name> = inputs'.<input>.packages.default;   # → pkgs.local.<name>
    };

  flake.modules.nixos.<name> = { pkgs, ... }: { environment.systemPackages = [ pkgs.local.<name> ]; };
}
```

Reference: `features/desktop/zen.nix`. After adding/changing `flake-file.inputs`, run `just flake` to regenerate `flake.nix` (never edit `flake.nix` or `.pre-commit-config.yaml` by hand), then lock the new input (`nix flake lock`). Use an input's NixOS/HM module via `inputs.<input>.nixosModules.default` inside `imports`. Never use `self.packages.${system}` — always `pkgs.local.<name>`.

### Niri keybinds and menus

Any feature can add to the shared niri wrapper without touching the niri dir:

```nix
flake.modules.wrapper.niri.settings.binds."Mod+A".spawn = "asryx";
flake.modules.wrapper.niri.menus."Mod+d".b = { desc = "browser"; cmd = "zen"; };
```

Spawn **by command name**, not `${pkgs.foo}/bin/foo` — the wrapper is shared by all niri hosts, and a store path would pull the package onto hosts that don't import the feature. Menu letters are unique per menu (a clash is an eval error); check `grep -rn 'menus\."Mod+d"' modules/` first.

### Host

Copy `modules/hosts/phos/phos.nix`. Hosts contain only: `nixosHosts.<host>.enable = true;`, hardware import, networking, `age.rekey.hostPubkey`, `system.stateVersion`, and the feature `imports` list — **no package lists or service config**. If a host "needs" a package, it needs a feature. Options on `nixosHosts.<host>`: `system`, `stable` (build from nixpkgs-stable), `additionalModules`.

### User

Copy `modules/users/dragon/dragon.nix`: `homeConfigs.<u>.enable = true;` plus `flake.modules = lib.mkMerge [ (self.lib.user "<u>" <isAdmin>) { nixos.<u>… } { homeManager.<u> = { imports = …; home.stateVersion = "…"; }; } ]`.

## 2. Rules that are easy to get wrong

- **Never hardcode the username or home.** Use `config.preferences.user.name` and `config.users.users.<u>.home` (inside the inner module). The `generic.constants` module provides `preferences`; `base` imports it, and any other module may import `self.modules.generic.constants` (deduped by key).
- **No host names inside features.** If behavior differs per host, add an option or split the feature; the host chooses by importing.
- **System vs user**: don't put user CLI tools in `environment.systemPackages`. The exceptions are the minimal `basics` set and things that need system integration.
- **`with pkgs;` lists** are sorted alphabetically, one per line (nixfmt will do the line breaks; you do the order).
- **Comments** explain *why* (a non-obvious constraint, what a secret contains, why it's spawned by name) — not what the next line does.
- **Flakes only see tracked files.** A new `.nix` or `.age` file is invisible to every `nix` command until `git add`ed. "attribute '<name>' missing" right after creating a file almost always means this.

## 3. Wire it in

A module does nothing until something imports it. Add the name to the right place:
- per-host system feature → the host's `imports` list in `modules/hosts/<host>/<host>.nix` (keep its grouping: core, desktop, features, services);
- user-wide HM feature → `homeManager.<user>.imports` in `modules/users/<user>/<user>.nix`, or an aggregate module;
- sub-module of a feature → that feature's `imports` (e.g. `gaming` imports `steam`).

Ask the user which hosts it should be on if they didn't say and it isn't obvious (a server service → hoseki; a desktop app → phos and probably wonderland).

## 4. Verify

```bash
git add -N <new files>          # or git add; flakes ignore untracked files
just fmt                        # nixfmt via treefmt
just flake                      # only if inputs changed
nix flake check                 # evaluates every host + home config
just test <host>                # dry-run build for each host you touched
```

For a quick targeted eval: `nix eval .#nixosConfigurations.<host>.config.<option.path>` (e.g. `…config.services.<name>.enable`), or `…config.home-manager.users.dragon.programs.<x>.enable`. `modules/features/scripts/bin/pkgs -H <host>` shows which feature contributes which package — useful to confirm the module landed on the host you meant and nowhere else. Run `statix check modules/` if the pre-commit hook would complain.

Don't run `just switch` (it activates on the live machine) unless the user asks. Report what you checked and on which hosts; if a check was skipped (e.g. a secret file the user still has to create), say so.
