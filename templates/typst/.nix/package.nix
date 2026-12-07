{ self', pkgs }:
{
  # Fonts dropped into ./fonts are picked up by typst through fontconfig.
  localFonts = pkgs.stdenvNoCC.mkDerivation {
    pname = "local-fonts";
    version = "0.1";
    src = ../fonts;

    installPhase = ''
      mkdir -p $out/share/fonts/truetype
      find $src -type f \( -name '*.ttf' -o -name '*.otf' \) \
        -exec cp {} $out/share/fonts/truetype/ \;
    '';
  };

  fontsConf = pkgs.makeFontsConf {
    fontDirectories = with pkgs; [
      nunito
      self'.packages.localFonts
    ];
  };
}
