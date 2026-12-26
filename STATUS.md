# Remote desktop work status

Updated 2026-12-25 22:59 EST

## Goal

Connect from Windows to the laptop's existing GNOME desktop, including after the laptop locks, and resume the same applications and session. The Windows monitor is 3440 × 1440. The laptop's local screen may lock while the remote client has control.

## Authentication requirement

Remote login must use the existing Ubuntu account and its current OS password. A separately provisioned RDP username or password, including a copy of the OS password, fails this requirement. Hal is running the lock6 GNOME Remote Desktop package. Its system RDP service currently checks a separately configured credential before GDM can authenticate the Ubuntu user.

Acceptance test in the VM: connect from Windows after boot using only the Ubuntu account, resume the same desktop after locking, then change the password through Ubuntu. On a fresh connection the new password must work and the previous password must fail without updating any RDP credentials. Preserve account lockout and login restrictions.

## Earlier VM results

The complete `+rdphandoff2~lock6` ten-package set was built from fresh source and installed in disposable VM 2225. The source changes are in this repository.

The VM tests confirmed that a second remote client can take control of the same desktop, cancel its login without disturbing the first client, and yield control back to a local console login. The interrupted-login test previously crashed the handover daemon. The lock5 change stopped that observed crash and left the inactive desktop locked after the connection ended. In the checked run, the current boot had no handover daemon restart or lock error.

## Earlier reconnect tests

An immediate reconnect after interrupted authentication had stalled at the GDM login screen. The lock6 change passed the targeted VM test and the complete clean-build test. The physical trial is documented below.

On December 25, a repeat login accepted the password and cleared `LockedHint`, but left the original desktop inactive while the handover object remained waiting. Restarting only the user's `gnome-remote-desktop-handover.service` in the disposable VM completed the pending transfer. The same session, Shell, and editor processes survived, and the remote color bars appeared. This narrows the failure to handover state or notification handling in the running service. It is a diagnostic recovery, not a fix.

Debug logging reproduced the race. The system handover object's `HandoverIsWaiting` property stayed true after a client was killed about 120 ms after submitting its password. The system removed the abandoned object at its 30 second timeout. A reconnect inside that window could leave the property true without a new change notification to the user daemon. Lock6 clears the property when `StartHandover` consumes it, allowing a later login to raise it again. The property was false after the interrupted login, and a reconnect within 16 seconds resumed the same session, Shell, and editor at 3440 × 1440. The handover service did not restart.

The two-client VM run passed cancellation, takeover at 1920 × 1080, local reclaim, and disconnected lock. A further reconnect passed manual lock and unlock on the same transport, local reclaim, and synthetic color checks at maximum error 2/255. The current boot journal shows 9 RDP server starts, 11 graphics negotiations, zero crash records, zero handover restarts, and zero lock errors. These are virtual graphics results.

With the complete fresh lock6 set installed, VM 2225 passed the same interrupted-login and immediate reconnect check. The desktop stayed locked after the interruption, new Mutter capture sessions were denied, the pending property reset to false, and the next login resumed the original session, Shell, and editor. Manual lock and unlock kept the remote transport, local login reclaimed the desktop, and the 3440 × 1440 synthetic color check had maximum channel error 2/255. The fresh boot journal had 6 RDP server starts, 7 graphics negotiations, zero crash records, zero handover restarts, and zero lock errors. `dpkg --audit` was clear.

## Pretrial preparation

The fresh build finished successfully. The ten archives are in `build/resolute/lock6-packages` with a verified `SHA256SUMS` manifest. VM 2225 passed `deploy-resolute audit --locked-rdp-lab` for all ten installed packages after reboot. The laptop's GNOME packages and configuration have not been changed.

The laptop read-only audit found Ubuntu 26.04.1 with the ten expected stock package versions and matching APT candidates. `dpkg --audit` had no findings, and `setup-handoff-user.sh --check` reported that GNOME starts on the desktop. The user's current Desktop Sharing service is enabled and owns port 3389. A live trial must first move away from that connection and turn Desktop Sharing off. The experimental installer requires an explicit physical trial option.

The nonprivileged physical preflight passed its APT transaction simulation. Ten verified stock archives are saved in `build/resolute/lock6-stock`. No laptop packages or configuration were changed. The installer now has an explicit `--allow-physical-trial` option for the lock set, while the default VM restriction remains. Its twelve offline deployment tests pass. The physical installation command and rollback sequence are documented in `docs/deployment.md`.

The test plan is in `docs/TESTS.md`. The experiment notes are in `experiments/locked-rdp/README.md`. Test VMs and build artifacts are under `~/.local/share/rdp-lab` and `build/resolute`.

This file is the durable progress record. Update it after each confirmed result or change in direction.

### Physical login trial, December 25 at 18:43 EST

Windows reached the remote GDM greeter. After password entry Hal switched the local seat, but Windows returned to the greeter. On inspection the existing user session (2) was back in the foreground. GDM reported the same remote client ID on that session and on the remote greeter (c2), while the RDP dispatcher exposed a handover only for c2. The user daemon logged a lock request timeout at 18:41:41. Restarted the user's handover service. A fresh Windows connection is needed to verify recovery.

### Physical retry after the user service restart

The loop repeated. The system RDP service had restarted while desktop 2 already existed. Source inspection found that startup enumeration skipped existing displays without a remote interface, while newly added displays installed a watcher for that interface. A local candidate patch uses the same setup for both. Its diff applied to the saved source in a dry run. The VM regression results are below. A reboot followed by local login after the system RDP service starts is a diagnostic for this startup-order issue.

At 18:48 EST the user confirmed Windows reached the desktop after logging out and back in locally. Hal reported one local user desktop (session 9), the physical seat on the GDM greeter (c8), and one established RDP connection. The desktop had one virtual monitor at 3440 × 1440, 60 Hz, scale 1.0. The user handover service reported zero restarts. This confirms the workaround on physical hardware. The Windows display later showed color corruption.

### Login loop reproduced and fixed in the VM

After a local login and system RDP restart, lock6 transferred the remote ID to the desktop but registered only the greeter. Windows showed the same loop on Hal. With the patched system daemon in VM 2225, the same restart and login sequence resumed session 8 with its original leader, Shell and editor. The client showed 3440 × 1440 at 60 Hz. The boot journal showed zero crashes, handover restarts or lock errors. The VM used FreeRDP without H.264 and the color bars had maximum error 2/255.

The clean lock7 build passed all ten checksums and the VM package audit after reboot. The packaged daemon passed the service restart test with session 5, leader 2369, Shell 2691 and editor 3299 unchanged. The boot journal showed no crash, restart or lock error. The archives are in build/resolute/lock7-packages. Hal runs lock6. The next physical test is the Windows color investigation.

### Windows color corruption

The screenshot on Minerva shows green and purple blocks over parts of the desktop. The session ran from 18:47:37 through local reclaim at 18:54:31 EST. Hal initialized AMD VAAPI and Windows advertised AVC420 and AVC444. To verify actual encoding, a temporary user service override on Hal enables VAAPI timing logs for the next connection. Check for [HWAccel.VAAPI] EncodeFrame[Times] in the user handover journal. Remove the override after the test and restart the user service while local. The file is under $XDG_RUNTIME_DIR/systemd/user/gnome-remote-desktop-handover.service.d/90-color-diagnostics.conf.

### Windows color test, December 25, 2026

Hal's first desktop frame at 3440 × 1440 was logged at 19:05:33 EST (00:05:33 UTC December 26). The user reported being connected at 19:05:49 EST. The AMD VAAPI encoder logged 154 frame timing records by that check. Use the first frame as the start of the color test.

At 19:07:48 EST the user reported severe corruption while still connected, 135 seconds after the first frame. Hal logged a VAAPI H.264 High encode session and 1,125 timing records by that point. The kernel journal showed no matching GPU reset or fault. A temporary runtime override for the user handover service points libva at an empty driver directory for the next service start. The current connection is still using the original encoder. Verify the fallback in the log after reconnect.

The comparison session started at 19:10:10 EST on December 25. Hal logged the first 3440 × 1440 frame and confirmed that VAAPI initialization failed as intended with the temporary empty driver directory. Windows advertised the same H.264 capabilities. The five-minute mark is 19:15:10 EST.

At 19:19:55 EST the user reported a clear image after 9 minutes 45 seconds on the same 3440 × 1440 connection without VAAPI. The earlier accelerated run showed corruption within 2 minutes 15 seconds. The temporary override remains in effect for the current login. Removed extra debug logging from the configuration for the next service start. A longer Windows run will help confirm the workaround.

At 19:32:30 EST the display was still clear, 22 minutes 20 seconds into the comparison. Installed the persistent user drop-in from contrib/90-rdp-color.conf on Hal. The user service manager resolved the same LIBVA_DRIVERS_PATH as the successful test and will create the empty driver directory on startup. The original RDP connection remained active. Verify the next connection after reboot.

### Clipboard trial

Hal runs lock6, which disables the clipboard channel for the entire handover. The opt-in lock8 VM build uses patched Mutter and GNOME Remote Desktop on the lock7 stack. With FreeRDP and X11 clipboard tools, text including Greek characters transferred in both directions before and after lock. While locked, attempts to paste a previously advertised desktop marker and fresh markers from either side failed. The original desktop and connection survived unlock. An earlier test exposed escaped Unicode on incoming text, corrected with explicit UTF-16LE conversion.

The VM logged a lock request timeout during a manual handover service restart while the desktop was inactive. Review that path and test in-flight transfers, file selections and Windows mstsc before installing on Hal. The current physical installation still needs a tested upgrade and rollback path.

### Complete clipboard upgrade and rollback

Built all ten lock8 packages from fresh source, verified both the lock6
and lock8 manifests, and simulated the upgrade on Hal. The VM upgraded
from lock6 to lock8 and passed the version audit after reboot. Restarting
system RDP after local login preserved the original desktop and editor.
Unicode copy and paste passed in both directions before and after unlocking.
The locked desktop blocked fresh transfers and a previously advertised text
selection. After disconnect, the desktop passed the lock check both before
and after restarting the user handover service. The boot journal showed
zero crashes, automatic restarts or lock errors. The earlier timeout occurred
during a manual restart with a new login in progress. The disconnected test
does not rule out that timing race.

The saved recovery command restored all ten lock6 versions in the VM and
the post-reboot audit passed. The next test uses Windows mstsc against VM
2225 via an SSH tunnel. Hal is still on lock6. See docs/deployment.md for
the package-only upgrade and recovery commands.

### Windows clipboard verification

Windows mstsc on the lock8 VM passed the clipboard test. The user reported
that pasting text copied while locked failed and fresh text pasted after
unlock. Session 9, leader 3427 and the same TCP connection survived the
lock. The VM rejected new capture sessions while locked and the user
handover service recorded zero restarts. Hal passed a fresh upgrade
simulation with both manifests verified. The live upgrade requires a
separate SSH terminal and a GNOME sign-out. Hal still runs lock6.
