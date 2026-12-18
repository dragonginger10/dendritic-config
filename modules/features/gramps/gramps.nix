{ self, ... }:
{
  # Desktop Gramps, the genealogy program. It syncs with Gramps Web on hoseki
  # (services/server/gramps-web) through the "Gramps Web Sync" addon: install it from
  # Gramps' addon manager, then Tools → Family Tree Processing → Gramps Web Sync, with
  # https://tree.dragonslibrary.xyz and a local Gramps Web account (Authelia logins
  # can't be used by the addon).
  #
  # Gramps MCP: gramps-web-mcp-rs gives Claude Code the same tree, read-only. It signs in
  # to Gramps Web as the local Member account `claude-mcp` (Members can only read, and
  # private records stay hidden), and GRAMPS_READONLY also hides its write tools. It is
  # set up once `gramps-mcp.age` exists beside this file (plaintext: just that account's
  # password); see "Gramps MCP" under step 13 of modules/hosts/hoseki/README.md.
  # Its tools show up in Claude Code as mcp__plugin_hm_gramps__*.
  flake.modules = {
    nixos.gramps =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        user = config.preferences.user.name;
        hasMcpPassword = builtins.pathExists ./gramps-mcp.age;
      in
      {
        secrets = lib.mkIf hasMcpPassword {
          gramps-mcp = {
            rekeyFile = ./gramps-mcp.age;
            owner = user;
            mode = "0400";
          };
        };

        home-manager.users.${user} = {
          imports = [ self.modules.homeManager.gramps ];

          # Home Manager wraps the command so it reads the password file at startup;
          # only the file's path lands in the Nix store.
          programs = lib.mkIf hasMcpPassword {
            mcp = {
              enable = true;
              servers.gramps = {
                command = lib.getExe pkgs.local.gramps-web-mcp-rs;
                env = {
                  GRAMPS_API_URL = "https://tree.dragonslibrary.xyz";
                  GRAMPS_USERNAME = "claude-mcp";
                  GRAMPS_PASSWORD.file = config.secrets.gramps-mcp.path;
                  GRAMPS_READONLY = "true";
                };
              };
            };
            claude-code.enableMcpIntegration = true;
          };
        };
      };

    homeManager.gramps =
      { pkgs, ... }:
      {
        home.packages = [ pkgs.gramps ];
      };
  };
}
