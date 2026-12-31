{
  # iPhone over USB: pairing, and mounting its files with `ifuse <mountpoint>`.
  flake.modules.nixos.iphone =
    { pkgs, ... }:
    {
      services.usbmuxd.enable = true;

      environment.systemPackages = with pkgs; [
        ifuse
        libimobiledevice
      ];
    };
}
