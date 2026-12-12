{
  lib,
  writeShellApplication,
  bubblewrap,
  coreutils,
  gnugrep,
  openssh,
  passt,
}:
writeShellApplication {
  name = "ssh-sandbox";
  runtimeInputs = [
    bubblewrap
    coreutils
    gnugrep
    passt
  ];
  runtimeEnv.SSH_SANDBOX_PATH = lib.makeBinPath [
    coreutils
    openssh
  ];
  text = builtins.readFile ./ssh-sandbox.sh;
  meta.description = "Run ssh with its own network namespace and a minimal view of the system";
}
