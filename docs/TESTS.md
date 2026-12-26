# Handoff acceptance tests

See [initial results](vm-results.md) and [reliability and recovery](reliability.md) for the VM runs. Physical Windows and AMD checks remain separate.

Use default Windows mstsc settings on a 3440 × 1440 display. Record Windows version, HDR and client scaling, Ubuntu package versions, GPU driver and negotiated codec if available. Use synthetic data. Exclude passwords and personal screen content from logs.

Before each handoff, open an unsaved document with a unique marker and a persistent terminal. Record the session ID and leader using loginctl, the user GNOME Shell PID, terminal PID, and gdctl show output. Repeat after handoff. A matching username alone does not demonstrate continuity.

| ID | Procedure | Pass condition |
| --- | --- | --- |
| A | Compare stock mirroring with the patched VM using identical client defaults. | Document session identity, resolution, latency and color differences for each run. |
| B | Start locally, connect remotely and authenticate. Repeat from a manually locked desktop and after idle blanking. | Same session, processes and unsaved marker. Console shows only the greeter. No local approval required. |
| C | Type a harmless marker on the physical keyboard while remote, then reclaim locally with valid credentials. | Local input cannot reach remote apps. Local reclaim ends remote control and restores the same apps. |
| D | Reboot the VM, connect before any local login, open an unsaved document remotely, then sign in locally. | One new session after boot. The local login reuses it and preserves the document. |
| E | Try incorrect credentials, a different account and a second client during handoff. | No unauthorized view, input or unlock. At most one client controls the desktop. |
| F | Close mstsc, interrupt the network during authentication and during editing, then reconnect or reclaim locally. | No exposed console, orphan session, crash or lost marker. Either authenticated recovery path works. |
| G | Repeat B and C ten times, including a Wi-Fi to Ethernet switch during one connection. | Reconnection is allowed. No duplicate sessions or stuck displays. Check logs for crashes. |
| H | Restore the VM snapshot. | Stock login, local display and original package versions return. |
| I | While connected, lock manually and then repeat with idle lock. Record the established TCP socket and client PID. Wake the lock screen and authenticate inside RDP. | Same socket and client throughout. No desktop content or app input while locked. New capture and control requests fail. Correct credentials restore the original desktop. |
| J | While remotely locked, reclaim locally and repeat with a transport drop. Check clipboard and file transfer while locked. | No new clipboard or file data crosses the lock. Local reclaim disconnects the client. A lost transport requires authentication and leaves the desktop secured. |

For case I, run `./test/locked-handover` as the desktop user over SSH in
the test VM during lock. It checks the foreground greeter, lock state,
established transport and rejection of new Mutter sessions. Compare the
socket before and after unlock separately and inspect the client display.
The check expects the default guest port 3389.

For the lock trial, also test a normal stop-sharing request while the remote
desktop is unlocked. In the disposable VM, invoke the standard Mutter
`inhibit_remote_access()` followed by `uninhibit_remote_access()` from
a test Shell extension. The existing RDP transport must terminate, the
local greeter must remain foreground and the desktop must require a new
authentication. Disable and remove the test extension after the check.
Run `./test/locked-handover --disconnected` over SSH before starting
another connection. Repeat after closing the client on an unlocked
desktop. A greeter alone does not prove the background desktop locked.
Finally, sign in locally during a connection and verify the foreground
desktop stays unlocked after the handover daemon releases the transport.

## Clipboard trial

Use disposable strings on each side. Enable clipboard sharing in the
client. Copy a Unicode text marker from the client into the desktop editor,
then copy a different marker from the editor to the client. Repeat with
a fresh marker after unlocking the same connection.

While locked, change the selection on each side independently. A new
marker must never reach the other side. Also try requesting an advertised
text selection from before the lock and interrupting an outstanding read
with a lock. Check that the service denies reads and writes until unlock.
Test a file selection and confirm no file contents are transferred. Check
that the remote connection survives the lock and that new clipboard data
works again after unlock.

### Windows clipboard test on the lab VM

On Windows, open PowerShell and keep this SSH tunnel open during the test.

```powershell
ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:15389:127.0.0.1:15389 matheau@192.168.1.50
```

Open a second PowerShell window and run `mstsc /v:127.0.0.1:15389 /prompt`.
In Show Options → Local Resources, enable Clipboard. Use the disposable
VM's gateway and lab accounts. The lab passwords are in the private files
`~/.local/share/rdp-lab/gateway` and `~/.local/share/rdp-lab/pass` on Hal.
Use synthetic text in Notepad and GNOME Text Editor. Use fresh markers
after unlocking. Close the test window and stop the tunnel with Ctrl+C.

## Restart with a desktop already running

In the disposable VM, sign in locally, open the marker editor and record
the output of `test/handoff-owner local 1280x800 0`. Restart only the system
service with `sudo systemctl restart gnome-remote-desktop.service`. Connect
and authenticate remotely without signing out locally. Compare the output
of `test/handoff-owner remote 3440x1440 1` to the original four fields.
Confirm the client displays the desktop and the physical seat shows the
greeter. A return to the user picker with only a greeter handover object
is the lock6 regression.

## Two clients and a canceled login

Use separate clients A (3440×1440) and B (1920×1080), one test account,
one Shell process and one GNOME Text Editor marker. Use SSH in the guest.
The arguments to `test/handoff-owner` are the expected owner, display mode
and number of established RDP sockets on port 3389. The four output fields
are session ID, session leader PID, Shell PID and editor PID. Compare each
successful result to the baseline. Inspect both clients as well. A socket
at a remote greeter does not imply control of the desktop.

| Action | Expected check |
| --- | --- |
| Sign in locally | `test/handoff-owner local 1280x800 0` |
| Authenticate A, leave B at the remote greeter | `test/handoff-owner remote 3440x1440 2` |
| Cancel B at its password prompt | `test/handoff-owner remote 3440x1440 1` |
| Reconnect B and authenticate | A exits. `test/handoff-owner remote 1920x1080 1` |
| Reopen A to the password prompt, then sign in locally | B exits. A still sees the prompt. `test/handoff-owner local 1280x800 1` |
| Submit valid credentials on A and interrupt the connection just after submission | If the desktop left the console, wait for the five-second handoff check and run `test/locked-handover --disconnected`. If it never left, verify the original local owner instead. |
| Reconnect A and authenticate within 30 seconds of the interrupted login | `test/handoff-owner remote 3440x1440 1` with the original session and processes. The handover service must not need a restart. |
| Repeat reconnect after the handoff deadline | `test/handoff-owner remote 3440x1440 1` with the original session and processes. |
| Sign in locally | `test/handoff-owner local 1280x800 0` even after the handoff deadline |

Before rebooting the disposable VM, check all handover processes. The
desktop daemon's restart count omits the separate greeter daemons. Run
the following from the guest checkout with access to the boot journal.

```bash
sudo journalctl -b --no-pager -o cat | ./test/handoff-log
```

Exit 1 means crash, restart or lock errors. Exit 2 means the input
did not contain both server startup and graphics negotiation. Counts
describe log records, so one crash can produce several matching lines.
Use a fresh boot and inspect failures in context. A clean log cannot
establish that the desktop actually locked.

## Physical AMD and Windows checks

- Confirm one usable remote output at 3440 × 1440 with no second desktop or inaccessible windows. On reclaim verify 2560 × 1600 at 165 Hz with the original fractional scaling and working keyboard and pointer.
- Display a known sRGB test image with grayscale steps, saturated patches, gradients and small colored text. Compare a source screenshot with Windows captures at 1:1 before and after scrolling, reconnecting and 30 minutes of use. Sample patch interiors. Record channel values, range clipping, tint and artifacts. Check physical display appearance separately from screenshots.
- If colors differ, change one variable per run. Test Windows HDR off, a second client, and a verified software encoding path for the user session if available. Restore each setting. Do not assume hardware initialization proves which codec encoded a frame.
- Verify copy and paste, shortcuts, pointer alignment, audio and window placement. Confirm automatic lock still works after disconnect. Record sleep separately because a suspended host cannot accept RDP without waking.

Record each case as pass, fail or blocked with time, environment, observed result and recovery steps. A VM pass cannot validate physical GPU behavior.

### Reproducible color check

Run `python3 test/color-bars.py` in the graphical test session with GTK 4 and PyGObject installed. The window fills one monitor with 14 vertical bars. Move the pointer away from the center line, dismiss any overlays and wait for the image to settle. Capture the full client desktop as a PNG at 1:1, excluding any window borders or black padding. Close the test window with Alt+F4.

On a system with Pillow, run `python3 test/color-bars.py --capture screenshot.png`. The checker samples each bar at the top, middle and bottom, plus three points on the rightmost column. It prints the coordinates and RGB values of failing samples. Keep the pointer and notifications clear of those locations. Exit status 1 indicates a channel differs by more than the chosen tolerance (default 5 out of 255). Use the same tolerance for both clients. This is a simple regression check for flat colors. It does not measure edge artifacts, color shifts during motion or the monitor's final output.

### Remote-first clipping regression

1. Confirm that the historical failure is detected. Run `python3 test/color-bars.py --capture docs/captures/remote-first.png` and expect exit 1. The local-first and remote-first-fixed captures must exit 0.
2. Check the startup preference in the target account, apply the per-user workaround if needed and reboot the guest. Do not sign in through its console.
3. Use a 3440 × 1440 client. Log in at GDM, confirm `gdctl show` lists a single virtual monitor at that resolution and check for the user session's GNOME Shell startup completion message. A correct mode alone is insufficient.
4. Measure the screenshot, then verify console reclaim preserves the session ID and restores the physical display. Repeat from saved 1280 × 800 and 2560 × 1080 console configurations. Repeat once with console login first.

### Standalone AMD codec check

Run `./test/vaapi-ultrawide /dev/dri/renderD128` with FFmpeg and ffprobe
available. Select the render node for the intended GPU. It generates
180 synthetic frames at 3440×1440, encodes them using H.264 High with
VA-API, decodes them and reports the minimum per-frame PSNR against
the original bars. It does not read the desktop or measure live RDP.

On December 25, 2026, the Radeon 8060S with Mesa 26.2.4 and FFmpeg
8.0.1 completed two runs with all 180 frames and minimum PSNR 66.27 dB.
The source rate of 60 Hz is input metadata. This check does not establish
real-time throughput, render-node access after switching seats, or Windows
color stability.
