{
  nixpkgs.allowedUnfreePackages = [
    "cnijfilter2"
  ];
  flake.modules.nixos.printing = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      system-config-printer
    ];
    services = {
      printing = {
        enable = true;
        drivers = with pkgs; [ cnijfilter2 ];
      };
      avahi = {
        enable = true;
        nssmdns4 = true;
        publish = {
          enable = true;
          addresses = true;
        };
        openFirewall = true;
      };
    };
  };
}
