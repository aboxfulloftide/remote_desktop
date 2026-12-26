# Local ⇄ RDP desktop session handoff for Ubuntu

## Ubuntu 26.04 evaluation fork

See the [VM results and comparison captures](docs/vm-results.md) before installing. The VM needs desktop startup instead of Activities overview to avoid a clipped image after remote-first login.

This fork tracks [westonfw's GNOME 50 port](https://github.com/westonfw/gdm-rdp-remote-session-swapping/tree/port/ubuntu-26.04) of [wrouesnel's handoff patches](https://github.com/wrouesnel/gdm-rdp-remote-session-swapping). The first target is Windows Remote Desktop at 3440 × 1440 with an AMD Wayland host.

Start with the [evaluation plan](docs/evaluation.md) and [acceptance tests](docs/TESTS.md). Run `./test/check-resolute` on an unpatched reference host to compare package versions and check script syntax and patch structure. This does not build or install packages.

**Use disposable VMs for the upstream installation and test instructions below.** The setup script rewrites GDM configuration, starts system RDP and normally restarts the display manager. The installer now asks for the gateway password in a terminal. The upstream VM test helpers still pass disposable test credentials in command arguments. Use throwaway lab credentials only.

### Per-user setup for Ubuntu 26.04

Before the first remote login, run the following in the target user's session without sudo. The check also runs as part of `./test/check-resolute` on the reference system.

```sh
./setup-handoff-user.sh --check
# Only if the check reports that Activities opens at startup
./setup-handoff-user.sh --apply
```

This changes only the user's GNOME startup view. Activities remains available with Super. The preference takes effect on a **new GNOME session**. Disconnecting and reconnecting to a clipped session keeps the old state. Save work before signing out. To restore a previously enabled overview, run `gsettings set org.gnome.shell start-in-overview true`, or use `gsettings reset org.gnome.shell start-in-overview` to inherit the distribution default.

The setting alone does not enable session takeover. The three patched packages and system login configuration below are still required.

## Installation and recovery trial

See the [13-cycle reliability report](docs/reliability.md) for network tests and the [memory investigation](docs/memory.md) for the follow-up on idle RAM usage. For Ubuntu 26.04 use the [guarded deployment and offline recovery procedure](docs/deployment.md) in a VM. The direct upstream package commands below omit the recovery backup. Run `./deploy-resolute audit` after refreshing APT indexes to check the installed packages against the pinned versions and current update candidates.

## Upstream documentation

Patches for mutter, gdm3 and gnome-remote-desktop that hand the real GNOME Wayland session on the physical
seat to a Remote Login RDP client and back, Windows-style. A remote logon locks the console onto the GDM
greeter and takes over the session; logging in locally takes it back and disconnects the remote client.

## Ubuntu 26.04 (Resolute)

The GNOME 50 port is in `patches/resolute/`. It targets Ubuntu's GDM 50.3,
Mutter 50.1 (ABI 18) and GNOME Remote Desktop 50.2. The exact source revisions
are recorded in `patches/resolute/versions`. The original Ubuntu 24.04 patches
remain in `patches/`.

Build on an amd64 Resolute build VM with source repositories enabled, the
three packages' build dependencies and `devscripts` installed. Use a fresh
output directory for each build.

```bash
export BUILD_ROOT="$HOME/build/rdp-resolute-1"
./build-packages.sh patches
```

The build selects the release's patches, requests each listed Ubuntu source
revision and checks that it applies without fuzz. It writes the binary packages
under `$BUILD_ROOT/{mutter,gdm3,gnome-remote-desktop}-src/`. To stage a test
installation in a disposable Resolute VM, run the following there, with
`BUILD_ROOT` pointing at the copied build outputs. Installing display-manager
packages can interrupt a graphical login. Take a VM snapshot first. Install
`pkexec` in minimal test images so GNOME's service helper can enable RDP.

```bash
sudo apt install \
  "$BUILD_ROOT"/mutter-src/{libmutter-18-0,gir1.2-mutter-18,mutter-common,mutter-common-bin}_*.deb \
  "$BUILD_ROOT"/gdm3-src/{gdm3,libgdm1,gir1.2-gdm-1.0}_*.deb \
  "$BUILD_ROOT"/gnome-remote-desktop-src/gnome-remote-desktop_*.deb
sudo ./setup-gnome-handoff.sh --defer-restart <rdp-gateway-user>
```

The setup command configures remote login and defers the explicit service
restarts. From SSH or a text console **inside the test VM**, run
`sudo systemctl restart gdm3 && sudo systemctl restart gnome-remote-desktop.service`
to load both updated daemons. A VM reboot also loads the updated components.
Use the VM snapshot
to restore the full pre-test package, credential and configuration state.
Changing `RemoteLoginTakeover` to `false` takes effect on GDM's next startup.
An existing seatless Remote Login desktop keeps its original logind seat
assignment. Save work in that desktop and sign out during the deployment
window. The next new desktop can then be opened on seat0.

### GDM 50.3 validation on Ubuntu 26.04.1 amd64

The handoff patch applies without fuzz to Ubuntu's `50.3-0ubuntu0.2`
source and retains the PAM environment filtering from CVE-2026-133445.
Remote takeover reauthenticates without inheriting the local session's
PAM environment. The GDM test suite passed. An APT simulation selected the
three GDM runtime packages for upgrade and no removals.

On a physical system with an ASPEED controller and an NVIDIA RTX 5070, the
console reclaimed the same Wayland session after GPU memory was freed.
With the software-encoding option below, the next RDP login reclaimed that
session again. The session leader and GNOME Shell process survived the
round trip.

### Optional software encoding for the RDP greeter

If both CUDA and Vulkan initialization fail for the temporary RDP login
screen and the client disconnects before login, install the systemd drop-in
from the repository root.

```bash
sudo install -D -m 0644 contrib/90-greeter-software-rendering.conf \
  /etc/systemd/user/gnome-remote-desktop-handover.service.d/90-greeter-software-rendering.conf
```

The next temporary greeter uses software encoding. The drop-in selects it
only for GDM greeter accounts, so the user desktop can still use hardware
encoding. Remove the drop-in to restore the default on future greeters.
If the physical screen goes black during reclaim and the NVIDIA kernel
driver reports allocation failures, free GPU memory before trying again.

### Windows RDP color corruption on AMD

On Hal, Windows Remote Desktop displayed green and purple blocks at
3440 × 1440 within 135 seconds of starting a VAAPI H.264 session. With
VAAPI disabled for the user handover service the display stayed clear
for over 22 minutes. The fallback may use more CPU or bandwidth.

To apply the workaround for the desktop user, run from the repository root.

```bash
install -D -m 0644 contrib/90-rdp-color.conf \
  "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/gnome-remote-desktop-handover.service.d/90-rdp-color.conf"
systemctl --user daemon-reload
```

The service creates an empty driver directory at startup. The setting
takes effect at the next service start, including after reboot. To apply
it immediately, return to the local desktop and restart
`gnome-remote-desktop-handover.service` with `systemctl --user restart`.
Restarting during remote use disconnects the client. After connecting,
check the user service journal for `Did not initialize VAAPI`.
To restore hardware encoding, remove the drop-in and reload the user
service manager before the next service start.

### Optional software cursor for the Ubuntu Wayland session

If GNOME Shell crashes while the physical console reclaims the session,
check the crash trace for `gbm_bo_destroy()` during KMS hardware cursor
cleanup. To bypass that path, install the per-user systemd drop-in from the
repository root.

```bash
install -D -m 0644 contrib/90-rdp-software-cursor.conf \
  "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/org.gnome.Shell@ubuntu.service.d/90-rdp-software-cursor.conf"
systemctl --user daemon-reload
```

Save your work, then sign out and sign back in to apply the setting. To
verify it, check the new session log for `Disabling hardware cursors`.
To restore the default, remove the drop-in, reload the user service
manager, and sign out and back in.

On the same Ubuntu 26.04.1 system with an ASPEED controller and an RTX 5070,
one console → RDP → console round trip passed with the software cursor and
the RDP greeter's software encoding enabled. The Strata model stayed loaded
with `--set vram-reserve-mib=1024`. Both directions preserved the same
Wayland session and GNOME Shell process. Reclaiming the console restored
both physical monitors and disconnected the RDP client as expected.

### Mutter 50.1 virtual-monitor VRAM fix

The Resolute build uses Ubuntu's `50.1-0ubuntu2.6` source and includes an
upstream fix that releases virtual-monitor framebuffers when the display
configuration changes. Mutter used to keep references to those offscreen
buffers in a list for native scanout surfaces. The fix comes from
[Mutter MR !5197](https://gitlab.gnome.org/GNOME/mutter/-/merge_requests/5197).

The virtual-monitor regression check verifies that the framebuffer is freed
when its monitor is removed. The check failed without the backport and
passed with it. The monitor configuration, native virtual monitor, native
screen cast, persistent virtual monitor and remote desktop suites all
passed with software rendering.

On Ubuntu 26.04.1 with an RTX 5070 and an ASPEED controller, three
console → Thincast RDP → console round trips retained the same Wayland
session and GNOME Shell process. The software cursor and greeter software
encoding were enabled. Strata stayed loaded at 8,196 MiB with a 1,024 MiB
reserve. The median of the last three samples in each console interval was:

| Console state | GNOME Shell (MiB) | Free GPU memory (MiB) |
| --- | ---: | ---: |
| Before switching | 942 | 1,767 |
| After round trip 1 | 903 | 1,489 |
| After round trip 2 | 646 | 1,925 |
| After round trip 3 | 666 | 1,481 |

The RDP handover process retained about 207 MiB after each console reclaim.
On the third reclaim, free GPU memory briefly dropped to 234 MiB and the
NVIDIA driver logged an NVKMS buffer allocation failure. Free GPU memory
then recovered. The backport addresses retained virtual framebuffers.
Reclaim can still hit transient GPU memory pressure.

### Initial Resolute port checks with GDM 50.1

The three original patches applied to their pinned sources without fuzz.
All eight runtime packages built and installed together in the test VM.
An APT simulation selected eight upgrades and no removals. A test downgrade
to the corresponding Ubuntu packages restored the Wayland greeter and the
RDP listener on port 3389.

GDM's common tests passed. Mutter's monitor configuration, native virtual
monitor, screen cast, persistent virtual monitor, input capture and remote
desktop tests passed using software rendering. The virtual-monitor regression
case checks that frames continue while the session is paused. GNOME Remote
Desktop's FreeRDP loopback test passed. Seventeen additional Mutter tests
covering monitor layout, hotplug, cursor handling and KMS helpers also passed.

With a private D-Bus dispatcher and simulated logind seat state, the handover
daemon rediscovered a removed and recreated destination, refused an active-seat
connection and streamed an 800 × 600 frame from an inactive seat. Changing that
seat back to active disconnected the client with `ERRINFO_LOGOFF_BY_USER` and
released the sleep/idle inhibitor. Five consecutive reruns passed.

In an Ubuntu 26.04 QEMU guest with virtio-gpu, real GDM/PAM and FreeRDP,
the first remote login opened an inactive Wayland session on seat0. Mutter
exposed one virtual remote monitor. The local console stayed on GDM, and
console keystrokes did not reach the remote application. Logging in on the
console reclaimed the same session and application PID, restored the virtual
machine's physical connector and disconnected FreeRDP with
`ERRINFO_LOGOFF_BY_USER`. On the reverse path an incorrect password left the
console active, and a correct password handed the same desktop back to RDP.
Locking the remote desktop disconnected the client. Authenticating again at
GDM unlocked the same background session. Forcibly stopping the client and
reconnecting also preserved the application process.

A second test started a fresh desktop at the VM console. An independent
FreeRDP client took it over, entered five strings that matched the application's
contents exactly, and disconnected when the console reclaimed the same session
and application. One initial connection timed out at GNOME Remote Desktop's
30-second handover limit before the remote greeter was ready. Reconnecting
succeeded. Two earlier automated input sequences repeated characters when
both client and server ran inside the same CPU-emulated guest. Three later
sequences there matched. The cause of the repeated input is undetermined.
With `RemoteLoginTakeover=false`, the first connection during service startup
also timed out. After reconnecting, a fresh authenticated login opened a
standard active remote Wayland session with no seat assigned.

## How it works

| Event | What happens |
|---|---|
| Remote RDP logon (system gnome-remote-desktop on :3389, gateway credentials) and user login at the remote GDM screen | GDM re-authenticates the user against their **existing seat0 session**. It switches seat0 to a login screen and waits until the session is inactive (mutter releases KMS and local input). It then unlocks the session and hands its remote id to gnome-remote-desktop, which redirects the client to the handover daemon inside that session. That daemon streams a virtual monitor, and the virtual monitor is the whole desktop while physical outputs are hidden. |
| While remote | Console shows only the GDM greeter; local keyboard/mouse only reach the greeter; sleep/idle is inhibited |
| Local login at the seat0 greeter | GDM switches back to the session (stock reauth path). The session becomes active, mutter restores the physical outputs, and the handover daemon disconnects the client with `ERRINFO_LOGOFF_BY_USER` |
| Remote logon again | Takeover repeats (RemoteId change path) |
| Remote logon while the user has **no** session | GDM starts the session **in the background on seat0**: it gets its own VT, GDM doesn't switch to it, and it is not marked remote. The console stays on the greeter, the session goes straight to the remote client, and mutter starts paused. It is then an ordinary local session: a local login takes it over, and later remote logons take it back. |

Enabled by `RemoteLoginTakeover=true` in `[daemon]` of `/etc/gdm3/custom.conf` (default false). With it off,
behaviour is stock: the "Session Already Running" dialog when a local session exists, and a seatless headless
session when none does. **GDM reads `custom.conf` only at startup:** restart gdm (or reboot) after changing it.
`setup-gnome-handoff.sh` does this, and `test/check-gdm-config` verifies it.

### Patches (`patches/<pkg>/` series; `patches/<pkg>-rdp-session-handoff.patch` combined)
- **mutter**
  - `renderer`: pausing a session (inactive on its seat) no longer stops the frame clocks of virtual-monitor views.
  - `monitor-manager`: while paused, physical monitors are left out of the layout if virtual monitors exist.
  - `launcher`: syncs the real logind Active state after startup, so a session started in the background is paused
    and later resumes correctly.
  - `eis`: fixes an upstream double close of the libeis fd. With handoff timing it crashed gnome-shell on reclaim
    (libudev `safe_close` abort).
- **gdm3**
  - `RemoteLoginTakeover` option. The remote greeter may re-authenticate a local seat session; GDM then switches
    seat0 to the greeter, waits for the session to go inactive, unlocks it, and exports `RemoteDisplay` (RemoteId,
    SessionId) on its `GdmLocalDisplay`.
  - Background seat0 sessions for remote logins with no existing session: a new worker method `SetSessionSeat`
    (seat0, local, no `PAM_RHOST`, `XDG_SEAT`), and `GdmSession` background mode (`LOGIND_MANAGED`, so a new VT
    that GDM doesn't jump to).
  - `switch_to_compatible_user_session()` guard: never activate or unlock an incompatible session.
  - Quiet remote display factory.
- **gnome-remote-desktop**
  - Handover daemon in local seat sessions: it waits for a takeover instead of giving up, refuses clients while the
    session is active, disconnects the client when the session is reclaimed, holds a sleep inhibitor while a client
    is attached, and never logs out a local session.
  - System daemon: follows RemoteId changes on late-known displays.
  - Fixes an upstream `GVariant` double unref.
  - Fixes a use-after-free in the system daemon. After a handover was aborted (client went away mid-handover), the
    next remote logon to the same session crashed the daemon.

### Ubuntu 24.04 build and installation
```
# in an Ubuntu 24.04 build machine with deb-src enabled and build-deps installed:
./build-packages.sh patches                    # -> ~/build/<pkg>-src/*.deb (+rdphandoff1)
sudo apt install ./mutter-src/{libmutter-14-0,mutter-common,mutter-common-bin,gir1.2-mutter-14}_*.deb \
                 ./gdm3-src/{gdm3,libgdm1,gir1.2-gdm-1.0}_*.deb ./gnome-remote-desktop-src/gnome-remote-desktop_*.deb
sudo apt-mark hold libmutter-14-0 mutter-common mutter-common-bin gir1.2-mutter-14 gdm3 libgdm1 gir1.2-gdm-1.0 gnome-remote-desktop
sudo ./setup-gnome-handoff.sh <rdp-gateway-user>   # then reboot
```
RDP clients connect to port 3389 with the gateway credentials, then log in as themselves on the remote GDM screen.
The client must support server redirection (mstsc, FreeRDP 3, Remmina) and the RDP Graphics Pipeline (GFX).
gnome-remote-desktop 46 drops clients without GFX ("Client did not advertise support for the Graphics Pipeline"). In
Remmina, set the colour depth to one of the "GFX" options.

### Ubuntu 24.04 test results (VMs only)
`test/gnome-prepare.sh` reboots the target and logs in locally via `virsh send-key`. `test/gnome-e2e.sh` then runs N
remote-takeover and local-reclaim cycles. It checks seat/session state, monitor layout (DisplayConfig), the sleep
inhibitor, streaming, remote vs physical input (via a saved file), and the remote disconnect reason.
Result: 61/61 over 5 cycles. `test/gnome-e2e-background.sh` starts from a boot with no local session: a remote logon
creates the background seat0 session. It then checks the session survives an abrupt client drop and an aborted
handover (redirected reconnect blocked with iptables on the client VM) and is taken over again after each. The console
then takes it over, and N normal cycles follow (53/53 with 2 cycles). Also checked by hand: a locked session is unlocked for the remote user, the stock dialog
appears with the option off, and stock headless remote login works with no local session.

### Ubuntu 24.04 known limitations
- Background seat0 sessions need a graphical seat0 with VTs. Otherwise GDM falls back to the stock headless session.
- A background session takes up a VT on seat0 for as long as it runs, like any other logged-in session.
- The first remote session after boot occasionally drops one key chord (seen once: a Ctrl+S didn't register).
- The Ubuntu Dock extension logs a harmless `g_signal_connect_object` assertion on each monitor layout change.
- Tested with virtio-gpu (no 3D). Rendering on the card fd after DRM master is dropped should be checked on real GPUs,
  especially NVIDIA.
- The mutter DisplayConfig `GetResources` legacy call still lists physical outputs while hidden; `GetCurrentState` is
  consistent.
