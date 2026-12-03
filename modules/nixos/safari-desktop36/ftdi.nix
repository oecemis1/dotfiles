{ ... }:
{
  flake.modules.nixos.safari-desktop36 =
    { ... }:
    {
      users.users.orhun.extraGroups = [ "dialout" ];

      services.udev.extraRules = ''
        SUBSYSTEM=="usb", ATTR{idVendor}=="0403", ATTR{idProduct}=="6011", GROUP="dialout", MODE="0660"
      '';
    };
}
