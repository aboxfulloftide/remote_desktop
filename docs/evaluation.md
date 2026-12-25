# Remote desktop session handoff

One Ubuntu Wayland desktop should follow the user between a laptop and Windows Remote Desktop. Applications and unsaved work stay open across handoffs. A reboot starts a fresh session, which must also be accessible remotely.

## Research decision · 2026-12-24

Evaluate the [Ubuntu 26.04 port](https://github.com/westonfw/gdm-rdp-remote-session-swapping/tree/eddd483727f4c7bf7bb41fbc6c0ebbce71d2aeca) of [wrouesnel's session handoff project](https://github.com/wrouesnel/gdm-rdp-remote-session-swapping) first. It keeps Windows mstsc and the existing GNOME RDP stack. GDM reauthenticates the user, Mutter switches physical and virtual outputs, and GNOME Remote Desktop transfers control. The console should display the login screen during remote use. Local authentication should disconnect the remote client.

The [pinned source revisions](https://github.com/westonfw/gdm-rdp-remote-session-swapping/blob/eddd483727f4c7bf7bb41fbc6c0ebbce71d2aeca/patches/resolute/versions) match the laptop's installed source versions.

| Component | Installed and targeted |
| --- | --- |
| gdm3 | 50.3-0ubuntu0.2 |
| mutter | 50.1-0ubuntu2.6 |
| gnome-remote-desktop | 50.2-0ubuntu0.1 |

The port author reports successful handoffs on other hardware. Windows mstsc, AMD Radeon 8060S, color fidelity and native ultrawide geometry remain unverified here. This approach still uses GNOME's encoder. The project's optional software rendering setting for the greeter does not establish that the user desktop is software encoded.

## Alternatives

- [Stock GNOME](https://ubuntu.com/desktop/docs/en/26.04/how-to/share-your-desktop-remotely/) offers sharing and remote login. Mirroring worked with default mstsc settings but exposed the local display. Extend created a second workspace. Avoid terminating an existing session at the login prompt.
- [Allow Locked Remote Desktop](https://github.com/jikamens/allow-locked-remote-desktop) allows access while locked. Unlocking also exposes the physical desktop.
- [NoMachine](https://kb.nomachine.com/AR07M00851) supports physical desktop sharing, with limitations on local input locking under Wayland.
- [Sunshine virtual monitor work](https://github.com/ramos-adrian/VirtualMonitorForSunshineWayland) offers a display alternative. GDM authentication and exclusive handoff would still need validation.

## Evaluation plan

1. Record stock behavior using [the test matrix](TESTS.md). Keep the existing working connection available.
2. Review the pinned patches and installer, focusing on authentication, credentials, session ownership and disconnect cleanup. Check [licensing and update discussion](https://github.com/wrouesnel/gdm-rdp-remote-session-swapping/issues/1) before copying or distributing code.
3. Build from matching Ubuntu sources in an isolated amd64 VM. Reject unexpected revisions or patch fuzz. Test in a second disposable graphical VM with a snapshot and independent console. Use test accounts. Do not expose RDP outside the test LAN. Start with stock extensions and only the system RDP listener.
4. Run the VM tests, restore the snapshot and confirm the original login path works. Stop on any failure involving authentication, console exposure, lost work or recovery.
5. Only after VM success, schedule a separate hardware trial with saved work, recovery media, stock packages and settings backups. Confirm independent recovery access. Repeat the tests on AMD hardware. Recheck compatibility after Ubuntu updates. Avoid indefinite holds on security-sensitive packages.

## Initial code review

- The Resolute patches span 24 files. Review the transition between GDM reauthentication, Mutter hiding physical outputs and the handover daemon checking the seat is inactive. Test interrupted transitions in both directions.
- The installer checks for patched package suffixes. Its deferred restart option still writes configuration and starts the system listener. Check for a conflicting per-user listener on 3389 before testing. Back up GDM configuration separately because rewriting it can remove comments.
- The existing remote login helper starts FreeRDP at 1600 × 900 with certificate checks disabled. Use only isolated test machines. Repeat with Windows mstsc and verify the server certificate independently.
- The background test changes client firewall rules. Recover the VM snapshot after an interrupted test. The existing VM scripts do not demonstrate correct AMD color output.
- The first proposed change before use outside the lab is to keep gateway secrets out of command arguments, including the call to grdctl.
