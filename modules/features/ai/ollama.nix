{
  flake.modules.nixos.ollama =
    { pkgs, lib, ... }:
    {
      services.ollama = {
        enable = true;
        # Vulkan runs on any GPU mesa supports without the ROCm stack; mkDefault so a
        # host can swap in ollama-rocm or plain ollama.
        package = lib.mkDefault pkgs.ollama-vulkan;
        # Keep models with the rest of the AI store (see ai.nix). A DynamicUser can't
        # own a directory outside /var/lib, so run as a fixed system user instead.
        user = "ollama";
        modelsDir = "/srv/ai/ollama";
      };

      systemd.tmpfiles.rules = [
        "d /srv/ai/ollama 0755 ollama ollama -"
      ];
    };
}
