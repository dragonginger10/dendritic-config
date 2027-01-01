{
  self,
  lib,
  ...
}:
let
  username = "cinnabar";
in
{
  flake.modules = lib.mkMerge [
    (self.lib.user username true)
    {
      nixos.${username} =
        { pkgs, ... }:
        {
          # Full path because this applies to root too, which doesn't have hx on its PATH.
          environment.variables.EDITOR = lib.getExe pkgs.evil-helix;
          users.users.${username} = {
            packages = [ pkgs.evil-helix ];
            openssh.authorizedKeys.keys = [
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAuLEEM8Akuoqz/SJTT6rmPOtqY3fFnP4r3+BqHkHy+J u0_a376@localhost"
              "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINqn8w6jG1M2s/6XF0IB6pKGttCTQsgC9njG82mT38gl dragon@wsl"
            ];
          };
          imports = with self.modules.nixos; [
            basics
          ];
        };
    }
  ];
}
