{
  description = "HP OMEN 16-c0xxx S5 dGPU power-off fix";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }: let
    system = "x86_64-linux";
    pkgs = import nixpkgs { inherit system; };
  in {
    packages.${system}.default =
      pkgs.linuxPackages_latest.callPackage ./nix/package.nix { };

    nixosModules.default = { config, ... }: {
      boot.extraModulePackages = [
        (config.boot.kernelPackages.callPackage ./nix/package.nix { })
      ];
      boot.kernelModules = [ "omen_boco_s5_quirk" ];
    };
  };
}
