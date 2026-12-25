#!/bin/bash
# Configure an Ubuntu machine (with the patched mutter/gdm3/gnome-remote-desktop
# packages installed) for local <-> RDP console session handoff. Run as root.
# Usage: setup-gnome-handoff.sh [--defer-restart] <rdp-gateway-user>  # interactive password prompt
set -euo pipefail
defer_restart=false
if [[ ${1:-} == --defer-restart ]]; then defer_restart=true; shift; fi
GW_USER=${1:?gateway user}
if [[ $# != 1 || ! -t 0 ]]; then
  echo "Supply only the gateway username and run in a terminal for the password prompt." >&2
  exit 2
fi
. /etc/os-release
grd=(grdctl --system)
if [[ ${VERSION_CODENAME:-} == resolute ]]; then
  # GRD 50 selects system settings for the service account. Run the child
  # directly so a configuration failure is returned to this script.
  command -v pkexec >/dev/null || { echo 'GNOME Remote Desktop requires the pkexec package to enable its system service' >&2; exit 1; }
  grd=(runuser -u gnome-remote-desktop -- grdctl)
  for package in gdm3 libgdm1 gir1.2-gdm-1.0 libmutter-18-0 mutter-common mutter-common-bin gir1.2-mutter-18 gnome-remote-desktop; do
    version=$(dpkg-query -W -f='${db:Status-Status} ${Version}' "$package")
    [[ $version == "installed "*+rdphandoff* ]] || { echo "Install the patched $package first" >&2; exit 1; }
  done
fi

# GDM: enable Remote Login and let it take over existing local sessions.
python3 - <<'PY'
import configparser
p = '/etc/gdm3/custom.conf'
c = configparser.ConfigParser(strict=False, interpolation=None)
c.optionxform = str
c.read(p)
if not c.has_section('daemon'):
    c.add_section('daemon')
c.set('daemon', 'RemoteLoginEnable', 'true')
c.set('daemon', 'RemoteLoginTakeover', 'true')
with open(p, 'w') as f:
    c.write(f)
PY

# System gnome-remote-desktop (the RDP listener on :3389 for remote login).
# A private installer umask would leave root-only parent directories if
# root created this tree. Keep directory and key creation under the service UID.
data=/var/lib/gnome-remote-desktop/.local/share/gnome-remote-desktop
KEY=$data/tls.key
CRT=$data/tls.crt
as_grd=(runuser -u gnome-remote-desktop --)
(
  umask 077
  "${as_grd[@]}" mkdir -p -m 0700 "$data"
  if [[ ! -e "$KEY" && ! -e "$CRT" ]]; then
    "${as_grd[@]}" openssl req -new -newkey rsa:4096 -days 3650 -nodes -x509 \
      -subj "/CN=$(hostname)" -keyout "$KEY" -out "$CRT" 2>/dev/null
  fi
  "${as_grd[@]}" test -r "$KEY"
  "${as_grd[@]}" test -r "$CRT"
)
"${grd[@]}" rdp set-tls-key "$KEY"
"${grd[@]}" rdp set-tls-cert "$CRT"
"${grd[@]}" rdp set-credentials "$GW_USER"
"${grd[@]}" rdp enable
systemctl enable --now gnome-remote-desktop.service

# The handover daemon must run in every graphical session, including local ones.
systemctl --global enable gnome-remote-desktop-handover.service

if ! "$defer_restart"; then
  systemctl restart gdm3
  if [[ ${VERSION_CODENAME:-} == resolute ]]; then
    systemctl restart gnome-remote-desktop.service
    # The configuration status can say "enabled" before a socket is bound.
    for ((attempt=0; attempt<30; attempt++)); do
      port=$(busctl --system get-property org.gnome.RemoteDesktop \
        /org/gnome/RemoteDesktop/Rdp/Server org.gnome.RemoteDesktop.Rdp.Server Port 2>/dev/null) || port=
      [[ $port =~ ^i[[:space:]][1-9][0-9]*$ ]] && break
      sleep 1
    done
    if (( attempt == 30 )); then
      echo 'GNOME Remote Desktop has not reported a bound RDP port. Check its system service journal.' >&2
      exit 1
    fi
  fi
fi
"${grd[@]}" status
