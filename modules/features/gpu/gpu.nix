{ self, ... }:
{
  flake.modules = {
    nixos.gpu =
      { config, ... }:
      {
        # GPU fan curve, power limit and power profile (use the COMPUTE profile for
        # long compute runs). Configure from the LACT GUI; settings persist in
        # /etc/lact/config.yaml.
        services.lact.enable = true;

        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.gpu
        ];
      };

    homeManager.gpu =
      { pkgs, ... }:
      {
        # VRAM/GTT usage, clocks and per-process GPU load.
        home.packages = with pkgs; [
          amdgpu_top
          vulkan-tools
          mesa
          clinfo
          radeontop
        ];
      };
  };
}
