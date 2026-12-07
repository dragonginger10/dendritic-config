{
  flake.modules.nixos."confs/phos" =
    {
      config,
      lib,
      pkgs,
      modulesPath,
      ...
    }:
    {
      fileSystems = {
        "/" = {
          device = "/dev/disk/by-label/ROOT";
          fsType = "ext4";
        };

        "/boot/efi" = {
          device = "/dev/disk/by-uuid/1DB1-8403";
          fsType = "vfat";
        };

        "/home" = {
          device = "/dev/disk/by-label/HOME";
          fsType = "ext4";
          # Mounted in the initrd so agenix can read the identity in ~/.ssh during activation.
          neededForBoot = true;
        };

        "/games" = {
          device = "/dev/disk/by-label/GAMES";
          fsType = "ext4";
        };
        "/TVvideos" = {
          device = "/dev/disk/by-label/Television";
          fsType = "ext4";
        };
      };

      imports = [
        (modulesPath + "/installer/scan/not-detected.nix")
      ];

      # Steam library lives on the /games drive.
      preferences.steam.library = "/games/SteamLibrary";

      boot = {
        initrd.availableKernelModules = [
          "xhci_pci"
          "ahci"
          "nvme"
          "usb_storage"
          "usbhid"
          "sd_mod"
        ];
        initrd.kernelModules = [ ];
        kernelParams = [ "amd_iommu=on" ];
        plymouth = {
          enable = true;
        };
        loader.grub = {
          extraEntries = ''
            menuentry "Batocera" {
                search --set=root --label BATOCERA
                linux /boot/linux label=BATOCERA console=tty3 quiet loglevel=0 vt.global_cursor_default=0
                initrd /boot/initrd.gz
            }
          '';
        };
        blacklistedKernelModules = [ "hid-thrustmaster" ];

        extraModulePackages = with config.boot.kernelPackages; [
          hid-tmff2
        ];
        kernelModules = [
          "hid-tmff2"
          "kvm-amd"
        ];
      };

      swapDevices = [ ];
      networking.useDHCP = lib.mkDefault true;

      hardware = {
        cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
        keyboard.qmk.enable = true;
        graphics = {
          enable = true;
          enable32Bit = true;
        };
        bluetooth = {
          enable = true;
          powerOnBoot = true;
          settings.General = {
            Enable = "Source,Sink,Media,Socket";
          };
        };
      };
    };
}
