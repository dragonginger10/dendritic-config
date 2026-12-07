{ self, ... }:
{
  nixpkgs.allowedUnfreePackages = [
    "clonehero"
    "nexusmods-app"
  ];

  flake.modules = {
    nixos.gaming =
      { config, ... }:
      {
        imports = [
          self.modules.nixos.steam
        ];

        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.gaming
        ];

        nix.settings = {
          substituters = [ "https://nix-gaming.cachix.org" ];
          trusted-public-keys = [ "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4=" ];
        };
      };

    homeManager.gaming =
      { pkgs, ... }:
      {
        home.packages = with pkgs; [
          clonehero
          prismlauncher
        ];
      };
  };
}
