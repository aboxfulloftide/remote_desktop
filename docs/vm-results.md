# Ubuntu 26.04.1 handoff trial

Tested the patches at commit `ce95d35` using two disposable amd64 QEMU/KVM guests. Both use the same Ubuntu Server cloud image, verified against the Ubuntu cloud image signing key and SHA-256 manifest. The base disk digest was `3deac6366b7ab3a2f0c60e96292362ec707ea245c8a5d3cbdff02f5afaa6f1c0`.

## Method

- Builder and client VM — 16 vCPUs, 12 GiB RAM, Ubuntu source repositories enabled. Installed the build dependencies for all three packages, build-essential and devscripts. Ran the repository build script with 12 parallel jobs for Mutter and a separate build root for GDM and GNOME Remote Desktop with six jobs. Kept package tests enabled.
- Target VM — 6 vCPUs, 6 GiB RAM, virtio VGA without 3D acceleration, GDM and GNOME Wayland. Saved a powered-off stock image after confirming a console login. Each trial used a separate writable overlay.
- Client — FreeRDP 3.33.1 in Xvfb, 3440 × 1440. The guest RDP listener is forwarded only on the hypervisor loopback interface. QEMU monitor input represents the laptop keyboard. These are direct QEMU tests, not the repository's libvirt suite.
- Stock control — Desktop Sharing displayed a 1280 × 800 image on the larger client canvas. Locking the user session disconnected the client. The stock control used no lock-screen extension.

## Build results

| Ubuntu source | Build | Package test result |
| --- | --- | --- |
| Mutter 50.1-0ubuntu2.6 | Passed | 177 passed, 5 expected failures, 0 unexpected failures. All 84 tests in the separate flaky suite passed. |
| GDM 50.3-0ubuntu0.2 | Passed | 1 passed |
| GNOME Remote Desktop 50.2-0ubuntu0.1 | Passed | 1 passed, 2 skipped because the guest lacked a TPM and hardware EGL acceleration |

The simulator selected eight upgrades and no additions or removals. The target installed all eight packages with the +rdphandoff1 suffix. Checksums matched. The installer used deferred restart followed by a guest reboot. The VM used disposable credentials and file-based storage because no TPM was present.

## Session results

- Remote authentication from a fresh boot created a Wayland session on seat0 without prior console login. The console stayed at the greeter. The client accepted keyboard input. The display defect below affected this path.
- Killing the client abruptly and authenticating again retained the same session ID, leader, GNOME Shell PID and editor PID. Local reclaim also retained them, disconnected FreeRDP and released the sleep inhibitor. Unsaved text typed remotely appeared in the local editor.
- A marker typed on the physical keyboard during remote use did not appear in the document. Remote typing did. The local console showed the greeter.
- Locking the console with loginctl set LockedHint=yes. The remote login took over that session and cleared the lock after authentication.
- Rebooting a fresh overlay of the stock disk restored the original package versions, GDM and a working local desktop.

## Original failure · remote-first clipping

Use a saved 2560 × 1080 console mode at scale 1. Reboot separately for each row. Start the [color check](TESTS.md#reproducible-color-check) in the session and capture the 3440 × 1440 FreeRDP client display. Both cases reported a single Meta-0 monitor at 3440 × 1440.

| First graphical login | Result |
| --- | --- |
| [Console, then RDP](captures/local-first.png) | All 14 bars visible. Worst channel deviation 2/255. Local reclaim restored 2560 × 1080. |
| [RDP before console login](captures/remote-first.png) | Only the upper-left 2560 × 1080 showed the desktop. The rest was dark gray. The 215/255 error reflects missing content. |

The remote-first case also clipped at 1280 × 800 when that was the initial console size. Reconnecting and reclaiming did not fix that session. A separate local-first trial also passed with a 3840 × 2160 console.

## Verified workaround · start GNOME on the desktop

With GNOME Shell 50.1-0ubuntu1.5 and `org.gnome.shell start-in-overview` enabled, a temporary diagnostic extension observed the layout manager still in startup, the overview hidden, a 3440 × 1440 stage and a 2560 × 1080 clip on `global.window_group`. Removing that clip restored the image immediately, but left startup unfinished. The normal cleanup in GNOME Shell's `js/ui/layout.js` removes the clip when startup completes. We did not establish the exact point where the overview animation stalled.

Setting `start-in-overview` to false **before a new session** let GNOME finish startup and clear its own clip. The diagnostic extension was removed before the confirmation runs. No change to the encoder or patched packages was required.

| Saved console size | Login order | Client result |
| --- | --- | --- |
| 1280 × 800 | Remote first | 3440 × 1440, maximum channel error 2/255 |
| 2560 × 1080 | [Remote first](captures/remote-first-fixed.png) | 3440 × 1440, maximum channel error 2/255 |
| 2560 × 1080 | Local first | 3440 × 1440, maximum channel error 2/255 |

All three runs returned to the original console resolution with the same session ID, leader, GNOME Shell and editor processes.

The per-user setup helper checks the effective setting before writing. It leaves desktop startup alone when already configured. These results apply to the GNOME 50 test guest, and the workaround does not repair an already stuck session.

These tests do not establish the cause of the original Windows discoloration. Windows mstsc, AMD encoding, fractional scaling, competing users and mid-authentication network failure remain untested here. See the [subsequent reliability trial](reliability.md) for repeated handoffs and login rejection.
