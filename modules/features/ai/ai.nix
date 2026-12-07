{ self, ... }:
{
  # Host tuning for local AI workloads (ComfyUI image generation) on an 8 GB GPU.
  # ComfyUI itself runs from its own FHS shell outside this repo; this feature only
  # makes the system around it hold up: RAM overflow, OOM handling, GPU control.
  flake.modules = {
    nixos.ai =
      { config, ... }:
      {
        # Models that don't fit in VRAM get offloaded to system RAM. Without swap a
        # big workflow next to a browser/game can stall the whole desktop, so give the
        # kernel compressed swap in RAM to absorb spikes.
        zramSwap = {
          enable = true;
          memoryPercent = 50;
        };
        boot.kernel.sysctl = {
          # Usual tuning for zram-only swap: swapping is cheap (no disk), and readahead
          # on swap-in is wasted work.
          "vm.swappiness" = 180;
          "vm.page-cluster" = 0;
        };

        # If memory still runs out, kill the generation job, not the session.
        services.earlyoom = {
          enable = true;
          enableNotifications = true;
          extraArgs = [
            "--prefer"
            "^python"
            "--avoid"
            "^(niri|\\.noctalia-wrapp|Xwayland|steam|gamescope)$"
          ];
        };

        # GPU fan curve, power limit and power profile (use the COMPUTE profile for
        # long generation runs). Configure from the LACT GUI; settings persist in
        # /etc/lact/config.yaml.
        services.lact.enable = true;

        # Model store on the root NVMe (fast loads, lots of room). ComfyUI's
        # models/ directory is a symlink into here.
        systemd.tmpfiles.rules = [
          "d /srv/ai 0755 ${config.preferences.user.name} users -"
        ];

        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.ai
        ];
      };

    homeManager.ai =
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
