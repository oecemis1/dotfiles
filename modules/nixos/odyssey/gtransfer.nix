{ ... }:
{
  flake.modules.nixos.odyssey =
    { lib, pkgs, ... }:
    let
      user = "orhun";
      hosts = [ "safari-desktop36" ];
      stateDir = "/var/lib/gtransfer";
      inbox = "${stateDir}/inbox";
      socket = "/run/gtransfer/pull.sock";
      receive = pkgs.writeShellApplication {
        name = "gtransfer-receive";
        runtimeInputs = [ pkgs.gnutar ];
        text = ''
          tar --extract --verbose --file=- --directory=${inbox} \
            --no-same-owner --no-same-permissions --no-overwrite-dir
          echo "Saved into $HOSTNAME:~/Downloads/gtransfer/"
        '';
      };
    in
    {
      users.users.gtransfer = {
        isSystemUser = true;
        group = "gtransfer";
      };
      users.groups.gtransfer.members = [ user ];

      systemd.tmpfiles.settings.gtransfer = {
        ${stateDir}.d = {
          user = "gtransfer";
          group = "gtransfer";
          mode = "0750";
        };
        ${inbox}.d = {
          user = "gtransfer";
          group = "gtransfer";
          mode = "2770";
        };
      };

      programs.ssh.extraConfig = lib.mkAfter ''
        Match originalhost ${lib.concatStringsSep "," hosts} sessiontype shell
          RemoteForward /run/user/%i/gtransfer-pull.sock ${socket}
      '';

      systemd.sockets.gtransfer-pull = {
        description = "gtransfer pull requests forwarded over ssh";
        wantedBy = [ "sockets.target" ];
        socketConfig = {
          ListenStream = socket;
          SocketUser = user;
          SocketMode = "0600";
          Accept = true;
        };
      };

      systemd.services."gtransfer-pull@" = {
        description = "Receive files sent back over ssh into ${inbox}";
        serviceConfig = {
          ExecStart = lib.getExe receive;
          User = "gtransfer";
          Group = "gtransfer";
          UMask = "0007";
          StandardInput = "socket";
          StandardOutput = "socket";
          StandardError = "socket";
          ReadWritePaths = [ inbox ];
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          PrivateDevices = true;
          PrivateNetwork = true;
          PrivateIPC = true;
          PrivateUsers = true;
          IPAddressDeny = "any";
          RestrictAddressFamilies = "none";
          NoNewPrivileges = true;
          CapabilityBoundingSet = "";
          RestrictNamespaces = true;
          RestrictRealtime = true;
          RestrictSUIDSGID = true;
          LockPersonality = true;
          MemoryDenyWriteExecute = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectKernelLogs = true;
          ProtectControlGroups = true;
          ProtectClock = true;
          ProtectHostname = true;
          ProtectProc = "invisible";
          ProcSubset = "pid";
          DevicePolicy = "closed";
          SystemCallArchitectures = "native";
          SystemCallFilter = [
            "@system-service"
            "~@privileged"
            "~@resources"
          ];
        };
      };

      home-manager.users.${user} =
        { config, ... }:
        {
          home.file."Downloads/gtransfer".source = config.lib.file.mkOutOfStoreSymlink inbox;
        };
    };
}
