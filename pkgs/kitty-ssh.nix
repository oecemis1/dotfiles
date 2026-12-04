{
  lib,
  callPackage,
  writeShellApplication,
  bashInteractive,
  bubblewrap,
  coreutils,
  gnugrep,
  kitty,
  openssh,
  passt,
  systemd,
}:
let
  wl-security-context = callPackage ./wl-security-context.nix { };

  sandbox = writeShellApplication {
    name = "kitty-ssh-sandbox";
    runtimeInputs = [
      bubblewrap
      coreutils
      gnugrep
      passt
    ];
    runtimeEnv.KITTY_SSH_PATH = lib.makeBinPath [
      bashInteractive
      coreutils
      kitty
      openssh
    ];
    text = builtins.readFile ./kitty-ssh-sandbox.sh;
  };
in
writeShellApplication {
  name = "kitty-ssh";
  runtimeInputs = [
    coreutils
    systemd
    wl-security-context
  ];
  runtimeEnv.KITTY_SSH_SANDBOX = lib.getExe sandbox;
  text = builtins.readFile ./kitty-ssh.sh;
  meta.description = "Open an ssh session in a sandboxed kitty window";
}
