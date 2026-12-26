{
  lib,
  stdenvNoCC,
  bash,
  python3,
  makeWrapper,
  coreutils,
  gawk,
  gnugrep,
  gnused,
  shadow,
}:
let
  programs = ../ulu-packages/ulu-root-programs/bin;
  optionalPrograms = ../ulu-packages/ulu-optional-programs/bin;

  installScripts =
    pname: files:
    stdenvNoCC.mkDerivation {
      inherit pname;
      version = "0-unstable";
      dontUnpack = true;
      buildInputs = [
        bash
        python3
      ];
      installPhase = ''
        runHook preInstall
        ${lib.concatStrings (
          lib.mapAttrsToList (name: src: ''
            install -D -m 755 ${src} $out/bin/${name}
          '') files
        )}
        runHook postInstall
      '';
      meta.platforms = lib.platforms.linux;
    };
in
{
  # The commands that need pacman, xbps, apt or a writable /etc have NixOS versions in ./bin
  ulu-programs = installScripts "ulu-programs" (
    lib.genAttrs [ "av" "errors" "ks" "meta" "p" "stalk" ] (n: programs + "/${n}")
    // lib.mapAttrs (n: _: ./bin + "/${n}") (builtins.readDir ./bin)
  );

  ulu-optional-programs = installScripts "ulu-optional-programs" (
    lib.genAttrs [
      "alarm"
      "compare-objects"
      "fix-xfs"
      "regedit"
      "timed-shutdown"
      "timer"
      "tools"
      "winedir"
    ] (n: optionalPrograms + "/${n}")
  );

  ulu-crt = stdenvNoCC.mkDerivation {
    pname = "ulu-crt";
    version = "0-unstable";
    src = ../ulu-packages/ulu-optional-crt;
    nativeBuildInputs = [ makeWrapper ];
    buildInputs = [ bash ];
    installPhase = ''
      runHook preInstall
      mkdir -p $out/etc/xdg $out/lib $out/share
      install -D -m 755 -t $out/bin bin/crt-{brightness,display,login,session}
      cp -r etc/xdg/autostart $out/etc/xdg/
      cp -r usr/lib/ulu-crt $out/lib/
      cp -r usr/share/applications $out/share/
      install -D -m 644 etc/profile.d/crt-startx.sh $out/share/ulu-crt/crt-startx.sh
      find $out -type f -exec sed -i -e "s|/usr/lib/ulu-crt|$out/lib/ulu-crt|g" -e "s|/bin/crt-|$out/bin/crt-|g" {} +
      wrapProgram $out/bin/crt-login --prefix PATH : ${
        lib.makeBinPath [
          coreutils
          gawk
          gnugrep
          gnused
          (python3.withPackages (p: [ p.python-pam ]))
          shadow
        ]
      }
      runHook postInstall
    '';
    meta.platforms = lib.platforms.linux;
  };
}
