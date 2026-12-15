{
  # SSH client config (~/.ssh/config). Other features add their own hosts to
  # programs.ssh.settings (e.g. homeManager.forgejo for git.dragonslibrary.xyz).
  flake.modules.homeManager.ssh = {
    programs.ssh = {
      enable = true;
      # Skip Home Manager's old built-in `Host *` defaults (deprecated upstream);
      # OpenSSH's own defaults apply instead.
      enableDefaultConfig = false;
      settings.hoseki = {
        HostName = "dragonslibrary.xyz";
        User = "cinnabar";
      };
    };
  };
}
