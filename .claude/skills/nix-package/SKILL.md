---
name: nix-package
description: Package software as a Nix derivation in this dendritic-config flake — write or fix `packages/<name>.nix`, pin sources and hashes, patch upstream assumptions, build it, smoke-test it, and wire it into a feature module and host. Use this whenever the user wants to package, add, install or "get X working" for a program that isn't in nixpkgs (a GitHub repo, AppImage, .deb, release tarball, Go/Rust/Python/CMake project), bump or fix an existing package in `packages/`, debug a failing `nix build .#<name>`, or asks why a locally packaged binary fails at runtime — even if they never say "derivation" or "package".
---

# Packaging software for dendritic-config

Packages live in `packages/<name>.nix`, are loaded by pkgs-by-name (the `packages` flake input is `path:./packages`), exposed as `.#<name>`, and consumed in modules as `pkgs.local.<name>` via the overlay in `modules/nix/overlays.nix`. Never reference `self.packages.${system}`.

The goal is a package that **builds reproducibly and actually works when run**, not one that merely evaluates. Most of the effort is in reading upstream carefully: real projects assume a mutable `$HOME` checkout, a network at build time, and the build machine's CPU. Your job is to find those assumptions and redirect them into the Nix store.

## 1. Research upstream before writing anything

Guessing is what produces broken packages (wrong tags, fake hashes, flags the build system never reads). Fetch the real source into the scratchpad and read it:

```bash
git ls-remote --tags https://github.com/<owner>/<repo>    # real tags — never assume one
curl -sL https://github.com/<owner>/<repo>/archive/refs/tags/<tag>.tar.gz | tar xz -C <scratch-dir>
```

Read, in this order:
- **The top-level build file** (`CMakeLists.txt`, `meson.build`, `Cargo.toml`, `go.mod`, `pyproject.toml`, `Makefile`). Note every hardcoded path (`$ENV{HOME}`, `~/.local/share`, `/usr`), every `-march=native` / `GGML_NATIVE`-style host tuning, every `FetchContent` / download, every `find_program` that changes behavior.
- **The upstream install/bootstrap scripts** (`install.sh`, `package/`, `scripts/`, `justfile`). These are where pinned dependency revisions, model/asset URLs and their SHA256s live. Use *those* pins rather than inventing versions.
- **Runtime code that shells out**: `grep -rn 'execvp\|popen\|system(\|command_exists\|subprocess\|exec.Command' src`. Every external tool it calls (`wl-copy`, `notify-send`, `pw-record`, `curl`, `bash`…) must be on its PATH via a wrapper.
- **Runtime paths it reads or writes**: `grep -rn 'getenv("HOME")\|XDG_\|\.local/share\|\.config'`. Anything it expects to *read* from a mutable location that you are now providing from the store needs a patch.

Check nixpkgs first, too — `nix search nixpkgs <name>` — if it's already packaged, say so; the user may only need `pkgs.<name>`, or an override.

## 2. Pin sources and get real hashes

Never commit a placeholder or guessed hash. Prefetch:

```bash
nix run nixpkgs#nix-prefetch-github -- <owner> <repo> --rev <tag-or-commit>
nix store prefetch-file --json <url>              # release assets, models, AppImages
```

For `vendorHash` / `cargoHash` / `npmDepsHash`, set `lib.fakeHash`, build once, and copy the `got:` hash from the error. If upstream publishes a hex SHA256, compare it to the SRI hash (`nix hash convert --hash-algo sha256 --to sri <hex>`) — a match proves you fetched the intended file.

Secondary sources (a pinned dependency repo, a model file, an asset) go in a `let` block as their own `fetchFromGitHub` / `fetchurl`, with a comment saying where upstream pins them, and are exposed in `passthru` so they're inspectable.

## 3. Write the derivation in house style

Match the existing files (`packages/asryx.nix`, `packages/desko.nix`, `packages/aitutor.nix` are good references):

```nix
{
  lib,
  stdenv,
  fetchFromGitHub,
  nix-update-script,
  # build tools, then runtime deps
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "<name>";
  version = "1.2.3";              # or "0-unstable-YYYY-MM-DD" with rev = "<commit>"
  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "<owner>";
    repo = "<repo>";
    tag = "v${finalAttrs.version}";
    hash = "sha256-...";
  };

  nativeBuildInputs = [ ];        # build-time tools: cmake, ninja, pkg-config, makeWrapper
  buildInputs = [ ];              # libraries linked against

  passthru.updateScript = nix-update-script { };

  meta = {
    description = "...";
    homepage = "https://github.com/<owner>/<repo>";
    changelog = "https://github.com/<owner>/<repo>/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.<x>;
    maintainers = with lib.maintainers; [ dragonginger ];
    mainProgram = "<binary>";
    platforms = lib.platforms.linux;
  };
})
```

Guidance that matters:
- **Use `finalAttrs`, not `rec`** — `rec` breaks `overrideAttrs`.
- **Let the setup hooks do the work.** With `cmake` + `ninja` in `nativeBuildInputs`, configure and build happen automatically; pass options via `cmakeFlags` (`lib.cmakeBool "X" false`). Overriding `buildPhase` silently drops `cmakeFlags` and is the usual cause of "nothing got compiled". Usually only `installPhase` needs writing, and only when upstream has no `install()` rules. Always keep `runHook preX` / `runHook postX`.
- **Use the right builder**: `buildGoModule`, `rustPlatform.buildRustPackage`, `python3Packages.buildPythonApplication` (with `pyproject = true` + `build-system`), `buildNpmPackage`, `appimageTools.wrapType2` (see `packages/antra.nix`, `packages/grist-desktop.nix`), `dpkg` + `autoPatchelfHook` for .debs (see `packages/claude.nix`), `stdenvNoCC` for pure data/themes.
- **No unused inputs**, no leftover template comments or TODOs.

## 4. Patch upstream's assumptions

Do patching in `postPatch` with `substituteInPlace … --replace-fail` (fails loudly if upstream changes, unlike `--replace`). Common cases:

| Upstream assumption | Fix |
|---|---|
| Dependency checkout at `$HOME/...` | Replace the path with the pinned `${dep-src}` store path |
| `-march=native`, `GGML_NATIVE`, `-mtune=native` | Remove it / set the option off. It makes builds non-reproducible and the binary can crash on another CPU |
| Runtime reads a bundled asset/model from `$HOME` | Fetch it at build time; patch the lookup to the store path |
| Runtime runs a helper from a source/build dir | Install the helper under `$out/share/<name>/…`; patch the lookup to `${placeholder "out"}/share/…` |
| Runtime *writes* (downloads, caches, models) | Leave it in `$HOME`/XDG — the store is read-only. Patch only where it would write next to a store path |
| Shells out to tools | `makeWrapper` + `wrapProgram $out/bin/<x> --prefix PATH : ${lib.makeBinPath [ … ]}` in `postFixup` |
| `-Werror` in upstream flags | Your patches must compile warning-free (e.g. `(void)unused;`); don't strip `-Werror` unless upstream's own code trips it |

Use `${placeholder "out"}` to refer to the package's own output inside `postPatch`.

## 5. Build and smoke-test

New files are invisible to the flake until git knows about them — `git add` new `.nix` files (staging only) before building.

```bash
nix build .#<name> --no-link -L --print-out-paths 2>&1 | tail -40
nix fmt -- packages/<name>.nix
```

A successful build is not done. Run the binary with a **throwaway HOME** in the scratchpad so first-run behavior shows up without touching the user's real config:

```bash
HOME=<scratch>/home <out>/bin/<name> --help
HOME=<scratch>/home <out>/bin/<name> <a real subcommand that exercises downloads/helpers>
```

Exercise the code paths you patched (asset lookup, helper lookup, downloads). If the program reports a vague error ("runtime failed"), find where it logs — often `$XDG_RUNTIME_DIR/<name>/` or `~/.local/state/<name>/` — before assuming a packaging bug; it may be a first-run setup step (e.g. a model to install) that you should document in `meta.longDescription` and tell the user about.

## 6. Wire it into the config (when asked)

A package alone installs nothing. Following the CLAUDE.md conventions:
- User apps go in a **feature module** under `modules/features/<f>/<f>.nix` that sets `homeManager.<f>.home.packages = [ pkgs.local.<name> ]` (or `programs.<x>`), with a `nixos.<f>` that imports it for `config.preferences.user.name` — see `modules/features/asryx/asryx.nix` and `modules/features/media/media.nix`. Add it to an existing feature instead if it clearly belongs there.
- System-integrated pieces (services, udev, `programs.<x>.enable` needing setuid) go in the `nixos.<f>` side.
- Unfree packages: add `nixpkgs.allowedUnfreePackages = [ "<pname>" ];` in the feature file — this also covers `pkgs.local.*` evaluation.
- Niri binds go in the same feature file as `wrapper.niri.settings.binds."Mod+X".spawn = "<name>";`. Spawn **by name**, not `getExe`: the niri wrapper is one shared package across hosts, and a store path would drag the program onto hosts that don't import the feature. Check the key is free first (`grep -rn '"Mod+X"' modules`).
- Add the feature name to the host's `imports` list in `modules/hosts/<h>/<h>.nix` — nothing else goes in host files.

Verify with `nix build .#nixosConfigurations.<host>.config.system.build.toplevel --no-link` (or `just test <host>`). Activating (`just switch`) changes the user's running system — do it only when they ask. After a switch that changes niri binds, the running compositor still uses the old store config; `niri msg action load-config-file --path <new niri-config.kdl>` loads it live.

## 7. Report back

Tell the user: what version/rev was packaged and where each pin came from, what you patched and why, what you actually ran to test it (and what you couldn't test, e.g. needs a mic or GPU), any first-run step, and that nothing is committed unless they asked.
