# Where /iso (and so the store squashfs) comes from, decided in stage 1:
#
#   - the USB stick or CD, by its label (default);
#   - NFS, with toolshed.nfs=<server>:<export> on the kernel command line,
#     as mj.services.ipxe passes it; toolshed.mac=<mac> picks the NIC;
#   - RAM, with copytoram: either of the above, copied to a tmpfs.
#
# The media is mounted at /toolshed-media and /iso is a bind of it.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  label = config.isoImage.volumeID;

  # busybox udhcpc hook, in stage 1 and for renewals in stage 2. The
  # address is permanent and never flushed: the NFS store depends on it.
  dhcpHook = pkgs.writeShellScript "toolshed-udhcpc" ''
    case "$1" in
      deconfig) ip link set "$interface" up ;;
      bound | renew)
        ip address replace "$ip/$mask" dev "$interface"
        if [ -n "''${router:-}" ]; then
          ip route replace default via "''${router%% *}" dev "$interface"
        fi
        echo "$interface" >/run/toolshed-nic
        for d in ''${dns:-}; do echo "nameserver $d"; done >/run/toolshed-resolv.conf
        ;;
    esac
  '';
in
{
  # Replaces iso-image.nix's mount of the stick by label.
  fileSystems."/iso" = lib.mkForce {
    device = "/toolshed-media";
    fsType = "none";
    options = [ "bind" ];
    neededForBoot = true;
  };

  # NetworkManager stays off the NIC of an NFS store, so this keeps its
  # lease and DNS.
  systemd.services.toolshed-nfs-net = {
    description = "DHCP lease and DNS of the toolshed's NFS boot NIC";
    wantedBy = [ "multi-user.target" ];
    unitConfig.ConditionPathExists = "/run/toolshed-resolv.conf";
    path = [ pkgs.iproute2 ];
    script = ''
      ${config.networking.resolvconf.package}/bin/resolvconf -a toolshed </run/toolshed-resolv.conf
      nic=$(cat /run/toolshed-nic)
      set -- $(ip -4 -br address show dev "$nic")
      exec ${pkgs.busybox}/bin/udhcpc -f -i "$nic" -r "''${3%/*}" -s ${dhcpHook}
    '';
  };

  boot.initrd = {
    availableKernelModules = [
      "nfs"
      "nfsv3"
      "af_packet"
      # Wired NICs for NFS: common PCIe, virtual and USB ones;
      # hardware/all-hardware.nix has virtio_net and vmxnet3.
      "e1000"
      "e1000e"
      "igb"
      "igc"
      "ixgbe"
      "i40e"
      "ice"
      "r8169"
      "tg3"
      "bnx2"
      "bnxt_en"
      "atlantic"
      "alx"
      "atl1c"
      "sky2"
      "forcedeth"
      "8139too"
      "hv_netvsc"
      "ena"
      "mlx4_en"
      "mlx5_core"
      "r8152"
      "cdc_ether"
      "cdc_ncm"
      "ax88179_178a"
      "asix"
    ];

    systemd = {
      storePaths = [ dhcpHook ];
      # Replaced by toolshed-media below, which also copies NFS.
      services.copytoram.enable = false;

      services.toolshed-media = {
        description = "Mount the toolshed media: USB, NFS or RAM";
        requiredBy = [ "sysroot-iso.mount" ];
        before = [ "sysroot-iso.mount" ];
        after = [
          "sysroot.mount"
          "systemd-udev-trigger.service"
          "systemd-modules-load.service"
        ];
        # Default dependencies would pull sysinit.target into the switch to
        # the real root, and systemd-sysctl and systemd-modules-load would
        # then stay "done" from the initrd and never run for the real root.
        unitConfig.DefaultDependencies = false;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        # busybox last: only its udhcpc is wanted.
        path = with pkgs; [
          coreutils
          iproute2
          config.boot.initrd.systemd.package.util-linux
          busybox
        ];
        script = ''
          arg() {
            for a in $(cat /proc/cmdline); do
              case "$a" in
                "$1"=*) echo "''${a#*=}" ;;
                "$1") echo 1 ;;
              esac
            done
          }
          nfs=$(arg toolshed.nfs)
          mac=$(arg toolshed.mac)
          toram=$(arg copytoram)

          media=/sysroot/toolshed-media
          src=$media
          [ -z "$toram" ] || src=/run/toolshed-src
          mkdir -p "$media" "$src"

          if [ -n "$nfs" ]; then
            nics() {
              for d in /sys/class/net/*; do
                [ -e "$d/device" ] && [ ! -e "$d/wireless" ] || continue
                [ -z "$mac" ] || [ "$(cat "$d/address")" = "$mac" ] || continue
                basename "$d"
              done
            }
            for _ in $(seq 30); do
              [ -z "$(nics)" ] || break
              sleep 1
            done
            for nic in $(nics); do
              udhcpc -i "$nic" -n -q -t 5 -T 2 -s ${dhcpHook} && break
            done
            [ -s /run/toolshed-nic ] || {
              echo "toolshed: no DHCP lease on: $(nics)" >&2
              exit 1
            }
            server=''${nfs%%:*}
            mount -t nfs -o ro,vers=3,proto=tcp,nolock,port=2049,mountport=20048,mountproto=tcp,addr="$server",mountaddr="$server" "$nfs" "$src"
          else
            for _ in $(seq 120); do
              [ ! -e /dev/disk/by-label/${label} ] || break
              sleep 1
            done
            mount -t iso9660 -o ro /dev/disk/by-label/${label} "$src"
          fi

          if [ -n "$toram" ]; then
            size=$(du -sb "$src" | cut -f1)
            mount -t tmpfs -o size=$((size + 64 * 1024 * 1024)),mode=0755 tmpfs "$media"
            echo "toolshed: copying $((size >> 20)) MiB to RAM"
            cp -a "$src"/. "$media"/
            umount "$src"
            # Hand the NIC back to NetworkManager.
            if [ -s /run/toolshed-nic ]; then
              ip address flush dev "$(cat /run/toolshed-nic)"
              rm /run/toolshed-nic /run/toolshed-resolv.conf
            fi
          elif [ -s /run/toolshed-nic ]; then
            # The store is on NFS: keep NetworkManager off this NIC.
            mac=$(cat "/sys/class/net/$(cat /run/toolshed-nic)/address")
            mkdir -p /run/udev/rules.d
            echo "SUBSYSTEM==\"net\", ATTR{address}==\"$mac\", ENV{NM_UNMANAGED}=\"1\"" \
              >/run/udev/rules.d/90-toolshed-nfs.rules
          fi
        '';
      };
    };
  };
}
