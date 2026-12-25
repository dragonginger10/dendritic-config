{ self, ... }:
{
  nixosHosts.mini.enable = true;
  flake.modules.nixos."confs/mini" =
    {
      config,
      lib,
      ...
    }:
    {
      imports = with self.modules.nixos; [
        boot
        base
        dragon
        vm
        labwc
        displayManager
      ];

      config = {
        nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
        system.stateVersion = "25.11";
        fileSystems = {
          "/" = {
            device = "/dev/vda1";
            fsType = "ext4";
          };
        };

      };
    };
}
