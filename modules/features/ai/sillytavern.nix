{
  # SillyTavern, a chat front end for hosted model APIs, at http://localhost:8000.
  # It only listens on loopback, which keeps it local even with the firewall off.
  #
  # API keys are entered in the web UI (API Connections) and stay with the chats in
  # /var/lib/SillyTavern/data. config.yaml is a read-only store path, so server
  # settings are changed here.
  flake.modules.nixos.sillytavern =
    { config, pkgs, ... }:
    let
      package = config.services.sillytavern.package;

      # Upstream's full default config, minus opening a browser from a system service.
      # It has to be complete: SillyTavern can't add missing keys to a read-only file.
      configFile = pkgs.runCommand "sillytavern-config.yaml" { nativeBuildInputs = [ pkgs.yq-go ]; } ''
        yq '.browserLaunch.enabled = false' \
          ${package}/lib/node_modules/sillytavern/default/config.yaml > $out
      '';
    in
    {
      services.sillytavern = {
        enable = true;
        # The module's tmpfiles rule wants a string, not a derivation.
        configFile = "${configFile}";
      };
    };
}
