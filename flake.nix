{
  description = "ULU for NixOS: gaming, low-latency and security configuration";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { self, nixpkgs }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      nixosModules.default = ./files/ulu-nixos;
      nixosModules.ulu = self.nixosModules.default;

      packages.x86_64-linux = {
        inherit (pkgs.callPackage ./files/ulu-nixos/packages.nix { })
          ulu-crt
          ulu-optional-programs
          ulu-programs
          ;
      };
    };
}
