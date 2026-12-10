{
  flake.modules.nixos.uinput =
    { config, ... }:
    {
      hardware.uinput.enable = true;
      users.users.${config.preferences.user.name}.extraGroups = [ "uinput" ];
    };
}
