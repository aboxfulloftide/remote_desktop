# Keeping an authenticated RDP handoff alive during lock

Disposable VM experiment only. These incremental diffs apply to the Ubuntu
26.04 trees after the existing Resolute handoff patches. The normal build
and deployment scripts do not apply them. Keep the four patches together.
With the Mutter change alone, entering the correct remote password
activated the physical console and disconnected the client in testing.

GNOME Shell inhibits remote access on lock. Mutter normally closes existing
sessions during inhibition. The experiment preserves existing RemoteDesktop
and ScreenCast sessions for the handover daemon on an inactive display
session. It checks the D-Bus peer PID, user unit and executable. Creation
of new sessions stays inhibited. After successful reauthentication from
inside the inactive desktop, GDM unlocks that session without activating
its virtual terminal. A separate greeter still handles local reclaim.

## Packaged trial

The `+rdphandoff2~lock3` set adds GNOME Shell and gnome-shell-common to
the eight original packages. Only Shell's locked `unlock-dialog` mode
uses Mutter's `inhibit_for_lock` method. Other callers retain the ordinary
stop-sharing behavior. If the new method is missing, Shell calls the
ordinary method. The original build does not modify GNOME Shell.
Mutter checks the foreground seat class and D-Bus name owner as well as the
peer PID, user unit and executable. A second inhibition closes retained
sessions. For an inactive desktop without a login display, GDM returns
without switching the console if caller or greeter checks fail. The
handover service skips clipboard redirection for the entire connection,
including clipboard file transfers. Use disposable data only.

If the handover connection ends with the user's seat0 desktop still
inactive, GNOME Remote Desktop asks the session's screen saver to lock.
It skips this request when local login has already activated the desktop.
The request depends on a responsive GNOME Shell and a working session bus.
A failed request is logged. The foreground greeter remains important.

In a disposable Resolute builder install the build dependencies for
gnome-shell as well as Mutter, GDM and GNOME Remote Desktop. Use fresh
directories and a trusted source tree.

```bash
export BUILD_ROOT="$HOME/lock-build"
./build-packages.sh patches --locked-rdp-lab
experiments/locked-rdp/collect-packages "$BUILD_ROOT" "$HOME/lock-packages"
```

Copy the package directory and matching checkout to a clean test VM.
Follow [deployment and recovery](../../docs/deployment.md), adding
`--locked-rdp-lab` to preflight, install and post-install audit. The
installer checks for a VM before installing this variant. The backup
records the suffix so the normal offline rollback command works without
a variant flag. Use the lab audit after rollback to check all ten stock
versions. The packages are local builds and the checksums do not authenticate the builder.

### Lock3 package test on December 25, 2026

A disposable Ubuntu 26.04 VM ran all ten lock3 packages. Both lock2 and
lock3 used `DEB_BUILD_OPTIONS="parallel=10 nocheck"` and targeted runtime
checks instead of upstream package test suites.

- Stopping FreeRDP while the desktop was unlocked produced an inactive,
  locked desktop behind the local greeter. Four seconds after stopping
  the client, no established RDP connection remained. New capture and
  control sessions were denied.
- After reconnecting, manual lock and 15-second idle lock each preserved
  the transport through password unlock. The same session leader, Shell
  and editor processes survived. Both remote color checks at 3440×1440
  had a maximum channel error of 2/255. An incorrect password left the
  remote desktop locked.
- Signing in locally while remotely locked reclaimed the same desktop
  without immediately locking it again. On another connection a temporary
  Shell extension invoked ordinary inhibition while unlocked. The RDP
  client disconnected, the desktop locked and the same disconnected
  checks passed. A new client saw the Ubuntu sign-in screen.
- Reauthentication and local reclaim succeeded again with zero service
  restarts. The test extension was removed. Offline rollback restored all
  ten stock package versions, configuration hashes and APT marks. After
  reboot the greeter and SSH were available and port 3389 was closed.

### Lock2 regression test on December 25, 2026

The first ten-package trial preserved the same TCP connection during
manual and idle lock. After both unlocks the 3440×1440 color patches
had a maximum channel error of 2/255. Wrong credentials left the lock
active. Signing in locally reclaimed the same session and editor.

A temporary test extension invoked Mutter's ordinary inhibition method in
the unlocked user session. The RDP socket closed and a new connection
showed the greeter. However, the inactive desktop still had
`LockedHint=no`. This prompted the explicit disconnect lock in lock3.
After authentication the session resumed and another console takeover
passed. Offline rollback, package checks and reboot restored the stock
greeter and configuration. The test extension was removed.

### Earlier lock1 package test on December 25, 2026

The lock1 builder used `DEB_BUILD_OPTIONS="parallel=10 nocheck"`. The upstream
package test suites were skipped. All eight runtime archives matched the
collector manifest. The target was a disposable Ubuntu 26.04 KVM guest
with software rendering, a 1280×800 console and FreeRDP at 3440×1440.
Windows results below refer to the earlier prototype only.

On first install the private installer umask left two new parent
directories owned by root, preventing credential setup. Offline rollback
restored the stock packages and configuration. We removed the two empty
directories created by the failed install and retried after changing setup
to create the directories and TLS files as the service account. The new
install passed the variant audit and started RDP after reboot.

- Manual and 15-second idle locks kept the same connection. The remote
  prompt accepted the correct password. New Mutter ScreenCast and
  RemoteDesktop sessions were denied. A wrong password left the lock in
  place. The normal 300-second idle delay was restored.
- Signing in at the console while remotely locked reclaimed the original
  desktop. In a second run, terminating the client while locked left the
  session locked and inactive. Signing back in remotely restored the same
  desktop, then local authentication reclaimed it again.
- The session, Shell and editor identities survived and the handover
  service had zero restarts. Three post-authentication color checks had
  a maximum channel error of 2/255. These are short checks only.
- After offline rollback all eight versions were stock. After reboot GDM
  and SSH were active, port 3389 was closed, dpkg reported no outstanding
  problems and the original configuration file hashes and APT marks matched.

## Earlier prototype results

In a software-rendered VM with FreeRDP at 3440×1440, manual lock and a
15-second idle lock both showed a locked session. The existing TCP
connection survived password unlock in both cases. The physical seat
remained on its greeter. The same desktop, session leader, Shell and
editor survived. Color bars after each unlock had maximum error 2/255.
Both new ScreenCast and RemoteDesktop creation attempts failed during
lock. A wrong password left the session locked. Local authentication
then disconnected RDP and restored the same desktop at 2560×1080.
The idle delay was restored to 300 seconds.

### Windows mstsc on December 25, 2026

The tester observed a lock and successful password unlock without a
disconnect. The VM recorded the desktop connection at 16:02:29 UTC and
authentication at 16:15:30 UTC. Through 16:16:21 UTC the handover log
showed no disconnect or new graphics negotiation, and Shell kept the
virtual monitor. Session 30, its leader, Shell and editor were unchanged.
The display remained at 3440×1440 at 60 Hz, the local seat showed the
greeter and the handover service reported zero restarts. This run used
virtual graphics.

### Remote login after reboot with Windows mstsc

The patched VM booted at 16:20:29 UTC on December 25, 2026. Only the
local greeter occupied seat0 before the Windows connection. The remote
greeter negotiated RDP at 16:21:14 UTC, followed by the first graphical
user login at 16:21:27 UTC. Session 5 had a single 3440×1440 remote
display at 60 Hz and 100% scaling. The local seat stayed on the greeter.
No local desktop login or approval was needed.

After mstsc disconnected, the local greeter remained active. Signing in
at the console resumed session 5 at 2560×1080. The session leader, GNOME
Shell and editor PIDs were unchanged. There was one graphical user session
and zero handover service restarts.

## Open issues before deployment

- Review peer lifetime, PID reuse, inactive session selection and the
  synchronous bus lookup on the compositor thread.
- Review GDM behavior if caller identification fails or a handoff ends
  during password entry. Ensure a remote unlock can never expose the
  physical desktop on an error path.
- Check locked clipboard and file redirection, stale frames, competing
  clients, disconnect during unlock and repeated cycles. See cases I
  and J in [the test plan](../../docs/TESTS.md).
- Repeat with Windows mstsc against physical AMD graphics.
