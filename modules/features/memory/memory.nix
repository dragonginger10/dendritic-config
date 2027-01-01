{
  # Keeps a desktop responsive when RAM runs short: compressed swap and an early OOM killer.
  flake.modules.nixos.memory = {
    # Compressed swap in RAM to absorb spikes, so one big workload next to a
    # browser or game doesn't stall the whole desktop.
    zramSwap = {
      enable = true;
      memoryPercent = 50;
    };
    boot.kernel.sysctl = {
      # Usual tuning for zram-only swap: swapping is cheap (no disk), and readahead
      # on swap-in is wasted work.
      "vm.swappiness" = 180;
      "vm.page-cluster" = 0;
    };

    # If memory still runs out, kill the hungry job, not the session.
    services.earlyoom = {
      enable = true;
      enableNotifications = true;
      extraArgs = [
        "--prefer"
        "^python"
        "--avoid"
        "^(niri|\\.noctalia-wrapp|Xwayland|steam|gamescope)$"
      ];
    };
  };
}
