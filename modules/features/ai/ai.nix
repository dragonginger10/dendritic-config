{
  # Host tuning for local AI workloads (ComfyUI image generation) on an 8 GB GPU.
  # ComfyUI itself runs from its own FHS shell outside this repo. Models that don't
  # fit in VRAM get offloaded to system RAM, so use this with the `memory` and `gpu`
  # features.
  flake.modules.nixos.ai =
    { config, ... }:
    {
      # Model store on the root NVMe (fast loads, lots of room). ComfyUI's
      # models/ directory is a symlink into here.
      systemd.tmpfiles.rules = [
        "d /srv/ai 0755 ${config.preferences.user.name} users -"
      ];
    };
}
