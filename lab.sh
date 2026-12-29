#!/usr/bin/env bash
# One variant of rootless podman, from nixpkgs at NIXPKGS, as the runner's user. FIXES lists the settings it applies:
# userns (Ubuntu's AppArmor lets an unprivileged program make a user namespace), storage (a user storage.conf) and
# nftables-dropin or override (nftables for networks' firewall, two ways). Every check runs, and each one's result is
# printed, so one run shows them all.
set -uo pipefail
podman=(nix shell "github:NixOS/nixpkgs/$NIXPKGS#podman" --command podman)
result() { if "$@" >/tmp/out 2>&1; then echo "PASS: ${*: -3}"; else echo "FAIL: ${*: -3}"; sed 's/^/    /' /tmp/out | tail -5; fi; }

case " $FIXES " in *" userns "*) sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0 ;; esac
mkdir -p ~/.config/containers
case " $FIXES " in *" storage "*)
  printf '[storage]\ndriver = "overlay"\ngraphroot = "%s"\nrunroot = "%s"\n' \
    "$HOME/.local/share/containers/storage" "$XDG_RUNTIME_DIR/containers" >~/.config/containers/storage.conf ;;
esac
# The runner's own /etc/containers/containers.conf.d/99-fix-firewall.conf names iptables, and drop-ins load after every
# main containers.conf: nftables-dropin is a drop-in of the user's, after it; override is CONTAINERS_CONF_OVERRIDE, last of all.
case " $FIXES " in *" nftables-dropin "*)
  mkdir -p ~/.config/containers/containers.conf.d
  printf '[network]\nfirewall_driver = "nftables"\n' >~/.config/containers/containers.conf.d/99-nftables.conf ;;
esac
case " $FIXES " in *" override "*)
  printf '[network]\nfirewall_driver = "nftables"\n' >~/nftables.conf
  export CONTAINERS_CONF_OVERRIDE=~/nftables.conf ;;
esac
sudo chmod 666 /dev/kvm 2>/dev/null || true

echo "== the runner's own settings"
grep -rnE "firewall|graphroot|runroot|helper_binaries|network_backend" /etc/containers /usr/share/containers 2>/dev/null
echo "== podman"
"${podman[@]}" --version
"${podman[@]}" info --format '{{json .Host.NetworkBackendInfo}} rootless={{.Host.Security.Rootless}} graphroot={{.Store.GraphRoot}}' 2>&1 | tail -3
echo "== checks"
result "${podman[@]}" run --rm mirror.gcr.io/library/alpine:3 true
"${podman[@]}" network create lab >/dev/null 2>&1
result "${podman[@]}" run --rm --network lab mirror.gcr.io/library/alpine:3 true
result "${podman[@]}" run --rm --network lab --privileged --device /dev/kvm --device /dev/net/tun mirror.gcr.io/library/alpine:3 \
  sh -c 'apk add -q iproute2 iptables >/dev/null && ip link add br0 type bridge && ip tuntap add tap0 mode tap && iptables -t nat -A POSTROUTING -s 10.127.0.0/24 -j MASQUERADE && test -c /dev/kvm'
printf 'FROM mirror.gcr.io/library/alpine:3\nRUN echo built > /built\n' >/tmp/Containerfile
result "${podman[@]}" build -t localhost/lab -f /tmp/Containerfile /tmp
