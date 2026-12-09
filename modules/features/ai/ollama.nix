{
  # Open WebUI's own license (BSD-3 plus a branding clause) is marked unfree in nixpkgs.
  nixpkgs.allowedUnfreePackages = [ "open-webui" ];

  flake.modules.nixos.ollama =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      ollama = config.services.ollama;
    in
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

      # Chat UI on http://localhost:8080. Its state (chats, accounts) stays in
      # /var/lib/open-webui: the module hardcodes DynamicUser + StateDirectory, so it
      # can't be moved under /srv/ai the way the models are.
      services.open-webui = {
        enable = true;
        # Setting `environment` replaces the module default, so keep its telemetry
        # opt-outs alongside the Ollama URL.
        environment = {
          OLLAMA_BASE_URL = "http://${ollama.host}:${toString ollama.port}";
          SCARF_NO_ANALYTICS = "True";
          DO_NOT_TRACK = "True";
          ANONYMIZED_TELEMETRY = "False";
        };
      };

      systemd.tmpfiles.rules = [
        "d /srv/ai/ollama 0755 ollama ollama -"
      ];
    };
}
