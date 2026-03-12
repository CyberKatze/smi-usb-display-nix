{
  description = "NixOS module for Silicon Motion USB Display driver (SM770/SM770A/SM772/SM76x)";

  outputs = { self, ... }: {
    nixosModules = {
      default = self.nixosModules.smi-usb-display;
      smi-usb-display = import ./module.nix;
    };
  };
}
