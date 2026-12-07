# Project templates (`nix flake init/new -t`) and `dvt`, a small wrapper
# around them. The templates live in ../../../templates.
let
  repo = "github:dragonginger10/dendritic-config";

  templates = {
    python = "Python app development environment";
    typst = "Typst markup environment";
    go = "Go development environment";
  };
in
{
  flake.templates = builtins.mapAttrs (name: description: {
    path = ../../../templates/${name};
    inherit description;
  }) templates;

  perSystem =
    { pkgs, lib, ... }:
    {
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
