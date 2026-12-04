{
  lib,
  stdenv,
  pkg-config,
  wayland,
  wayland-protocols,
  wayland-scanner,
}:
stdenv.mkDerivation {
  pname = "wl-security-context";
  version = "1.0";

  dontUnpack = true;
  strictDeps = true;
  nativeBuildInputs = [
    pkg-config
    wayland-scanner
  ];
  buildInputs = [ wayland ];

  buildPhase = ''
    runHook preBuild
    xml=${wayland-protocols}/share/wayland-protocols/staging/security-context/security-context-v1.xml
    wayland-scanner client-header "$xml" security-context-v1-client-protocol.h
    wayland-scanner private-code "$xml" security-context-v1-protocol.c
    $CC -std=c11 -O2 -Wall -Wextra -Werror -I. \
      ${./wl-security-context.c} security-context-v1-protocol.c \
      $(pkg-config --cflags --libs wayland-client) \
      -o wl-security-context
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 wl-security-context $out/bin/wl-security-context
    runHook postInstall
  '';

  meta = {
    description = "Run a command behind a Wayland security-context socket";
    platforms = lib.platforms.linux;
    mainProgram = "wl-security-context";
  };
}
