#!/bin/bash
# Reboot the target VM, log in locally at the GDM greeter via the VM keyboard and
# open ~/marker.txt in gnome-text-editor (precondition for gnome-e2e.sh).
# Usage: test/gnome-prepare.sh <domain> <ip> <user> <password> [client-ip]
set -uo pipefail
DOM=$1; IP=$2; U=$3; PW=$4; CIP=${5:-}
HERE=$(cd "$(dirname "$0")" && pwd)
if ! ssh "$U@$IP" 'systemd-detect-virt --quiet --vm'; then
  echo "Preparation requires a reachable virtual-machine target." >&2
  exit 1
fi
[ -n "$CIP" ] && ssh "$U@$CIP" 'pkill -u $USER -x xfreerdp3; pkill -u $USER -x Xvfb' 2>/dev/null
ssh "$U@$IP" 'systemd-detect-virt --quiet --vm && sudo systemctl reboot' || exit 1
sleep 10
for i in $(seq 1 80); do
  ssh -o ConnectTimeout=2 "$U@$IP" 'sid=$(loginctl show-seat seat0 -p ActiveSession --value) && [ -n "$sid" ] && [ "$(loginctl show-session "$sid" -p Class --value)" = greeter ]' 2>/dev/null && break
  if (( i == 80 )); then echo "Timed out waiting for the VM greeter." >&2; exit 1; fi
  sleep 3
done
sleep 8
virsh send-key "$DOM" KEY_ENTER >/dev/null; sleep 2
"$HERE/vm-type" "$DOM" "$PW" --enter
for i in $(seq 1 40); do
  ssh "$U@$IP" 'sid=$(loginctl show-seat seat0 -p ActiveSession --value) && [ -n "$sid" ] && [ "$(loginctl show-session "$sid" -p Name --value)" = "$(id -un)" ]' && break
  if (( i == 40 )); then echo "Timed out waiting for the VM user session." >&2; exit 1; fi
  sleep 2
done
sleep 15
ssh "$U@$IP" 'pkill -u $USER -f "^/usr/libexec/gnome-initial-setup"; echo "SESSION MARKER: $(date +%T)" > ~/marker.txt; systemd-run --user --quiet --unit=marker-editor gnome-text-editor ~/marker.txt; sleep 4; loginctl list-sessions --no-legend'
