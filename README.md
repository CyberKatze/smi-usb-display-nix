# smi-usb-display-nix

NixOS module for the **Silicon Motion USB Display** driver — supports SM770, SM770A, SM772, and SM76x USB display chips commonly found in USB-C docking stations and display hubs.

## Quick Start

Add to your `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    smi-usb-display.url = "github:YOURUSER/smi-usb-display-nix";
  };

  outputs = { nixpkgs, smi-usb-display, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        smi-usb-display.nixosModules.default
        {
          services.smi-usb-display.enable = true;
        }
      ];
    };
  };
}
```

That's it. The module handles everything:
- Downloads and patches the proprietary binary from siliconmotion.com
- Loads the `evdi` kernel module with pre-allocated virtual displays
- Sets up firmware symlinks in `/opt/siliconmotion/`
- Runs the display manager as a systemd service
- Auto-starts on USB hotplug via udev rules
- Unbinds `snd-usb-audio` from SM device interfaces (needed for exclusive USB access)

## Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `services.smi-usb-display.enable` | bool | `false` | Enable the SM USB display driver |
| `services.smi-usb-display.evdiDeviceCount` | int | `4` | Number of evdi virtual displays to pre-allocate |
| `services.smi-usb-display.unbindAudio` | bool | `true` | Unbind kernel audio driver from SM interfaces before starting |

## Supported Hardware

Devices with USB vendor ID `090c` (Silicon Motion):

| Product ID | Chip | Status |
|-----------|------|--------|
| `0x0770` | SM770 | ✅ Tested, working |
| `0x770a` | SM770A | Supported (untested) |
| `0x0772` | SM772 | Supported (untested) |
| `0x0768` | SM768 | Supported (untested) |
| `0x0765` | SM765 | Supported (untested) |
| `0x0760` | SM760 | Supported (untested) |

Check if your device uses a Silicon Motion chip:
```bash
lsusb | grep -i "090c"
```

## How It Works

Silicon Motion USB display chips use a proprietary userspace driver that:

1. Communicates with the USB device via `libusb` for firmware upload and display commands
2. Uses the `evdi` kernel module to create virtual DRM display devices
3. Captures framebuffer content and streams it to the USB display

This module:
- **Replaces the bundled `libusb`** with the system `libusb1` (the bundled version lacks `libudev` support, which prevents USB hotplug detection on NixOS)
- **Uses `patchelf`** to fix the binary's dynamic linker and library paths for NixOS
- **Creates `libevdi.so.1`** symlinks since the Nix `evdi` package only ships `libevdi.so`

## Troubleshooting

### Check service status
```bash
systemctl status smiusbdisplay.service
```

### Decode the log file
The driver uses an obfuscated log. Decode with:
```bash
python3 -c "
ALPHA='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
def d(t): return ''.join(ALPHA[(ALPHA.index(c)+10)%62] if c in ALPHA else c for c in t)
[print(d(l.rstrip())) for l in open('/var/log/SMIUSBDisplay/SMIUSBDisplay.log')]
"
```

### No display detected
1. Verify the USB device is visible: `lsusb -d 090c:`
2. Check if `snd-usb-audio` is blocking: `ls /sys/bus/usb/drivers/snd-usb-audio/`
3. Check evdi devices exist: `ls /dev/dri/card*`
4. Run with debug: `sudo LIBUSB_DEBUG=3 /path/to/SMIUSBDisplayManager`

### `submit_bulk_transfer` errors (errno=16)
The kernel audio driver is claiming USB interfaces. Ensure `unbindAudio = true` (default).

## License

The Nix packaging code (flake, module, derivation) is MIT licensed.

The Silicon Motion driver binary is proprietary — it is downloaded directly from siliconmotion.com at build time and is not redistributed by this repository.
