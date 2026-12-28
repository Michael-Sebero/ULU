# The parts of ULU that the installer pulls from other repositories, `optional` and the hardening script
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkIf
    mkMerge
    mkOption
    optionals
    types
    ;
  inherit (import ./common.nix { inherit config lib pkgs; })
    cfg
    findPackages
    isLaptop
    lsmOff
    parse
    root
    toolDir
    uluDefault
    uluPkgs
    ;

  mkFlag =
    default: description:
    mkOption {
      type = types.bool;
      inherit default description;
    };

  hasUser = cfg.user != null;
  userHome = config.users.users.${cfg.user}.home;

  # The same lists the other distros install from
  bashArray =
    file: name:
    map (e: lib.splitString ":" (lib.removePrefix "\"" (lib.removeSuffix "\"" (lib.trim e)))) (
      lib.filter (l: lib.trim l != "") (
        lib.splitString "\n" (parse.section file "\n${name}=(\n" "\n)")
      )
    );
  optionalScript = root + "/ulu-root-programs/bin/optional";
  syncLine =
    dir: owner: tool:
    "${dir} ${owner} ${lib.concatStringsSep " " tool}\n";
  systemTools =
    lib.filter (t: lib.head t != "Linux-Hardening-Script") (
      bashArray ../ulu-installer/installer.sh "ULU_EXTERNAL_TOOLS"
    )
    ++ optionals cfg.optionalPrograms (bashArray optionalScript "ULU_BIN_TOOLS");

  toolPython = pkgs.python3.withPackages (
    p: with p; [
      beautifulsoup4
      brotli
      librosa
      matplotlib
      mutagen
      numpy
      piexif
      pillow
      pyaudio
      pymupdf
      pytesseract
      python-dateutil
      python-magic
      requests
      scipy
      sounddevice
      soundfile
      tkinter
      tqdm
      websockets
      xlib
    ]
  );

  emulators = findPackages [
    "desmume"
    "dolphin-emu"
    "fceux"
    "mupen64plus"
    "pcsx2"
    "retroarch"
    "rpcs3"
    "snes9x-gtk"
    "stella"
    "xemu"
  ];

  personal = findPackages (
    personalNames
    ++ optionals cfg.libreoffice [ "libreoffice" ]
    ++ optionals cfg.githubDesktop [ "github-desktop" ]
  );
  personalNames = [
    "alsa-utils"
    "bleachbit"
    "btrfs-progs"
    "element-desktop"
    "font-manager"
    "freetube"
    "gimp"
    "gparted"
    "gpu-screen-recorder-gtk"
    "gsmartcontrol"
    "haruna"
    "hydralauncher"
    "kdePackages.akregator"
    "kdePackages.ark"
    "kdePackages.kate"
    "kdePackages.kcalc"
    "kdePackages.kimageformats"
    "kdePackages.konsole"
    "kdePackages.okular"
    "librewolf"
    "mangohud"
    "miniupnpc"
    "nicotine-plus"
    "p7zip"
    "picard"
    "pipx"
    "prismlauncher"
    "qbittorrent"
    "songrec"
    "tauon"
    "tenacity"
    "testdisk"
    "thunderbird"
    "tmux"
    "zip"
  ];

  rareFilesystems = lib.subtractLists (map (f: f.fsType) (lib.attrValues config.fileSystems)) [
    "adfs"
    "affs"
    "befs"
    "bfs"
    "cramfs"
    "efs"
    "freevxfs"
    "gfs2"
    "hfs"
    "hfsplus"
    "hpfs"
    "jffs2"
    "jfs"
    "minix"
    "nilfs2"
    "ocfs2"
    "omfs"
    "qnx4"
    "qnx6"
    "reiserfs"
    "sysv"
    "ufs"
  ];
  rareProtocols = [
    "af_802154"
    "appletalk"
    "atm"
    "ax25"
    "can"
    "dccp"
    "decnet"
    "econet"
    "ipx"
    "n-hdlc"
    "netrom"
    "p8022"
    "p8023"
    "psnap"
    "rds"
    "rose"
    "sctp"
    "tipc"
    "x25"
  ];
  banner = ''
    +---------------------------------------------------------------+
    | WARNING: Unauthorized access to this system is prohibited.    |
    | All connections are logged and monitored. Disconnect          |
    | IMMEDIATELY if you are not an authorized user!                |
    +---------------------------------------------------------------+
  '';
  faillock = "${config.security.pam.package}/lib/security/pam_faillock.so";
  faillockSettings = {
    deny = 5;
    fail_interval = 900;
    unlock_time = 900;
  };
in
{
  options.ulu = {
    externalTools = mkFlag true "Pull Steal, Package Dictionary, SCX-IMPERATOR, SCX-AURA and Ephemeral Overlay from their repositories at the first boot. `ulu-sync` and `upgrade` pull the newest versions.";
    hardening = mkOption {
      type = types.bool;
      default = !lsmOff;
      defaultText = lib.literalMD "`true`, unless the preset is `performance`, `amd` or `llm`";
      description = "The measures of the Linux Hardening Script.";
    };
    ephemeralOverlay = mkFlag false "Ephemeral Overlay: /var/log, /var/tmp and ~/.cache in RAM. /etc and /var/cache stay on disk.";
    kernelV3 = mkFlag false "Compile the XanMod kernel for x86-64-v3. No binary cache has it, so every kernel update is built on this machine.";
    limine = mkFlag false "Limine as the boot loader, for UEFI systems.";
    zfs = mkFlag false "ZFS support. Uses the LTS kernel, because ZFS lags behind new kernels.";
    swapSize = mkOption {
      type = types.ints.unsigned;
      default = 0;
      example = 20;
      description = "Size of /swapfile in GiB, 0 for none.";
    };
    audio = mkFlag false "High quality PipeWire configuration for 32-bit/768kHz devices.";
    emulators = mkFlag false "Game console emulators.";
    personalPackages = mkFlag false "The personal package list of `optional`.";
    libreoffice = mkFlag false "LibreOffice, installed with `personalPackages`.";
    githubDesktop = mkFlag false "GitHub Desktop, installed with `personalPackages`.";
    dotfiles = mkFlag false "Copy ULU's dotfiles to the home directory of `ulu.user` once. Existing files are kept.";
    lact = mkFlag false "LACT for GPU overclocking and undervolting.";
    crt = {
      enable = mkFlag false "XFCE on a CRT, with a terminal login on tty1 instead of a display manager.";
      monitor = mkOption {
        type = types.enum [
          "hp-a4032a"
          "sony-hmd-a400"
        ];
        default = "hp-a4032a";
        description = "Initial monitor profile. It can be changed in the login's Settings, which also has a custom profile.";
      };
      setting = mkOption {
        type = types.enum [
          "recommended"
          "max"
          "lowest"
        ];
        default = "recommended";
        description = "Initial resolution and refresh rate.";
      };
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      assertions = [
        {
          assertion = cfg.dotfiles -> hasUser;
          message = "ulu.dotfiles needs ulu.user.";
        }
        {
          assertion = cfg.zfs -> !cfg.kernelV3;
          message = "ulu.zfs uses the LTS kernel and can't be combined with ulu.kernelV3.";
        }
      ];

      # Prebuilt binaries and scripts that start with #!/bin/bash work as they are
      programs.nix-ld = {
        enable = uluDefault true;
        libraries = [ pkgs.elfutils ];
      };
      systemd.tmpfiles.rules = [ "L+ /bin/bash - - - - /run/current-system/sw/bin/bash" ];

      boot.kernelPackages = uluDefault (
        if cfg.zfs then
          pkgs.linuxPackages
        else if isLaptop && !cfg.kernelV3 then
          pkgs.linuxPackages_latest
        else
          pkgs.linuxPackages_xanmod_latest
      );
    }

    (mkIf cfg.externalTools {
      environment.etc."ulu/sync.conf".text =
        lib.concatMapStrings (syncLine "${toolDir}/bin" "root") systemTools
        + lib.optionalString (cfg.optionalPrograms && hasUser) (
          lib.concatMapStrings (syncLine "${userHome}/Tools" cfg.user) (
            bashArray optionalScript "ULU_USER_TOOLS"
          )
        );
      environment.extraInit = ''
        export PATH="$PATH:${toolDir}/bin"
      '';
      environment.systemPackages = [ pkgs.which ];
      systemd.services.ulu-sync = {
        description = "Pull missing ULU tools";
        wantedBy = [ "multi-user.target" ];
        after = [
          "NetworkManager.service"
          "local-fs.target"
        ];
        restartTriggers = [ config.environment.etc."ulu/sync.conf".source ];
        path = with pkgs; [
          coreutils
          git
          networkmanager
          util-linux
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          TimeoutStartSec = 600;
        };
        # Waits for the network only when a tool has to be pulled
        script = ''
          while read -r dir _ _ file; do
            [ -e "$dir/$file" ] && continue
            nm-online -q -t 30 || true
            exec ${uluPkgs.ulu-programs}/bin/ulu-sync --missing
          done < /etc/ulu/sync.conf
        '';
      };
    })

    (mkIf cfg.ephemeralOverlay {
      systemd.services.ulu-ephemeral-overlay = {
        description = "Ephemeral Overlay";
        wantedBy = [ "multi-user.target" ];
        after = [ "ulu-sync.service" ];
        restartIfChanged = false;
        unitConfig.ConditionPathExists = "${toolDir}/bin/ephemeral-overlay";
        path = with pkgs; [
          attr
          coreutils
          findutils
          gawk
          gnugrep
          gnused
          inotify-tools
          kmod
          procps
          rsync
          util-linux
        ];
        serviceConfig = {
          RuntimeDirectory = "ulu";
          TimeoutStopSec = 600;
          KillMode = "mixed";
        };
        # NixOS generates /etc, and services keep private directories in /var/cache
        script = ''
          sed -e '/^\(OVERLAY\|EAGER_SYNC\)_DIRS=(/,/^)/{/"\/etc"/d}' \
              -e 's/^BIND_MOUNTED_VAR_CACHE=.*/BIND_MOUNTED_VAR_CACHE=()/' \
              -e 's/if mount_tmpfs \/var\/cache /if false \&\& mount_tmpfs \/var\/cache /' \
              ${toolDir}/bin/ephemeral-overlay > /run/ulu/ephemeral-overlay
          exec ${pkgs.bash}/bin/bash /run/ulu/ephemeral-overlay > /dev/null
        '';
      };
    })

    (mkIf cfg.hardening {
      boot.extraModprobeConfig = lib.concatMapStrings (m: "install ${m} ${pkgs.coreutils}/bin/false\n") (
        rareFilesystems ++ rareProtocols
      );
      boot.blacklistedKernelModules = [
        "firewire-core"
        "firewire-net"
        "firewire-ohci"
        "firewire-sbp2"
        "firewire-serial"
      ];
      security.pam.loginLimits = [
        {
          domain = "*";
          type = "hard";
          item = "core";
          value = "0";
        }
      ];
      security.loginDefs.settings = {
        UMASK = uluDefault "027";
        PASS_MAX_DAYS = uluDefault 99998;
        PASS_MIN_DAYS = uluDefault 1;
        YESCRYPT_COST_FACTOR = uluDefault 8;
      };
      environment.interactiveShellInit = ''
        export HISTCONTROL=ignoreboth
        if [ "$(id -u)" -eq 0 ] || [ -n "''${SSH_CONNECTION:-}" ] || tty 2>/dev/null | grep -q '^/dev/tty[0-9]'; then
          case $(readonly -p) in
            *' TMOUT'[=\ ]*) ;;
            *) TMOUT=1800; readonly TMOUT; export TMOUT ;;
          esac
        fi
      '';

      # Five failures in 15 minutes lock the account for 15 minutes
      systemd.tmpfiles.rules = [ "d /run/faillock 0755 root root -" ];
      security.pam.services =
        lib.genAttrs
          [
            "doas"
            "login"
            "su"
            "sudo"
          ]
          (
            name:
            let
              inherit (config.security.pam.services.${name}) rules;
            in
            {
              rules.auth = {
                ulu-faillock-preauth = {
                  order = rules.auth.rootok.order + 10;
                  control = "required";
                  modulePath = faillock;
                  settings = faillockSettings // {
                    preauth = true;
                  };
                };
                ulu-faillock-authfail = {
                  order = rules.auth.deny.order - 10;
                  control = "[default=die]";
                  modulePath = faillock;
                  settings = faillockSettings // {
                    authfail = true;
                  };
                };
              };
              rules.account.ulu-faillock = {
                order = rules.account.unix.order - 10;
                control = "required";
                modulePath = faillock;
                settings = faillockSettings;
              };
            }
          )
        // {
          passwd.rules.password = {
            ulu-pwquality = {
              order = config.security.pam.services.passwd.rules.password.unix.order - 10;
              control = "requisite";
              modulePath = "${pkgs.libpwquality.lib}/lib/security/pam_pwquality.so";
              settings = {
                minlen = 12;
                retry = 3;
              };
            };
            unix.settings = {
              rounds = 8;
              use_authtok = true;
            };
          };
        };

      networking.networkmanager.connectionConfig = {
        "ipv4.dhcp-client-id" = uluDefault "mac";
        "ipv6.ip6-privacy" = uluDefault 2;
      };
      programs.ssh.extraConfig = ''
        Host *
          HashKnownHosts yes
          ForwardAgent no
          ForwardX11 no
      '';
      services.openssh.settings = {
        MaxSessions = uluDefault 4;
        LoginGraceTime = uluDefault 30;
        Banner = uluDefault "/etc/issue.net";
      };
      environment.etc."issue.net".text = banner;
      environment.etc.issue = uluDefault { text = banner; };
    })

    (mkIf cfg.hardening {
      # nixpkgs adds a second faillock line to su
      security.pam.services.su.logFailures = lib.mkForce false;
    })

    (mkIf (cfg.hardening && hasUser) {
      security.pam.services.su.requireWheel = uluDefault true;
      users.users.${cfg.user}.extraGroups = [ "wheel" ];
    })

    (mkIf cfg.kernelV3 {
      boot.kernelPatches = [
        {
          name = "x86-64-v3";
          patch = null;
          structuredExtraConfig = {
            GENERIC_CPU = lib.kernel.yes;
            X86_64_VERSION = lib.kernel.freeform "3";
          };
        }
      ];
    })

    (mkIf cfg.limine {
      boot.loader = {
        limine.enable = true;
        systemd-boot.enable = lib.mkForce false;
        grub.enable = lib.mkForce false;
      };
    })

    (mkIf cfg.zfs {
      boot.supportedFilesystems.zfs = true;
      networking.hostId = uluDefault (
        builtins.substring 0 8 (builtins.hashString "sha256" config.networking.hostName)
      );
    })

    (mkIf (cfg.swapSize > 0) {
      swapDevices = [
        {
          device = "/swapfile";
          size = cfg.swapSize * 1024;
        }
      ];
    })

    (mkIf cfg.audio {
      services.pipewire.configPackages = [
        (pkgs.runCommandLocal "ulu-pipewire" { } ''
          install -D -m 644 -t $out/share/pipewire/pipewire.conf.d ${root}/ulu-optional-audio/.config/pipewire/pipewire.conf.d/*
        '')
      ];
      services.pipewire.wireplumber.configPackages = [
        (pkgs.runCommandLocal "ulu-wireplumber" { } ''
          install -D -m 644 -t $out/share/wireplumber/wireplumber.conf.d ${root}/ulu-optional-audio/.config/wireplumber/wireplumber.conf.d/*
        '')
      ];
    })

    {
      environment.systemPackages =
        if cfg.optionalPrograms then
          [
            uluPkgs.ulu-optional-programs
            pkgs.alsa-utils
            toolPython
          ]
        else
          [ pkgs.python3 ];
    }

    (mkIf cfg.emulators {
      environment.systemPackages = emulators.packages;
      warnings = map (n: "ULU: nixpkgs has no usable ${n}, it was left out.") emulators.missing;
    })

    (mkIf cfg.personalPackages {
      environment.systemPackages = personal.packages ++ [ pkgs.pipewire.jack ];
      warnings = map (n: "ULU: nixpkgs has no usable ${n}, it was left out.") personal.missing;
      fonts.packages = [
        pkgs.noto-fonts-cjk-sans
        pkgs.noto-fonts-color-emoji
      ];
    })

    (mkIf cfg.lact {
      services.lact.enable = uluDefault true;
    })

    (mkIf (cfg.dotfiles && hasUser) {
      systemd.services.ulu-dotfiles = {
        description = "Copy ULU's dotfiles";
        wantedBy = [ "multi-user.target" ];
        after = [ "local-fs.target" ];
        unitConfig = {
          ConditionPathExists = "!${userHome}/.local/state/ulu-dotfiles";
          RequiresMountsFor = userHome;
        };
        serviceConfig = {
          Type = "oneshot";
          User = cfg.user;
        };
        script = ''
          cd ${root}/ulu-optional-dotfiles
          find . -type f -print0 | while IFS= read -r -d "" f; do
            [ -e "${userHome}/$f" ] || install -D -m 644 "$f" "${userHome}/$f"
          done
          install -D -m 644 /dev/null ${userHome}/.local/state/ulu-dotfiles
        '';
      };
    })

    (mkIf cfg.crt.enable {
      services.xserver = {
        enable = true;
        desktopManager.xfce.enable = true;
        displayManager.lightdm.enable = false;
        displayManager.startx.enable = true;
      };
      boot.kernelParams = [ "video=1024x768@60" ];
      environment.systemPackages = with pkgs; [
        uluPkgs.ulu-crt
        libnotify
        xrandr
        xset
        yad
      ];
      environment.loginShellInit = "source ${uluPkgs.ulu-crt}/share/ulu-crt/crt-startx.sh";
      # The login menu saves its settings to crt.conf
      systemd.tmpfiles.rules = [
        "d /etc/crt 0755 root root -"
        "f /etc/crt/enabled 0644 root root -"
        "C /etc/crt/crt.conf 0644 root root - ${pkgs.writeText "crt.conf" ''
          USERNAME=${lib.optionalString hasUser cfg.user}
          MONITOR=${cfg.crt.monitor}
          SETTING=${cfg.crt.setting}
        ''}"
      ];
      systemd.services."getty@tty1" = {
        overrideStrategy = "asDropin";
        wantedBy = [ "getty.target" ];
        serviceConfig.ExecStart = [
          ""
          "@${pkgs.util-linux}/sbin/agetty agetty -n -l ${uluPkgs.ulu-crt}/bin/crt-login --noclear %I $TERM"
        ];
      };
    })
  ]);
}
