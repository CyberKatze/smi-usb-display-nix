{ config, lib, pkgs, ... }:

let
  cfg = config.services.smi-usb-display;

  package = pkgs.callPackage ./package.nix {
    evdi = config.boot.kernelPackages.evdi;
  };

  firmwareFiles = [
    "Bootloader0.bin"
    "Bootloader1.bin"
    "firmware0.bin"
    "USBDisplay770.bin"
    "USBDisplay.bin"
  ];
in
{
  options.services.smi-usb-display = {
    enable = lib.mkEnableOption "Silicon Motion USB Display driver (SM770/SM770A/SM772/SM76x)";

    evdiDeviceCount = lib.mkOption {
      type = lib.types.int;
      default = 4;
      description = ''
        Number of evdi virtual displays to pre-allocate.
        Each connected USB display output needs one evdi device.
        The SM770 supports up to 3 outputs per chip.
      '';
    };

    unbindAudio = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Unbind snd-usb-audio from SM770 interfaces before starting
        the display manager. Required because the binary needs
        exclusive USB access for bulk display data transfers.

        Disable if you've already handled this via udev rules or
        don't have audio interfaces on your SM device.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = package;
      defaultText = lib.literalExpression "pkgs.callPackage ./package.nix { evdi = config.boot.kernelPackages.evdi; }";
      description = "The smi-usb-display package to use.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Load the evdi kernel module for virtual displays
    boot.kernelModules = [ "evdi" ];
    boot.extraModulePackages = [ config.boot.kernelPackages.evdi ];
    boot.extraModprobeConfig = lib.mkAfter ''
      options evdi initial_device_count=${toString cfg.evdiDeviceCount}
    '';

    # Pre-create /opt/siliconmotion with firmware symlinks
    # (the binary has hardcoded paths to /opt/siliconmotion/)
    systemd.tmpfiles.rules = [
      "d /opt/siliconmotion 0755 root root -"
    ] ++ (map (f:
      "L+ /opt/siliconmotion/${f} - - - - ${cfg.package}/share/smi-usb-display/firmware/${f}"
    ) firmwareFiles);

    # Main display manager service
    systemd.services.smiusbdisplay = {
      description = "Silicon Motion USB Display Manager";
      after = [ "display-manager.service" "systemd-tmpfiles-setup.service" ];
      wantedBy = [ "multi-user.target" ];
      path = [ pkgs.coreutils pkgs.gnugrep pkgs.systemd ];
      serviceConfig = {
        ExecStartPre = lib.mkIf cfg.unbindAudio (pkgs.writeShellScript "smi-unbind-audio" ''
          for iface in /sys/bus/usb/drivers/snd-usb-audio/*:*; do
            [ -e "$iface" ] || continue
            dev="''${iface##*/}"
            parent="''${dev%%:*}"
            vendor=$(cat "/sys/bus/usb/devices/$parent/idVendor" 2>/dev/null)
            if [ "$vendor" = "090c" ]; then
              echo "$dev" > /sys/bus/usb/drivers/snd-usb-audio/unbind 2>/dev/null || true
            fi
          done
        '');
        ExecStart = "${cfg.package}/bin/SMIUSBDisplayManager";
        Restart = "always";
        RestartSec = 5;
        WorkingDirectory = "/opt/siliconmotion";
      };
    };

    # Auto-start on USB hotplug
    services.udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="090c", ATTR{bDeviceClass}=="ef", TAG+="systemd", ENV{SYSTEMD_WANTS}="smiusbdisplay.service"
    '';
  };
}
