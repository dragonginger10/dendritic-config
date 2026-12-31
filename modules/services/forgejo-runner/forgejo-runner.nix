{
  # Forgejo Actions runner for git.dragonslibrary.xyz (services/server/forgejo), with
  # jobs in Podman containers. It only connects outwards, so no ports are opened.
  # Jobs wait in Forgejo's queue while this machine is off.
  #
  # The module stays off until both of these exist beside this file:
  #   uuid       the runner's UUID (plain text, not a secret)
  #   token.age  the runner's token, alone in the file
  #
  # Get the pair from https://git.dragonslibrary.xyz/user/settings/actions/runners with
  # "Create new runner" (serves every repo you own). Then, in the devshell:
  #   echo '<uuid>' > modules/services/forgejo-runner/uuid
  #   agenix edit modules/services/forgejo-runner/token.age
  #   agenix rekey -a
  #   git add modules/services/forgejo-runner .secrets
  # and rebuild. Logs: journalctl -u forgejo-runner-<hostname>
  #
  # In a workflow (.forgejo/workflows/*.yml), pick the image with `runs-on`:
  #   ubuntu-latest  Ubuntu with the usual CI tools, for actions written for GitHub
  #   docker         plain Debian with Node, smaller and faster to pull
  flake.modules.nixos.forgejo-runner =
    { config, lib, ... }:
    let
      hasRegistration = builtins.pathExists ./uuid && builtins.pathExists ./token.age;
    in
    {
      config = lib.mkIf hasRegistration {
        secrets.forgejo-runner-token.rekeyFile = ./token.age;

        # The runner drives the rootful Podman socket, which is root-equivalent: only
        # run workflows you trust. Job containers don't get the socket or host paths.
        virtualisation.podman = {
          enable = true;
          autoPrune.enable = true;
        };

        services.forgejo-runner.instances.${config.networking.hostName} = {
          enable = true;
          settings = {
            runner = {
              capacity = 2;
              labels = [
                "ubuntu-latest:docker://ghcr.io/catthehacker/ubuntu:act-latest"
                "docker:docker://docker.io/library/node:lts-trixie"
              ];
            };
            server.connections.dragonslibrary = {
              url = "https://git.dragonslibrary.xyz/";
              uuid = lib.trim (builtins.readFile ./uuid);
            };
          };
          secrets.server.connections.dragonslibrary.token_url = config.secrets.forgejo-runner-token.path;
        };
      };
    };
}
