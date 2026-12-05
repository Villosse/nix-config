{
  lib,
  stdenv,
  pkgs,
}:
with pkgs;
  stdenv.mkDerivation {
    name = "control_modules";

    src = ./.;

    nativeBuildInputs = [
      autoreconfHook
    ];

    buildInputs = [
      autoconf-archive
    ];

    meta = with lib; {
      platforms = platforms.linux;
    };
  }
