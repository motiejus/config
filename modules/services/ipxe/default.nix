# A PXE boot server: an iPXE menu over TFTP, kernels over HTTP, root
# filesystems over NFS. Nothing runs until, for a wired <nic>:
#
#   systemctl start ipxe-proxy@<nic>   proxyDHCP beside the LAN's DHCP
#   systemctl start ipxe-router@<nic>  DHCP and NAT on <nic> as 10.14.143.1/24
#
# Stopping the unit undoes it, and ipxe.target goes with the last one.
# The router wants <nic> away from NetworkManager while it serves:
#
#   nmcli device set <nic> managed no    before starting
#   nmcli device set <nic> managed yes   after stopping
{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.mj.services.ipxe;
  addr = "10.14.143.1";
  subnet = "10.14.143.0/24";
  nm = config.networking.networkmanager;

  # The toolshed (hosts/toolshed) is served from its ISO's contents:
  # /iso on the toolshed itself, or the ISO file cfg.toolshed,
  # loop-mounted.
  isSelf = cfg.toolshed == null;
  media = if isSelf then "/iso" else "/srv/toolshed";

  # iPXE expands ${srv}, the boot server, from the DHCP or proxyDHCP reply.
  srv = "\${srv}";
  # As the toolshed's own kernelParams: serial too, tty0 the main console.
  console = "console=ttyS0,115200 console=tty0";

  debian = pkgs.mrescue-debian-xfce;
  live = "http://${srv}/boot/debian-xfce/live";
  toRam = "fetch=${live}/filesystem.squashfs";
  viaNfs = "netboot=nfs nfsroot=${srv}:/boot/debian-xfce";
  shell = "systemd.unit=multi-user.target";
  debianBoot = name: title: args: {
    item = "item debian-${name} Boot Debian Live ${debian.version} ${title}\n";
    entry = ''
      :debian-${name}
      kernel ${live}/vmlinuz boot=live components ${args} ${console} ''${cmdline} || goto menu
      initrd ${live}/initrd.img || goto menu
      boot || goto menu

    '';
  };
  debianBoots = lib.optionals cfg.debian [
    (debianBoot "shell-toram" "Shell to RAM (\${debian_size})" "${toRam} ${shell}")
    (debianBoot "shell-nfs" "Shell via NFS" "${viaNfs} ${shell}")
    (debianBoot "xfce-toram" "XFCE to RAM (\${debian_size})" toRam)
    (debianBoot "xfce-nfs" "XFCE via NFS" viaNfs)
  ];

  ipxeMenu = pkgs.writeText "boot.ipxe" ''
    #!ipxe

    # Ensure network is configured
    dhcp || echo DHCP failed, trying to continue anyway
    isset ''${proxydhcp/next-server} && set srv ''${proxydhcp/next-server} || set srv ''${next-server}
    # Sizes and the served ISO's version, when they can be fetched.
    set toolshed_version unavailable
    set toolshed_size ?
    set debian_size ?
    chain --autofree http://${srv}/boot/toolshed/info.ipxe ||

    :menu
    # Drops what a failed boot left, or the next entry gets it too.
    imgfree
    menu PXE Boot Menu
    item toolshed Boot Toolshed ''${toolshed_version} via NFS
    item toolshed-toram Boot Toolshed ''${toolshed_version} to RAM (''${toolshed_size})
    ${lib.concatMapStrings (b: b.item) debianBoots}item memtest Memtest86+ ${pkgs.memtest86plus.version}
    item netbootxyz Boot netboot.xyz (Alpine and more, needs internet)
    item shell iPXE Shell
    choose --default ${
      if cfg.debian then "debian-shell-toram" else "toolshed"
    } --timeout 10000 selected || goto menu
    goto ''${selected}

    :toolshed
    clear toolshed_args
    chain http://${srv}/boot/toolshed/boot.ipxe || goto menu

    :toolshed-toram
    set toolshed_args copytoram
    chain http://${srv}/boot/toolshed/boot.ipxe || goto menu

    ${lib.concatMapStrings (b: b.entry) debianBoots}:memtest
    kernel http://${srv}/boot/memtest.efi ${console} ''${cmdline} || goto menu
    boot || goto menu

    :netbootxyz
    # Its menu script, run by this iPXE (its own iPXE binary cannot take
    # over the NIC this one holds). Back here when it exits.
    chain --autofree https://boot.netboot.xyz ||
    goto menu

    :shell
    shell
    goto menu
  '';

  # iPXE with the menu embedded, for UEFI and BIOS.
  customIpxe = pkgs.ipxe.override {
    embedScript = ipxeMenu;
  };

  # NFS clients come from the router's subnet or, in proxy mode, the LAN;
  # the firewall decides which interfaces reach unfs3.
  exportsFile = pkgs.writeText "unfs3-exports" (
    ''
      /toolshed 0.0.0.0/0(ro,no_root_squash,insecure)
    ''
    + lib.optionalString cfg.debian ''
      /boot 0.0.0.0/0(ro,no_root_squash,insecure)
    ''
  );

  # TFTP root directory with all boot files
  tftp-root = pkgs.runCommand "tftp-root" { } (
    ''
      mkdir -p $out
      cp ${customIpxe}/ipxe.efi $out/boot.efi
      cp ${customIpxe}/undionly.kpxe $out/boot.kpxe
      # A PE and a bzImage: boots from UEFI and BIOS iPXE alike.
      cp ${pkgs.memtest86plus}/mt86plus.efi $out/memtest.efi
    ''
    + lib.optionalString cfg.debian ''

      # Debian XFCE (full ISO contents)
      mkdir -p $out/debian-xfce
      cp -r ${debian}/* $out/debian-xfce/
    ''
  );

  # Started with ipxe.target, never at boot.
  onDemand = {
    wantedBy = lib.mkForce [ ];
    partOf = [ "ipxe.target" ];
  };

  # `ipxe-firewall open|close <nic> [nat]`: the servers' ports on <nic>,
  # in the ipxe chain that nixos-fw jumps to; with nat also forwarding
  # from <nic>, which is off otherwise.
  ipxeFirewall = pkgs.writeShellScript "ipxe-firewall" ''
    set -eu
    export PATH=${
      lib.makeBinPath [
        config.networking.firewall.package
        pkgs.procps
        pkgs.coreutils
      ]
    }
    if [ "$1" = open ]; then op=-I; else op=-D; fi
    rule() { iptables -w "$@" || [ "$op" = -D ]; }
    rule $op ipxe -i "$2" -p udp -m multiport --dports 53,67,69,111,4011,20048 -j ACCEPT
    rule $op ipxe -i "$2" -p tcp -m multiport --dports 53,80,111,2049,20048 -j ACCEPT
    [ "''${3:-}" = nat ] || exit 0
    rule $op FORWARD -i "$2" ${wan} -j ACCEPT
    rule $op FORWARD -o "$2" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
    rule -t nat $op POSTROUTING -s ${subnet} ${wan} -j MASQUERADE
    if [ "$op" = -I ]; then
      sysctl -n net.ipv4.ip_forward >/run/ipxe-forward
      sysctl -qw net.ipv4.ip_forward=1
    elif [ -e /run/ipxe-forward ]; then
      sysctl -qw net.ipv4.ip_forward="$(cat /run/ipxe-forward)"
      rm /run/ipxe-forward
    fi
  '';
  wan = lib.optionalString (cfg.ifWan != null) "-o ${cfg.ifWan}";

  # dnsmasq on one NIC, with TFTP: proxyDHCP beside the LAN's DHCP
  # server, or (router) the DHCP server itself, on ${addr}/24.
  dnsmasqConf =
    mode:
    ''
      interface=$nic
      bind-dynamic
      dhcp-leasefile=/run/ipxe-$nic.leases
      enable-tftp
      tftp-root=${tftp-root}
      log-dhcp
    ''
    + (
      if mode == "proxy" then
        ''
          port=0
          dhcp-range=$ip,proxy
          pxe-service=x86PC,"Toolshed",boot.kpxe
          pxe-service=BC_EFI,"Toolshed",boot.efi
          pxe-service=X86-64_EFI,"Toolshed",boot.efi
        ''
      else
        ''
          dhcp-range=10.14.143.100,10.14.143.200
          dhcp-match=set:bios,option:client-arch,0
          dhcp-boot=tag:bios,boot.kpxe
          dhcp-boot=tag:!bios,boot.efi
        ''
    );
  servePath = lib.makeBinPath (
    [
      pkgs.iproute2
      pkgs.gawk
      pkgs.coreutils
    ]
    ++ lib.optional nm.enable nm.package
  );
  # Checks, then the dnsmasq config, firewall and (router) address. The
  # config marks that there is something for unserve to undo.
  serve =
    mode:
    pkgs.writeShellScript "ipxe-${mode}" ''
      set -eu
      export PATH=${servePath}
      nic=$1
      ${
        if mode == "proxy" then
          ''
            ip=$(ip -4 -o address show dev "$nic" | awk '{sub("/.*", "", $4); print $4; exit}')
            if [ -z "$ip" ]; then
              echo "$nic has no IPv4 address from the LAN's DHCP" >&2
              exit 1
            fi
          ''
        else
          ''
            if [ "$(cat /run/toolshed-nic 2>/dev/null)" = "$nic" ]; then
              echo "$nic carries this toolshed's NFS store" >&2
              exit 1
            fi
            other=$(ip -4 -o address show to ${addr} | awk -v n="$nic" '$2 != n {print $2}')
            if [ -n "$other" ]; then
              echo "${addr} is already on $other: one router at a time" >&2
              exit 1
            fi
            ${lib.optionalString nm.enable ''
              state=$(nmcli -g GENERAL.STATE device show "$nic" 2>/dev/null || true)
              if [ -n "$state" ] && [ "''${state%% *}" != 10 ]; then
                echo "$nic is managed by NetworkManager; first run:" >&2
                echo "  nmcli device set $nic managed no" >&2
                echo "and, after stopping, managed yes gives it back" >&2
                exit 1
              fi
            ''}
          ''
      }
      cat >"/run/ipxe-$nic.conf" <<EOF
      ${dnsmasqConf mode}
      EOF
      ${lib.optionalString (mode == "router") ''
        ip address replace ${addr}/24 dev "$nic"
        ip link set "$nic" up
      ''}
      ${ipxeFirewall} open "$nic" ${lib.optionalString (mode == "router") "nat"}
    '';
  unserve =
    mode:
    pkgs.writeShellScript "ipxe-${mode}-stop" (
      ''
        export PATH=${servePath}
        nic=$1
        [ -e "/run/ipxe-$nic.conf" ] || exit 0
        ${ipxeFirewall} close "$nic" ${lib.optionalString (mode == "router") "nat"}
      ''
      + lib.optionalString (mode == "router") ''
        ip address del ${addr}/24 dev "$nic"
      ''
      + ''
        rm "/run/ipxe-$nic.conf"
      ''
    );
  server = mode: description: {
    inherit description;
    wants = [ "ipxe.target" ];
    serviceConfig = {
      # Refusals fail `systemctl start` itself.
      ExecStartPre = "${serve mode} %i";
      ExecStart = "${pkgs.dnsmasq}/bin/dnsmasq -k -C /run/ipxe-%i.conf";
      ExecStopPost = "${unserve mode} %i";
    };
  };
in
{
  options.mj.services.ipxe = with lib.types; {
    enable = lib.mkEnableOption "the PXE boot server";
    ifWan = lib.mkOption {
      type = nullOr str;
      default = null;
      description = "Interface to NAT router clients through; null: any.";
    };
    debian = lib.mkEnableOption "Debian Live entries";
    toolshed = lib.mkOption {
      type = nullOr str;
      default = null;
      description = "The toolshed ISO file to serve, copied here by hand; null: this system's own /iso.";
    };
  };

  config = lib.mkIf cfg.enable {

    # The firewall's start and reload rebuild nixos-fw, never this chain.
    networking.firewall.extraCommands = ''
      iptables -w -N ipxe 2>/dev/null || true
      iptables -w -A nixos-fw -j ipxe
    '';

    services = {

      rpcbind.enable = lib.mkIf cfg.debian true;

      nginx = {
        enable = true;
        defaultListenAddresses = [ "0.0.0.0" ];
        virtualHosts = {
          "_" = {
            default = true;
            locations = {
              "/boot/" = {
                alias = "${tftp-root}/";
                extraConfig = ''
                  autoindex on;
                '';
              };
              "/boot/toolshed/".alias = "/run/ipxe/";
            };
          };
        };
      };
    };

    systemd = {
      # HTTP and NFS, for either mode.
      targets.ipxe = {
        description = "PXE boot server";
        unitConfig.StopWhenUnneeded = true;
        wants = [
          "nginx.service"
          "unfs3.service"
          "ipxe-toolshed.service"
        ]
        ++ lib.optional cfg.debian "rpcbind.service";
      };

      mounts = lib.optional (!isSelf) {
        what = cfg.toolshed;
        where = media;
        type = "iso9660";
        options = "loop,ro";
        unitConfig.StopWhenUnneeded = true;
      };

      services = {
        nginx = onDemand;

        "ipxe-proxy@" = server "proxy" "PXE boot server: proxyDHCP and TFTP on %i";
        # The address exists only while serving: a toolshed netbooted
        # from ${addr} must not claim it too.
        "ipxe-router@" = server "router" "PXE boot server: DHCP and NAT on %i as ${addr}/24";

        ipxe-toolshed = {
          description = "Toolshed iPXE script, kernel and initrd";
          partOf = [ "ipxe.target" ];
          unitConfig.RequiresMountsFor = media;
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            RuntimeDirectory = "ipxe";
          };
          # The kernel, initrd and parameters of the ISO's default entry.
          script = ''
            entry() {
              sed -n "/^LABEL boot\$/,/^LABEL /s/^$1 //p" ${media}/isolinux/isolinux.cfg | grep .
            }
            kernel=$(entry LINUX)
            initrd=$(entry INITRD)
            params=$(entry APPEND)
            ln -sfn "${media}$kernel" /run/ipxe/bzImage
            ln -sfn "${media}$initrd" /run/ipxe/initrd
            # Empty values keep the menu's defaults.
            info() { [ -z "$2" ] || echo "set $1 $2"; }
            {
              echo '#!ipxe'
              info toolshed_version "$(cat ${media}/version.txt)"
              info toolshed_size "$(du -sh --apparent-size ${media} | cut -f1)"
              ${lib.optionalString cfg.debian ''info debian_size "$(du -h --apparent-size ${tftp-root}/debian-xfce/live/filesystem.squashfs | cut -f1)"''}
            } >/run/ipxe/info.ipxe
            cat >/run/ipxe/boot.ipxe <<EOF
            #!ipxe
            kernel bzImage initrd=initrd $params toolshed.nfs=\''${srv}:/toolshed toolshed.mac=\''${netX/mac} \''${toolshed_args} \''${cmdline}
            initrd initrd
            boot
            EOF
          '';
        };

        unfs3 = {
          description = "Userspace NFSv3 server";
          after = [
            "network.target"
          ]
          ++ lib.optional cfg.debian "rpcbind.service";
          requires = lib.optional cfg.debian "rpcbind.service";
          partOf = [ "ipxe.target" ];
          # Debian's entries still work without the toolshed ISO.
          unitConfig.WantsMountsFor = media;
          serviceConfig = {
            # The toolshed mounts with fixed ports; Debian asks the portmapper.
            ExecStart = "${pkgs.unfs3}/bin/unfsd -e ${exportsFile} -s -d -n 2049 -m 20048${
              lib.optionalString (!cfg.debian) " -p"
            }";
            BindReadOnlyPaths = [
              "-${media}:/toolshed"
            ]
            ++ lib.optional cfg.debian "${tftp-root}:/boot";
            # unfsd exits 1 even on SIGTERM.
            SuccessExitStatus = 1;
            DynamicUser = true;
            ProtectHome = true;
            ProtectSystem = "strict";
          };
        };
      };
    };

    environment = {
      systemPackages = with pkgs; [
        libnfs # nfs-ls
        dnsmasq
      ];
    };

  };

}
