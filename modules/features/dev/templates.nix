# Project templates (`nix flake init/new -t`) and `dvt`, a small wrapper
# around them. The templates live in ../../../templates.
let
  repo = "github:dragonginger10/dendritic-config";

  templates = {
    python = "Python app development environment";
    typst = "Typst markup environment";
    go = "Go development environment";
    blood = "Blood development environment";
  };
in
{
  flake.templates = builtins.mapAttrs (name: description: {
    path = ../../../templates/${name};
    inherit description;
  }) templates;

  perSystem =
    { pkgs, lib, ... }:
    let
      names = lib.concatStringsSep " " (lib.attrNames templates);
    in
    {
      # Config devshell: `update all` / `update <template>` refreshes each
      # template's flake.lock, which `dvt` then copies into new projects.
      devshell.packages = [
        (pkgs.writeShellApplication {
          name = "update";
          text = ''
            dir="$(git rev-parse --show-toplevel)/templates"
            case "''${1:-}" in
              "" | -h | --help)
                echo "usage: update all | update <template>..."
                echo "templates: ${names}"
                exit 0
                ;;
              all) targets=(${names}) ;;
              *) targets=("$@") ;;
            esac

            for t in "''${targets[@]}"; do
              if [ ! -f "$dir/$t/flake.nix" ]; then
                echo "no template named $t (have: ${names})" >&2
                exit 1
              fi
              echo "updating $t"
              nix --extra-experimental-features 'nix-command flakes' \
                flake update --flake "path:$dir/$t"
            done
          '';
        })
      ];

      packages.dvt = pkgs.writeShellApplication {
        name = "dvt";
        text = ''
          repo="''${DVT_REPO:-${repo}}"

          usage() {
            echo "usage: dvt <template> [dir]"
            echo "  with dir:    nix flake new  -t $repo#<template> <dir>"
            echo "  without dir: nix flake init -t $repo#<template>"
            echo
            echo "templates:"
            ${lib.concatStringsSep "\n" (
              lib.mapAttrsToList (n: d: "echo ${lib.escapeShellArg "  ${n}  ${d}"}") templates
            )}
          }

          case "''${1:-}" in
            "" | -h | --help | list) usage; exit 0 ;;
          esac

          nixFlake=(nix --extra-experimental-features 'nix-command flakes' flake)
          if [ -n "''${2:-}" ]; then
            "''${nixFlake[@]}" new --template "$repo#$1" "$2"
          else
            "''${nixFlake[@]}" init --template "$repo#$1"
          fi
        '';
      };
    };

  flake.modules.homeManager.developer =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.local.dvt ];
    };
}
