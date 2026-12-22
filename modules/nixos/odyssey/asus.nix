{ ... }:
{
  flake.modules.nixos.odyssey =
    { config, lib, pkgs, ... }:
    {
      options.odyssey.hybridGraphics = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Run supergfxd in Hybrid mode (NVIDIA dGPU available) instead of Integrated.";
      };

      config = {
        services.supergfxd = {
          enable = true;
          settings = {
            mode = if config.odyssey.hybridGraphics then "Hybrid" else "Integrated";
            vfio_enable = false;
            vfio_save = false;
            always_reboot = false;
            no_logind = false;
            logout_timeout_s = 180;
            hotplug_type = if config.odyssey.hybridGraphics then "None" else "Asus";
          };
        };

        # dGPU resume-hang fix: the unbound NVIDIA dGPU (Integrated mode) can't return from
        # D3cold, stalling boot ~65s. Keep the PCIe port out of runtime PM. Integrated only —
        # in Hybrid mode this breaks the D3cold->D0 wake, leaving nvidia-smi with no devices.
        boot.kernelParams = lib.mkIf (!config.odyssey.hybridGraphics) [ "pcie_port_pm=off" ];

        specialisation.hybrid-graphics.configuration.odyssey.hybridGraphics = true;

        systemd.services.enable-dgpu-on-shutdown = lib.mkIf (!config.odyssey.hybridGraphics) {
          description = "Clear dgpu_disable so the next boot can use the dGPU";
          after = [ "supergfxd.service" ];
          before = [ "shutdown.target" ];
          wantedBy = [ "shutdown.target" ];
          unitConfig.DefaultDependencies = false;
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.bash}/bin/bash -c 'echo 0 > /sys/devices/platform/asus-nb-wmi/dgpu_disable'";
            TimeoutStartSec = 30;
          };
        };

        services.asusd = {
          enable = true;
          # enableUserService = true;
          fanCurvesConfig.source = ./fan_curves.ron;
          asusdConfig.source = ./asusd.ron;
        };

        systemd.services.asusd = {
          restartTriggers = [ config.services.asusd.fanCurvesConfig.source ];
        };
        programs.rog-control-center.enable = true;
      };
    };
}
