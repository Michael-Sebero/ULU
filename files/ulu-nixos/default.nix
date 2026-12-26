# ULU as a NixOS module. Values come from files/ulu-packages wherever the format allows it.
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

  common = import ./common.nix { inherit config lib pkgs; };
  inherit (common)
    cfg
    isLaptop
    isNvidia
    laptop
    lsmOff
    main
    nvidia
    parse
    root
    toolDir
    uluDefault
    uluPkgs
    ;
  hasPreset = p: cfg.preset == p;

  sysctlFile =
    if hasPreset "performance" || hasPreset "amd" then
      root + "/ulu-optional-performance/etc/sysctl.conf"
    else if hasPreset "llm" then
      root + "/ulu-optional-llm/etc/sysctl.conf"
    else if hasPreset "server" then
      root + "/ulu-optional-server/etc/sysctl.conf"
    else if isLaptop then
      laptop + "/sysctl.conf"
    else
      main + "/sysctl.conf";

  grubFile =
    if lsmOff then
      root + "/ulu-optional-${cfg.preset}/etc/default/grub"
    else if isLaptop then
      laptop + "/default/grub"
    else if isNvidia then
      nvidia + "/default/grub"
    else
      main + "/default/grub";

  # NixOS writes loglevel, lsm and the root mount options itself, and console=tty2 would hide a LUKS prompt
  keepParam =
    p:
    !(lib.any (prefix: lib.hasPrefix prefix p) [
      "loglevel="
      "rootflags="
      "console="
    ])
    && (!lib.hasPrefix "lsm=" p || p == "lsm=none");

  networkManager = parse.ini (main + "/NetworkManager/NetworkManager.conf");
  dnscrypt = builtins.fromTOML (builtins.readFile (main + "/dnscrypt-proxy/dnscrypt-proxy.toml"));
  sshd = parse.spaced (main + "/ssh/sshd_config");
  jail = parse.ini (main + "/fail2ban/jail.local");
  sshPorts = map toString config.services.openssh.ports;
  firewallBackend = config.networking.firewall.backend;

  mainRc = main + "/rc.local";
  laptopRc = laptop + "/rc.local";
  zramMarker = "\n# Memory Management: Compressed RAM Device Configuration\n";
  schedulerMarker = "\n    # Process Scheduling: Performance Scheduler Initialization\n";
  tuneScript =
    if isLaptop then
      parse.section laptopRc zramMarker "\n\n# Kernel Parameters"
    else
      ''
        ${parse.section mainRc zramMarker "\n\n# Kernel Parameters"}
        setup_zram &
        ${parse.section mainRc "\n# GPU Performance Optimization\n" schedulerMarker}
        } &
      '';
  schedulerScript =
    if isLaptop then
      parse.section laptopRc "\n# Process Scheduling: Power-Efficient Scheduler Initialization\n"
        "\n\n# Security: Hardening Script"
    else
      parse.section mainRc schedulerMarker "\n} &";
in
{
  imports = [ ./features.nix ];

  options.ulu = {
    enable = lib.mkEnableOption "ULU";

    variant = mkOption {
      type = types.enum [
        "amd-desktop"
        "amd-laptop"
        "intel-desktop"
        "intel-laptop"
        "nvidia-desktop"
      ];
      example = "amd-desktop";
      description = "Hardware variant, the same five the installer offers on other distros.";
    };

    user = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "alice";
      description = "User added to the gamemode, realtime, networkmanager, video and render groups.";
    };

    preset = mkOption {
      type = types.nullOr (
        types.enum [
          "performance"
          "amd"
          "llm"
          "server"
        ]
      );
      default = null;
      description = "Workload preset, the NixOS counterpart of the `optional` command. All but `server` turn off security features.";
    };

    nvidiaDriver = mkOption {
      type = types.enum [
        "open"
        "580"
        "nouveau"
      ];
      default = "open";
      description = "Driver for the nvidia-desktop variant: `open` for Turing and newer, `580` for Maxwell to Volta, `nouveau` for older cards.";
    };

    lunarLake = mkOption {
      type = types.bool;
      default = false;
      description = "Arc Xe2 compute, VA-API and NPU support for Intel Core Ultra 200V laptops.";
    };

    scheduler = mkOption {
      type = types.bool;
      default = !config.services.scx-loader.enable;
      defaultText = lib.literalExpression "!config.services.scx-loader.enable";
      description = "Start ULU's sched_ext scheduler at boot.";
    };

    gaming = mkOption {
      type = types.bool;
      default = true;
      description = "Steam, Wine, GameMode, Gamescope and MangoHud, with Proton GE on desktops.";
    };

    randomizeMachineId = mkOption {
      type = types.bool;
      default = true;
      description = "Write a new machine ID at every shutdown.";
    };

    openWebPorts = mkOption {
      type = types.bool;
      default = true;
      description = "Open TCP ports 80 and 443, as ULU's UFW rules do.";
    };

    optionalPrograms = mkOption {
      type = types.bool;
      default = false;
      description = "ULU's optional programs, Game Focus and, in ~/Tools of `ulu.user`, the Python tools.";
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      assertions = [
        {
          assertion = pkgs.stdenv.hostPlatform.isx86_64;
          message = "ULU supports x86_64 only.";
        }
        {
          assertion = cfg.lunarLake -> cfg.variant == "intel-laptop";
          message = "ulu.lunarLake needs ulu.variant = \"intel-laptop\".";
        }
      ];

      nixpkgs.config.allowUnfree = true;

      ### KERNEL ###

      boot.kernelParams = lib.filter keepParam (parse.kernelParams grubFile);
      boot.consoleLogLevel = uluDefault 0;
      boot.kernelModules = [
        "ntsync"
        "tcp_bbr"
      ];
      boot.extraModprobeConfig = builtins.readFile (main + "/modprobe.d/audio-powersave.conf");
      boot.kernel.sysctl = lib.mapAttrs (_: uluDefault) (
        parse.sysctl sysctlFile
        // {
          "kernel.core_pattern" = "|${pkgs.coreutils}/bin/false";
        }
      );
      systemd.coredump.enable = uluDefault false;
      hardware.enableRedistributableFirmware = uluDefault true;

      fileSystems."/".options = mkIf (lib.elem config.fileSystems."/".fsType [
        "ext4"
        "xfs"
        "btrfs"
        "f2fs"
      ]) [
        "noatime"
        "lazytime"
      ];

      ### ZRAM, SCHEDULER AND GPU TUNING (sections of rc.local) ###

      zramSwap.enable = uluDefault false;
      systemd.services.ulu-tune = {
        description = "ULU zram and GPU tuning";
        wantedBy = [ "multi-user.target" ];
        after = [
          "systemd-sysctl.service"
          "systemd-modules-load.service"
        ];
        restartIfChanged = false;
        path = with pkgs; [
          coreutils
          gawk
          gnugrep
          gnused
          kmod
          procps
          util-linux
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = pkgs.writeShellScript "ulu-tune" tuneScript;
        };
      };
      systemd.services.ulu-scheduler = mkIf cfg.scheduler {
        description = "ULU sched_ext scheduler";
        wantedBy = [ "multi-user.target" ];
        after = [ "ulu-sync.service" ];
        restartIfChanged = false;
        path = [
          toolDir
          pkgs.coreutils
          pkgs.scx.rustscheds
          pkgs.util-linux
        ];
        environment = {
          NIX_LD = "/run/current-system/sw/share/nix-ld/lib/ld.so";
          NIX_LD_LIBRARY_PATH = "/run/current-system/sw/share/nix-ld/lib";
        };
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = pkgs.writeShellScript "ulu-scheduler" schedulerScript;
        };
      };

      boot.tmp = {
        useTmpfs = uluDefault true;
        tmpfsSize = uluDefault "5G";
      };
      nix.settings.experimental-features = [
        "nix-command"
        "flakes"
      ];

      ### DEVICES ###

      services.udev.extraRules =
        lib.replaceStrings [ "/usr/sbin/hdparm" ] [ "${pkgs.hdparm}/bin/hdparm" ]
          (
            lib.concatMapStringsSep "\n" (f: builtins.readFile (main + "/udev/rules.d/${f}")) [
              "50-sata-link-power.rules"
              "60-ssd-io-scheduler.rules"
              "69-hdd-power.rules"
              "91-usb-no-autosuspend.rules"
              "99-udisks2-noatime.rules"
            ]
          );
      services.fstrim.enable = uluDefault true;
      services.fwupd.enable = uluDefault true;
      services.power-profiles-daemon.enable = uluDefault false;
      hardware.graphics = {
        enable = uluDefault true;
        enable32Bit = uluDefault true;
      };

      ### MEMORY ###

      services.earlyoom = {
        enable = uluDefault true;
        freeMemThreshold = uluDefault 15;
        freeSwapThreshold = uluDefault 5;
        reportInterval = uluDefault 60;
        # Wrapped programs run as .name-wrapped, cut to 15 characters
        extraArgs = [
          "--avoid"
          "^\\.?(init|systemd|Xorg|Xwayland|sshd|firefox|wayfire|sway|kwin_wayland|kwin_x11|plasmashell|mutter|weston)(-w[a-z]*)?$"
        ];
      };

      ### LOGGING ###

      services.journald.settings.Journal = {
        Storage = uluDefault "persistent";
        SystemMaxUse = uluDefault "50M";
        RuntimeMaxUse = uluDefault "50M";
        SyncIntervalSec = uluDefault "5s";
      };

      ### SECURITY ###

      security.apparmor.enable = uluDefault (!lsmOff);
      security.doas = {
        enable = uluDefault true;
        extraRules = [
          {
            groups = [ "wheel" ];
            persist = true;
          }
        ];
      };
      environment.loginShellInit = "umask 027";
      security.rtkit.enable = uluDefault true;
      # NixOS has no option for rttime
      security.pam.loginLimits = lib.filter (l: l.item != "rttime") (
        parse.limits (
          if hasPreset "llm" then
            root + "/ulu-optional-llm/etc/security/limits.conf"
          else
            main + "/security/limits.conf"
        )
        ++ parse.limits (main + "/security/limits.d/10-gamemode.conf")
        ++ parse.limits (main + "/security/limits.d/99-realtime-privileges.conf")
      );
      services.clamav.updater.enable = uluDefault true;

      ### NETWORK ###

      networking.networkmanager = {
        enable = uluDefault true;
        dns = uluDefault "none";
        dhcp = uluDefault networkManager.main.dhcp;
        ethernet.macAddress = uluDefault networkManager.connection."ethernet.cloned-mac-address";
        wifi.macAddress = uluDefault networkManager.connection."wifi.cloned-mac-address";
        wifi.scanRandMacAddress = uluDefault true;
        connectionConfig = lib.mapAttrs (_: uluDefault) (
          removeAttrs networkManager.connection [
            "ethernet.cloned-mac-address"
            "wifi.cloned-mac-address"
          ]
        );
        settings.main.hostname-mode = uluDefault networkManager.main.hostname-mode;
      };

      services.dnscrypt-proxy = {
        enable = uluDefault true;
        upstreamDefaults = uluDefault false;
        # Logs go to the journal, the service sandbox has no syslog socket
        settings = lib.mapAttrs (_: uluDefault) (
          removeAttrs dnscrypt [ "log_file" ] // { use_syslog = false; }
        );
      };
      services.dnsmasq = {
        enable = uluDefault true;
        resolveLocalQueries = uluDefault false;
        settings = lib.mapAttrs (_: uluDefault) {
          no-resolv = true;
          server = [ "127.0.0.1#5300" ];
          proxy-dnssec = true;
          listen-address = "127.0.0.1";
          bind-interfaces = true;
          port = 53;
          no-hosts = true;
          domain-needed = true;
          bogus-priv = true;
          cache-size = 1000;
        };
      };
      services.resolved.enable = uluDefault false;
      networking.resolvconf.enable = uluDefault false;
      environment.etc."resolv.conf".source = uluDefault (main + "/resolv.conf");

      networking.firewall = {
        enable = uluDefault true;
        allowedTCPPorts = optionals cfg.openWebPorts [
          80
          443
        ];
      };

      ### DESKTOP ###

      services.pipewire = {
        enable = uluDefault true;
        alsa.enable = uluDefault true;
        alsa.support32Bit = uluDefault true;
        pulse.enable = uluDefault true;
      };
      services.flatpak.enable = uluDefault config.xdg.portal.enable;
      systemd.services.ulu-flathub = mkIf config.services.flatpak.enable {
        description = "Add the Flathub remotes";
        wantedBy = [ "multi-user.target" ];
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        path = [ config.services.flatpak.package ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          Restart = "on-failure";
          RestartSec = 30;
        };
        script = ''
          flatpak remote-add --system --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
          flatpak remote-add --system --if-not-exists flathub-beta https://flathub.org/beta-repo/flathub-beta.flatpakrepo
        '';
      };

      ### USERS AND PACKAGES ###

      users.groups = {
        gamemode = { };
        realtime = { };
      };
      users.users = mkIf (cfg.user != null) {
        ${cfg.user}.extraGroups = [
          "gamemode"
          "networkmanager"
          "realtime"
          "render"
          "video"
        ];
      };

      environment.systemPackages =
        (with pkgs; [
          ccache
          clamav
          dialog
          expect
          ffmpeg
          gallery-dl
          gawk
          git
          hdparm
          inotify-tools
          libva-utils
          lynis
          macchanger
          mimalloc
          mold
          parallel
          tesseract
          tree
          unrar
          vulkan-tools
          vulnix
          yt-dlp
        ])
        ++ [ uluPkgs.ulu-programs ];
    }

    (mkIf lsmOff {
      security.lsm = lib.mkForce [ ];
    })

    (mkIf (hasPreset "amd") {
      environment.sessionVariables = lib.mapAttrs (_: uluDefault) (
        removeAttrs (parse.keyValue (root + "/ulu-optional-amd/etc/environment")) [ "LANG" ]
      );
    })

    (mkIf cfg.randomizeMachineId {
      systemd.services.ulu-machine-id = {
        description = "New machine ID for the next boot";
        wantedBy = [ "multi-user.target" ];
        restartIfChanged = false;
        path = [
          pkgs.coreutils
          pkgs.dbus
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.coreutils}/bin/true";
          ExecStop = pkgs.writeShellScript "ulu-machine-id" ''
            ${parse.section mainRc "\n# Security: Randomize Machine ID\n" "\n\nif [ \"$1\" = stop ]"}
            randomize_machine_id
          '';
        };
      };
      # journald only trims the current machine ID's directory
      systemd.tmpfiles.rules = [ "e /var/log/journal - - - 14d" ];
    })

    (mkIf config.services.openssh.enable {
      warnings =
        optionals
          (
            !lib.any (u: lib.any (lib.hasInfix "ssh-mldsa44-ed25519") u.openssh.authorizedKeys.keys) (
              lib.attrValues config.users.users
            )
          )
          [
            "ULU: sshd only accepts ML-DSA keys and no user has one in openssh.authorizedKeys.keys. Remote logins stop working unless a key is in ~/.ssh/authorized_keys."
          ];
      services.openssh = {
        openFirewall = uluDefault (firewallBackend == "firewalld");
        hostKeys = uluDefault [
          {
            type = "mldsa44-ed25519";
            path = sshd.HostKey;
          }
        ];
        settings = lib.mapAttrs (_: uluDefault) (
          lib.mapAttrs
            (
              _: v:
              if v == "yes" then
                true
              else if v == "no" then
                false
              else
                v
            )
            (
              removeAttrs sshd [
                "Port"
                "HostKey"
                "Subsystem"
                "UseDNS"
                "MACs"
              ]
            )
          // {
            PermitRootLogin = sshd.PermitRootLogin;
            KexAlgorithms = lib.splitString "," sshd.KexAlgorithms;
            Ciphers = lib.splitString "," sshd.Ciphers;
            Macs = lib.splitString "," sshd.MACs;
          }
        );
      };

      # Rate limit of UFW's "limit" rule: 6 new connections in 30 seconds per address
      networking.firewall.extraCommands = mkIf (firewallBackend == "iptables") (
        lib.concatMapStrings (port: ''
          ip46tables -A nixos-fw -p tcp --dport ${port} -m conntrack --ctstate NEW -m recent --name ulu-ssh --set
          ip46tables -A nixos-fw -p tcp --dport ${port} -m conntrack --ctstate NEW -m recent --name ulu-ssh --update --seconds 30 --hitcount 6 -j nixos-fw-log-refuse
          ip46tables -A nixos-fw -p tcp --dport ${port} -j nixos-fw-accept
        '') sshPorts
      );
      networking.firewall.extraInputRules = mkIf (firewallBackend == "nftables") ''
        tcp dport { ${lib.concatStringsSep ", " sshPorts} } ct state new meter ulu-ssh4 { ip saddr limit rate over 12/minute burst 5 packets } drop
        tcp dport { ${lib.concatStringsSep ", " sshPorts} } ct state new meter ulu-ssh6 { ip6 saddr limit rate over 12/minute burst 5 packets } drop
        tcp dport { ${lib.concatStringsSep ", " sshPorts} } accept
      '';
    })

    (mkIf cfg.gaming {
      programs.steam = {
        enable = uluDefault true;
        protontricks.enable = uluDefault true;
        extraCompatPackages = optionals (!isLaptop) [ pkgs.proton-ge-bin ];
      };
      programs.gamescope.enable = uluDefault true;
      programs.gamemode = {
        enable = uluDefault true;
        settings = lib.mapAttrs (_: lib.mapAttrs (_: uluDefault)) (
          parse.ini ((if isNvidia then nvidia else main) + "/gamemode.ini")
        );
      };
      environment.systemPackages = [
        pkgs.mangohud
        pkgs.wineWow64Packages.staging
        pkgs.winetricks
      ];
    })

    (mkIf (!isLaptop) {
      powerManagement.cpuFreqGovernor = uluDefault "performance";
      services.fail2ban = {
        enable = uluDefault true;
        bantime = uluDefault jail.DEFAULT.bantime;
        maxretry = uluDefault (lib.toInt jail.DEFAULT.maxretry);
        jails = {
          DEFAULT.settings.findtime = uluDefault jail.DEFAULT.findtime;
          sshd = mkIf config.services.openssh.enable {
            settings = {
              bantime = uluDefault jail.sshd.bantime;
              findtime = uluDefault jail.sshd.findtime;
            };
          };
          recidive = { };
        };
      };
    })

    (mkIf isLaptop {
      services.tlp = {
        enable = uluDefault true;
        settings = lib.mapAttrs (_: uluDefault) (parse.keyValue (laptop + "/tlp.conf"));
      };
      hardware.bluetooth = {
        enable = uluDefault true;
        powerOnBoot = uluDefault false;
      };
      services.blueman.enable = uluDefault true;
      environment.systemPackages = [ pkgs.brightnessctl ];
    })

    (mkIf (isNvidia && cfg.nvidiaDriver != "nouveau") {
      services.xserver.videoDrivers = uluDefault [ "nvidia" ];
      hardware.nvidia = {
        open = uluDefault (cfg.nvidiaDriver == "open");
        branch = uluDefault (if cfg.nvidiaDriver == "580" then "legacy_580" else "stable");
        # NVreg_PreserveVideoMemoryAllocations needs the suspend and resume services
        powerManagement.enable = uluDefault true;
      };
      boot.extraModprobeConfig = builtins.readFile (nvidia + "/modprobe.d/nvidia.conf");
    })

    (mkIf cfg.lunarLake {
      hardware.cpu.intel.npu.enable = uluDefault true;
      hardware.graphics.extraPackages = with pkgs; [
        intel-compute-runtime
        intel-media-driver
        vpl-gpu-rt
      ];
      environment.systemPackages = [ pkgs.openvino ];
    })
  ]);
}
