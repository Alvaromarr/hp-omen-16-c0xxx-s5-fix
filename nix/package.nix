{ lib, stdenv, kernel }:

stdenv.mkDerivation {
  pname = "omen-s5-fix";
  version = "0.1.0";

  src = lib.cleanSourceWith {
    src = ../.;
    filter = path: type:
      let
        base = baseNameOf (toString path);
      in
        type == "directory" || base == "Makefile" || base == "omen_boco_s5_quirk.c";
  };

  nativeBuildInputs = kernel.moduleBuildDependencies;

  makeFlags = [
    "KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
    "KVERSION=${kernel.modDirVersion}"
  ];

  installPhase = ''
    runHook preInstall
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build \
      M=$PWD \
      INSTALL_MOD_PATH=$out \
      modules_install
    runHook postInstall
  '';

  meta = with lib; {
    description = "S5 dGPU power-off fix for HP OMEN 16-c0xxx (board 8902)";
    license = licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
  };
}
