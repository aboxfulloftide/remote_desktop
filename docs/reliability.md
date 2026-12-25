# Reliability and SSH recovery trial

Ubuntu 26.04.1 amd64 guests, GNOME 50, patch set from abeffcb, software rendering, FreeRDP 3.33.1 at 3440 × 1440. The lab used three isolated QEMU/KVM guests for the client, repeated handoffs and deployment recovery. No guest port was forwarded beyond host loopback.

## Handoffs

One Wayland session completed 13 remote takeovers and local returns. The console was 2560 × 1080. The session ID, session leader, GNOME Shell PID and text editor PID remained unchanged. The remote display was the only active output during takeover and the local seat showed a greeter. Each return restored the console and released the sleep inhibitor. All 13 remote captures had a worst RGB channel error of 2/255 on the flat-color test. Cycles 3 and 7 started with a confirmed locked desktop.

Cycle 10 returned locally, but a broad client process check counted a separate VM's active FreeRDP client. The client log showed the intended disconnect, the console was active and the target session identifiers matched. After scoping process checks to the target port, cycles 11–13 passed. There were 12 fully automated passes and one manually verified return.

The handover process reported zero systemd restarts. No systemd core dumps or kernel segfaults were found during this boot. Disconnecting at the remote greeter before logging in left the console in control.

## Initial memory observation

Samples taken on the same processes after console reclaim, in MiB. RSS counts resident pages including shared mappings. PSS apportions shared pages among processes.

| Cycle | Handover RSS | Shell PSS |
| --- | ---: | ---: |
| Before first connection | 19.8 | 174.7 |
| 1 | 132.6 | 184.5 |
| 3 | 265.8 | 234.7 |
| 6 | 301.4 | 298.4 |
| 9 | 325.3 | 294.2 |
| 11 | 351.0 | 287.4 |
| 12 | 356.2 | 241.7 |
| 13 | 354.0 | 252.6 |

After a further idle sample, handover RSS remained at 354 MiB, including about 267 MiB of private dirty memory. Short-term growth can reflect reusable allocations. The data cannot establish a leak or a lasting plateau. The [follow-up investigation](memory.md) measures how much of this memory glibc can release after handoff.

## Authentication and network failure

A separate guest was installed using the guarded deployment tool. One deliberately incorrect Ubuntu password produced a PAM rejection. The client remained at GDM and the local session stayed active. Correct authentication transferred control. With unsaved text in the editor, the test disconnected the first virtual NIC and closed the stalled client. Reconnecting through a second virtual NIC at a different address preserved the same session and editor. Saving afterward produced both the original and new text markers. Local reclaim succeeded.

This tested explicit reconnection after a link failure. Real Wi-Fi and Ethernet switching with a shared IP, Windows mstsc, fractional scaling and the AMD encoder still require physical validation.

## Deployment and recovery

Two install and rollback runs completed in the recovery guest. APT simulation selected eight replacements with no removals. Each trial rebooted with system RDP listening and restored stock packages over SSH with GDM stopped. Original configuration file checksums and the full list of APT automatic-install markings matched. The system listener and global handover unit returned to disabled. The original graphical login worked after rollback. An installation attempt from an active graphical user session was rejected before package changes.

The first development attempt exposed an APT local-file error before the packages changed. The final tool uses APT for simulation and dpkg for local installation. Five offline guard checks cover the stock set, a changed candidate, mixed versions, unexpected solver actions and a checksum mismatch. Run them with `python3 test/deploy-checks.py`.

See [deployment and recovery](deployment.md) for the tested procedure and limits.
