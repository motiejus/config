# A PXE boot server: an iPXE menu over TFTP, kernels over HTTP, root
# filesystems over NFS. Nothing runs until, for a wired <nic>:
#
#   systemctl start ipxe-proxy@<nic>   proxyDHCP beside the LAN's DHCP
#   systemctl start ipxe-router@<nic>  DHCP and NAT on <nic> as 10.14.143.1/24
#
# Stopping the unit undoes it, and ipxe.target goes with the last one.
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

  # The toolshed (hosts/vm) is served from a directory with its ISO's
  # contents: the loop-mounted ISO here, or /iso on the toolshed itself.
  isSelf = cfg.toolshed == null;
  toolshed = if isSelf then config else cfg.toolshed.config;
  media = if isSelf then "/iso" else "/srv/toolshed";
  # Its kernel, initrd and init: the ISO has them all, so this closure
  # needs only their paths.
  served =
    if isSelf then
      {
        kernel = "$(readlink -f /run/booted-system/kernel)";
        initrd = "$(readlink -f /run/booted-system/initrd)";
        params = "init=$(readlink -f /run/booted-system)/init $(cat /run/booted-system/kernel-params)";
      }
    else
      let
        sys = toolshed.system;
        path = builtins.unsafeDiscardStringContext;
      in
      {
        kernel = path "${sys.build.kernel}/${sys.boot.loader.kernelFile}";
        initrd = path "${sys.build.initialRamdisk}/${sys.boot.loader.initrdFile}";
        params = "init=${path sys.build.toplevel}/init ${toString toolshed.boot.kernelParams}";
      };

  # iPXE expands ${srv}, the boot server, from the DHCP or proxyDHCP reply.
  srv = "\${srv}";
  # As the toolshed's own kernelParams: serial too, tty0 the main console.
  console = "console=ttyS0,115200 console=tty0";

  debian = pkgs.mrescue-debian-xfce;
  debianItems = lib.optionalString cfg.debian ''
    item debian-shell-toram Boot Debian Live ${debian.version} Shell to RAM
    item debian-shell-nfs Boot Debian Live ${debian.version} Shell via NFS
    item debian-xfce-toram Boot Debian Live ${debian.version} XFCE to RAM
    item debian-xfce-nfs Boot Debian Live ${debian.version} XFCE via NFS
  '';
  debianEntries = lib.optionalString cfg.debian ''
    :debian-shell-toram
    kernel http://${srv}/boot/debian-xfce/live/vmlinuz boot=live components fetch=http://${srv}/boot/debian-xfce/live/filesystem.squashfs systemd.unit=multi-user.target ${console} ''${cmdline}
    initrd http://${srv}/boot/debian-xfce/live/initrd.img
    boot

    :debian-shell-nfs
    kernel http://${srv}/boot/debian-xfce/live/vmlinuz boot=live components netboot=nfs nfsroot=${srv}:/boot/debian-xfce systemd.unit=multi-user.target ${console} ''${cmdline}
    initrd http://${srv}/boot/debian-xfce/live/initrd.img
    boot

    :debian-xfce-toram
    kernel http://${srv}/boot/debian-xfce/live/vmlinuz boot=live components fetch=http://${srv}/boot/debian-xfce/live/filesystem.squashfs ${console} ''${cmdline}
    initrd http://${srv}/boot/debian-xfce/live/initrd.img
    boot

    :debian-xfce-nfs
    kernel http://${srv}/boot/debian-xfce/live/vmlinuz boot=live components netboot=nfs nfsroot=${srv}:/boot/debian-xfce ${console} ''${cmdline}
    initrd http://${srv}/boot/debian-xfce/live/initrd.img
    boot

  '';
  alpineEntry = lib.optionalString cfg.alpine ''
    :alpine
    kernel http://${srv}/boot/alpine/kernel ${console} ''${cmdline}
    initrd http://${srv}/boot/alpine/initrd
    boot

  '';

  ipxeMenu = pkgs.writeText "boot.ipxe" ''
    #!ipxe

    # Ensure network is configured
    dhcp || echo DHCP failed, trying to continue anyway
    isset ''${proxydhcp/next-server} && set srv ''${proxydhcp/next-server} || set srv ''${next-server}

    :menu
    menu PXE Boot Menu
    item toolshed Boot Toolshed ${toolshed.system.nixos.release} via NFS (2 GiB RAM)
    item toolshed-toram Boot Toolshed ${toolshed.system.nixos.release} to RAM (4 GiB RAM)
    ${debianItems}${lib.optionalString cfg.alpine "item alpine Boot Alpine Linux ${pkgs.mrescue-alpine.version}\n"}item memtest Memtest86+ ${pkgs.memtest86plus.version}
    item netbootxyz Boot netboot.xyz (Alpine and more, needs internet)
    item shell iPXE Shell
    item tips mrescue tips
    choose --default ${
      if cfg.debian then "debian-shell-toram" else "toolshed"
    } --timeout 10000 selected || goto menu
    goto ''${selected}

    :toolshed
    clear toolshed_args
    chain http://${srv}/boot/toolshed/boot.ipxe

    :toolshed-toram
    set toolshed_args copytoram
    chain http://${srv}/boot/toolshed/boot.ipxe

    ${debianEntries}${alpineEntry}:memtest
    kernel http://${srv}/boot/memtest.efi ${console} ''${cmdline}
    boot

    :netbootxyz
    isset ''${platform} && iseq ''${platform} pcbios && chain --autofree https://boot.netboot.xyz/ipxe/netboot.xyz.kpxe ||
    chain --autofree https://boot.netboot.xyz/ipxe/netboot.xyz.efi

    :shell
    shell
    goto menu

    :tips
    echo
    echo To add kernel command line arguments:
    echo   1. Select 'iPXE Shell' from menu
    echo   2. Run: set cmdline systemd.unit=multi-user.target
    echo   3. Type 'exit' to return to menu
    echo   4. Select your OS to boot with custom args
    echo
    prompt Press any key to return to menu...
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
    + lib.optionalString cfg.alpine ''

      mkdir -p $out/alpine
      cp ${pkgs.mrescue-alpine}/kernel $out/alpine/kernel
      cp ${pkgs.mrescue-alpine}/initrd $out/alpine/initrd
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

  # `ipxe-firewall open|close <nic> [nat]`: the servers' ports on <nic>;
  # with nat also forwarding from <nic>, which is off otherwise.
  ipxeFirewall = pkgs.writeShellScript "ipxe-firewall" ''
    set -eu
    export PATH=${
      lib.makeBinPath [
        config.networking.firewall.package
        pkgs.procps
        pkgs.coreutils
      ]
    }
    op=-I
    [ "$1" = open ] || op=-D
    rule() { iptables -w "$@" || [ "$op" = -D ]; }
    rule $op nixos-fw -i "$2" -p udp -m multiport --dports 53,67,69,111,4011,20048 -j nixos-fw-accept
    rule $op nixos-fw -i "$2" -p tcp -m multiport --dports 53,80,111,2049,20048 -j nixos-fw-accept
    [ "''${3:-}" = nat ] || exit 0
    rule -t nat $op POSTROUTING -s ${subnet} ${wan} -j MASQUERADE
    rule $op FORWARD -i "$2" ${wan} -j ACCEPT
    rule $op FORWARD -o "$2" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
    if [ "$1" = open ]; then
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
  # The router's NIC leaves NetworkManager for the address; it returns.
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
            ${lib.optionalString nm.enable ''nmcli device set "$nic" managed no''}
            ip address replace ${addr}/24 dev "$nic"
            ip link set "$nic" up
          ''
      }
      cat >"/run/ipxe-$nic.conf" <<EOF
      ${dnsmasqConf mode}
      EOF
      ${ipxeFirewall} open "$nic" ${lib.optionalString (mode == "router") "nat"}
      exec ${pkgs.dnsmasq}/bin/dnsmasq -k -C "/run/ipxe-$nic.conf"
    '';
  unserve =
    mode:
    pkgs.writeShellScript "ipxe-${mode}-stop" (
      ''
        export PATH=${servePath}
        nic=$1
        ${ipxeFirewall} close "$nic" ${lib.optionalString (mode == "router") "nat"}
      ''
      + lib.optionalString (mode == "router") ''
        ip address del ${addr}/24 dev "$nic"
        ${lib.optionalString nm.enable ''nmcli device set "$nic" managed yes''}
      ''
    );
  server = mode: description: {
    inherit description;
    wants = [ "ipxe.target" ];
    serviceConfig = {
      ExecStart = "${serve mode} %i";
      ExecStopPost = "${unserve mode} %i";
    };
  };
in
{
  options.mj.services.ipxe = with lib.types; {
    enable = lib.mkEnableOption "the PXE boot server";
    routerAtBoot = lib.mkOption {
      type = nullOr str;
      default = null;
      description = "Start ipxe-router@ on this NIC at boot.";
    };
    ifWan = lib.mkOption {
      type = nullOr str;
      default = null;
      description = "Interface to NAT router clients through; null: any.";
    };
    debian = lib.mkEnableOption "Debian Live entries";
    alpine = lib.mkEnableOption "Alpine Linux entries; netboot.xyz has it too";
    toolshed = lib.mkOption {
      type = nullOr raw;
      default = null;
      description = "The toolshed nixosSystem to serve; null: this system's own /iso.";
    };
  };

  config = lib.mkIf cfg.enable {

    services = {

      rpcbind.enable = cfg.debian;

      nginx = {
        enable = true;
        defaultListenAddresses = [ "0.0.0.0" ];
        virtualHosts = {
          "_" = {
            default = true;
            root = "/var/run/nginx/motiejus";
            locations = {
              "/".extraConfig = ''
                autoindex on;
              '';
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
        what = "${toolshed.system.build.isoImage}/${toolshed.image.filePath}";
        where = media;
        type = "iso9660";
        options = "loop,ro";
        unitConfig.StopWhenUnneeded = true;
      };

      services =
        lib.optionalAttrs (cfg.routerAtBoot != null) {
          "ipxe-router@${cfg.routerAtBoot}" = {
            overrideStrategy = "asDropin";
            wantedBy = [ "multi-user.target" ];
          };
        }
        // {
          nginx = onDemand // {
            unitConfig.RequiresMountsFor = media;
          };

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
            script = ''
              ln -sfn "${media}/boot${served.kernel}" /run/ipxe/bzImage
              ln -sfn "${media}/boot${served.initrd}" /run/ipxe/initrd
              cat >/run/ipxe/boot.ipxe <<EOF
              #!ipxe
              kernel bzImage initrd=initrd ${served.params} toolshed.nfs=\''${srv}:/toolshed toolshed.mac=\''${netX/mac} \''${toolshed_args} \''${cmdline}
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
            unitConfig.RequiresMountsFor = media;
            serviceConfig = {
              # The toolshed mounts with fixed ports; Debian asks the portmapper.
              ExecStart = "${pkgs.unfs3}/bin/unfsd -e ${exportsFile} -s -d -n 2049 -m 20048${
                lib.optionalString (!cfg.debian) " -p"
              }";
              BindReadOnlyPaths = [
                "${media}:/toolshed"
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
        OVMF
        libnfs # nfs-ls
        dnsmasq
      ];
    };

  };

}
