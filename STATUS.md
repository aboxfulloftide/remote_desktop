# Remote desktop work status

Updated 2026-12-25 17:34 EST

## Goal

Connect from Windows to the laptop's existing GNOME desktop, including after the laptop locks, and resume the same applications and session. The Windows monitor is 3440 × 1440. The laptop's local screen may lock while the remote client has control.

## Current state

The complete `+rdphandoff2~lock6` ten-package set was built from fresh source and installed in disposable VM 2225. The source changes are in this repository.

The VM tests confirmed that a second remote client can take control of the same desktop, cancel its login without disturbing the first client, and yield control back to a local console login. The interrupted-login test previously crashed the handover daemon. The lock5 change stopped that observed crash and left the inactive desktop locked after the connection ended. In the checked run, the current boot had no handover daemon restart or lock error.

## Open issue

An immediate reconnect after interrupted authentication had stalled at the GDM login screen. The lock6 change passed the targeted VM test and the complete clean-build test. The package set is **not ready to install on the laptop**. Physical AMD and Windows checks remain.

On December 25, a repeat login accepted the password and cleared `LockedHint`, but left the original desktop inactive while the handover object remained waiting. Restarting only the user's `gnome-remote-desktop-handover.service` in the disposable VM completed the pending transfer. The same session, Shell, and editor processes survived, and the remote color bars appeared. This narrows the failure to handover state or notification handling in the running service. It is a diagnostic recovery, not a fix.

Debug logging reproduced the race. The system handover object's `HandoverIsWaiting` property stayed true after a client was killed about 120 ms after submitting its password. The system removed the abandoned object at its 30 second timeout. A reconnect inside that window could leave the property true without a new change notification to the user daemon. Lock6 clears the property when `StartHandover` consumes it, allowing a later login to raise it again. The property was false after the interrupted login, and a reconnect within 16 seconds resumed the same session, Shell, and editor at 3440 × 1440. The handover service did not restart.

The two-client VM run passed cancellation, takeover at 1920 × 1080, local reclaim, and disconnected lock. A further reconnect passed manual lock and unlock on the same transport, local reclaim, and synthetic color checks at maximum error 2/255. The current boot journal shows 9 RDP server starts, 11 graphics negotiations, zero crash records, zero handover restarts, and zero lock errors. These are virtual graphics results.

With the complete fresh lock6 set installed, VM 2225 passed the same interrupted-login and immediate reconnect check. The desktop stayed locked after the interruption, new Mutter capture sessions were denied, the pending property reset to false, and the next login resumed the original session, Shell, and editor. Manual lock and unlock kept the remote transport, local login reclaimed the desktop, and the 3440 × 1440 synthetic color check had maximum channel error 2/255. The fresh boot journal had 6 RDP server starts, 7 graphics negotiations, zero crash records, zero handover restarts, and zero lock errors. `dpkg --audit` was clear.

## Activity right now

Four QEMU lab VMs are running, including the disposable target on port 2225. No build or test client is active. The fresh build finished successfully. The ten archives are in `build/resolute/lock6-packages` with a verified `SHA256SUMS` manifest. VM 2225 passed `deploy-resolute audit --locked-rdp-lab` for all ten installed packages after reboot. The laptop's GNOME packages and configuration have not been changed.

The laptop read-only audit found Ubuntu 26.04.1 with the ten expected stock package versions and matching APT candidates. `dpkg --audit` had no findings, and `setup-handoff-user.sh --check` reported that GNOME starts on the desktop. The user's current Desktop Sharing service is enabled and owns port 3389. A live trial must first move away from that connection and turn Desktop Sharing off. The experimental installer requires an explicit physical trial option.

The nonprivileged physical preflight passed its APT transaction simulation. Ten verified stock archives are saved in `build/resolute/lock6-stock`. No laptop packages or configuration were changed. The installer now has an explicit `--allow-physical-trial` option for the lock set, while the default VM restriction remains. Its twelve offline deployment tests pass. The physical installation command and rollback sequence are documented in `docs/deployment.md`.

## Next work

1. Finish the handover authorization and locked clipboard review. Clipboard and clipboard file transfer are disabled for the entire experimental handover connection.
2. Prepare an explicit physical trial path with a verified rollback, independent access, and the current Desktop Sharing service turned off at the scheduled changeover.
3. Test Windows mstsc on the laptop's AMD graphics, including 3440 × 1440, idle lock, reconnect, and color after sustained use.

The test plan is in `docs/TESTS.md`. The experiment notes are in `experiments/locked-rdp/README.md`. Test VMs and build artifacts are under `~/.local/share/rdp-lab` and `build/resolute`.

This file is the durable progress record. Update it after each confirmed result or change in direction.
