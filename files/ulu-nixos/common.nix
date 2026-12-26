{
  config,
  lib,
  pkgs,
}:
let
  cfg = config.ulu;
  parse = import ./parsers.nix { inherit lib; };
  root = ../ulu-packages;
in
{
  inherit cfg parse root;
  uluPkgs = pkgs.callPackage ./packages.nix { };

  # Beats the mkDefault values of nixpkgs, loses to anything set in the user's own configuration
  uluDefault = lib.mkOverride 900;

  main = root + "/ulu-root-main/etc";
  laptop = root + "/ulu-root-laptop/etc";
  nvidia = root + "/ulu-nvidia-patch/etc";

  isLaptop = lib.hasSuffix "-laptop" cfg.variant;
  isNvidia = cfg.variant == "nvidia-desktop";
  lsmOff = lib.elem cfg.preset [
    "performance"
    "amd"
    "llm"
  ];

  # ulu-sync puts the tools it pulls in bin
  toolDir = "/var/lib/ulu";

  # Packages by name. One that nixpkgs removed or marked broken is reported instead of failing the build
  findPackages =
    names:
    let
      get = n: lib.attrByPath (lib.splitString "." n) null pkgs;
      usable = n: (builtins.tryEval (get n != null && builtins.isString (get n).drvPath)).success && get n != null;
      split = lib.partition usable names;
    in
    {
      packages = map get split.right;
      missing = split.wrong;
    };
}
