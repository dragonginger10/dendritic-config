{
  inputs,
  self,
  lib,
  ...
}:
{
  nixosHosts.wsl.enable = true;
  flake-file.inputs.nixos-wsl = {
    url = lib.mkDefault "github:nix-community/NixOS-WSL";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.modules.nixos."confs/wsl" =
    { config, pkgs, ... }:
    {
      nixpkgs.hostPlatform = "x86_64-linux";
      age.rekey.hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINqn8w6jG1M2s/6XF0IB6pKGttCTQsgC9njG82mT38gl dragon@wsl";
      imports = with self.modules.nixos; [
        inputs.nixos-wsl.nixosModules.wsl

        base
        stylix
        determinate
        dragon
        dev
        secrets
      ];

      wsl = {
        enable = true;
        defaultUser = config.preferences.user.name;
        useWindowsDriver = true;
        usbip = {
          enable = true;
          autoAttach = [
            "2-2"
          ];
        };
      };

      system.stateVersion = "25.11";
    };
}
