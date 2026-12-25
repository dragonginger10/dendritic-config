{
  flake.modules.nixos.editors =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      alts = config.preferences.editors.alternatives.enable;
      # Stylix is optional: without it, neovim keeps its own colours.
      nvim =
        if options ? stylix && config.stylix.enable then
          pkgs.local.neovim.extend config.stylix.targets.nixvim.exportedModule
        else
          pkgs.local.neovim;
    in
    {
      options.preferences.editors = {
        alternatives.enable = lib.mkEnableOption "Alternative editors";
      };

      config = {
        environment.systemPackages =
          with pkgs;
          [
            nvim
          ]
          ++ lib.optionals alts [
            evil-helix
            local.micro
          ];
      };
    };
}
