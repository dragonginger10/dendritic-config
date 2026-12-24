{
  self,
  lib,
  ...
}:
let
  username = "dragon";
in
{
  homeConfigs.${username}.enable = true;
  flake.modules = lib.mkMerge [
    (self.lib.user username true)
    {
      nixos.${username} = {
        users.users.${username}.openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAuLEEM8Akuoqz/SJTT6rmPOtqY3fFnP4r3+BqHkHy+J u0_a376@localhost"
        ];
        imports = with self.modules.nixos; [
          agenix
          environment
          editors
          uinput
        ];
      };
    }
    {
      homeManager.${username} = {
        imports = with self.modules.homeManager; [
          dragon-packages
          stylix
          shell
          developer
          forgejo
          scripts
          tangled
        ];
        # File names from features/scripts/bin to keep out of ~/.local/bin.
        preferences.scripts.disabled = [ ];
        home.stateVersion = "25.11";
      };
    }
  ];
}
