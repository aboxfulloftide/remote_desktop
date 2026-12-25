#!/usr/bin/env bash
# Run as the user whose GNOME session will be handed off.
set -euo pipefail
case ${1:---check} in
    --check|--apply) ;;
    *) echo "Usage: $0 [--check|--apply]" >&2; exit 2 ;;
esac
if (( EUID == 0 )); then
    echo 'Run without sudo as the desktop user.' >&2
    exit 2
fi
setting=(org.gnome.shell start-in-overview)
current=$(gsettings get "${setting[@]}")
if [[ $current == false ]]; then
    echo 'Ready: GNOME starts on the desktop. No changes needed.'
    exit 0
fi
if [[ $current != true ]]; then
    echo "Unexpected setting value: $current" >&2
    exit 2
fi
if [[ ${1:---check} == --check ]]; then
    echo 'GNOME starts in Activities. Remote-first login can clip the desktop.'
    echo "Run $0 --apply to start directly on the desktop for this user."
    exit 1
fi
gsettings set "${setting[@]}" false
if [[ $(gsettings get "${setting[@]}") != false ]]; then
    echo 'Could not verify the startup preference.' >&2
    exit 1
fi
echo 'Applied for future GNOME sessions. Save work before logging out.'
