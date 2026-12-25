# Keeping an authenticated RDP handoff alive during lock

Disposable VM experiment only. These incremental diffs apply to the Ubuntu
26.04 trees after the existing Resolute handoff patches. The normal build
and deployment scripts do not apply them. Keep both changes together.
With the Mutter change alone, entering the correct remote password
activated the physical console and disconnected the client in testing.

GNOME Shell inhibits remote access on lock. Mutter normally closes existing
sessions during inhibition. The experiment preserves existing RemoteDesktop
and ScreenCast sessions for the handover daemon on an inactive display
session. It checks the D-Bus peer PID, user unit and executable. Creation
of new sessions stays inhibited. After successful reauthentication from
inside the inactive desktop, GDM unlocks that session without activating
its virtual terminal. A separate greeter still handles local reclaim.

## Results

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

- Scope the exception to screen locking and a specific authenticated
  handoff. The current hook also receives other inhibition requests.
  Review peer lifetime, PID reuse, inactive session selection and the
  synchronous bus lookup on the compositor thread.
- Review GDM behavior if caller identification fails or a handoff ends
  during password entry. Ensure a remote unlock can never expose the
  physical desktop on an error path.
- Check locked clipboard and file redirection, stale frames, competing
  clients, disconnect during unlock and repeated cycles. See cases I
  and J in [the test plan](../../docs/TESTS.md).
- Repeat with Windows mstsc against physical AMD graphics.
