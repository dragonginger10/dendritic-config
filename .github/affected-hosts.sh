#!/usr/bin/env bash
# Prints a JSON list of the hosts CI must build, and fails if any host on HEAD
# doesn't evaluate.
#
# A host is affected when its system derivation (toplevel drvPath) differs
# between BASE and HEAD. That catches a module change that reaches only one
# host, and a flake.lock bump that reaches all of them, with no list of
# paths to maintain. A host that's new, or whose BASE doesn't evaluate, is
# affected too.
#
# Usage: affected-hosts.sh [BASE_SHA]   (no BASE: every host is affected)
set -euo pipefail

base=${1:-}
head_dir=$PWD

hosts() {
  nix eval --json "$1#nixosConfigurations" --apply builtins.attrNames | jq -r '.[]'
}

drv() {
  nix eval --raw "$1#nixosConfigurations.$2.config.system.build.toplevel.drvPath" 2>"$3"
}

base_dir=
if [ -n "$base" ] && [ "$base" != "0000000000000000000000000000000000000000" ] &&
  git cat-file -e "$base^{commit}" 2>/dev/null; then
  base_dir=$(mktemp -d)
  git worktree add --detach --quiet "$base_dir" "$base"
  trap 'git worktree remove --force "$base_dir"' EXIT
else
  echo "No usable base commit; building every host." >&2
fi

affected=()
failed=()
log=$(mktemp)
for host in $(hosts "$head_dir"); do
  echo "::group::eval $host" >&2
  if ! head_drv=$(drv "$head_dir" "$host" "$log"); then
    cat "$log" >&2
    echo "::endgroup::" >&2
    echo "::error::$host doesn't evaluate" >&2
    failed+=("$host")
    continue
  fi
  echo "HEAD: $head_drv" >&2

  base_drv=
  if [ -n "$base_dir" ]; then
    base_drv=$(drv "$base_dir" "$host" "$log") || base_drv=
    echo "BASE: ${base_drv:-<none>}" >&2
  fi
  echo "::endgroup::" >&2

  if [ "$head_drv" != "$base_drv" ]; then
    echo "$host: changed" >&2
    affected+=("$host")
  else
    echo "$host: unchanged, skipping build" >&2
  fi
done

if [ "${#failed[@]}" -gt 0 ]; then
  echo "Hosts that don't evaluate: ${failed[*]}" >&2
  exit 1
fi

if [ "${#affected[@]}" -eq 0 ]; then
  echo '[]'
else
  printf '%s\n' "${affected[@]}" | jq -R . | jq -sc .
fi
