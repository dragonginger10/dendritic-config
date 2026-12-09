{ self, ... }:
{
  # desko: desk dashboard server; open http://<host>:7777 (or desko.local) on
  # a phone on the LAN. Config lives in ~/.config/desko/config.json.
  # Upstream is under a non-commercial licence, hence unfree.
  nixpkgs.allowedUnfreePackages = [ "desko" ];

  flake.modules = {
    nixos.desko =
      { config, ... }:
      {
        # The phone connects over the LAN: the web UI/WebSocket on 7777, and
        # mDNS so `desko.local` resolves.
        networking.firewall = {
          allowedTCPPorts = [ 7777 ];
          allowedUDPPorts = [ 5353 ];
        };

        home-manager.users.${config.preferences.user.name}.imports = [
          self.modules.homeManager.desko
        ];
      };

    homeManager.desko =
      { pkgs, ... }:
      {
        home.packages = [ pkgs.local.desko ];
      };
  };
}
