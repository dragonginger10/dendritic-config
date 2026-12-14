{
  # Tailscale mesh VPN. Import `tailscale` on a host to join the tailnet.
  #
  # Login: once `tailscale.age` exists beside this file (a reusable auth key from
  # the Tailscale admin console, created with `agenix edit` and rekeyed with
  # `agenix rekey -a`), a rebuilt host joins on its own. Until then, run
  # `sudo tailscale up` once per host; the login persists across rebuilds.
  #
  # Routing defaults to "client" (can use exit nodes). An exit node or subnet
  # router (e.g. hoseki) sets `services.tailscale.useRoutingFeatures = "both"`.
  flake.modules.nixos.tailscale =
    { config, lib, ... }:
    let
      cfg = config.services.tailscale;
      hasAuthKey = builtins.pathExists ./tailscale.age;
    in
    {
      secrets = lib.mkIf hasAuthKey {
        tailscale.rekeyFile = ./tailscale.age;
      };

      services.tailscale = {
        enable = true;
        openFirewall = true;
        useRoutingFeatures = lib.mkDefault "client";
        authKeyFile = lib.mkIf hasAuthKey config.secrets.tailscale.path;
        # `tailscale set` runs on every start, so these apply to a manual
        # `tailscale up` login too (extraUpFlags only run with an auth key).
        extraSetFlags = [
          "--ssh"
          "--operator=${config.preferences.user.name}"
        ];
      };

      networking.firewall.trustedInterfaces = [ cfg.interfaceName ];
    };
}
