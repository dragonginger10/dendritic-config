{
  flake.modules.homeManager.gui =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        mupdf
        feh
        nautilus
        spotatui
        calibre
        wl-clipboard
        newsflash
        local.antra
        local.grist-desktop
      ];

      programs = {
        mpv.enable = true;
        ghostty = {
          enable = true;
          settings = {
            background-opacity = 0.85;
            font-size = 12;
          };
        };
      };
    };
}
