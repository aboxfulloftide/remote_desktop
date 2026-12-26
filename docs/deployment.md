# Ubuntu 26.04 deployment and SSH recovery

This is the lab procedure for a stock amd64 Ubuntu 26.04 machine. It changes the display manager, compositor and RDP service. It does not change the firewall or enable SSH. Use a trusted LAN, a separate client with working SSH and sudo, and an independent disk snapshot or backup. Save work first. A package installation can interrupt the graphical session.

## Check the package plan before signing out

Run this as the desktop user from a trusted checkout with the built packages.
Choose a new output directory for each run.

```sh
./deploy-resolute preflight build/resolute/packages build/resolute/stock
```

This checks the installed versions and APT candidates, verifies the eight
patched packages, downloads any missing stock packages and simulates the
installation. It saves verified stock archives only after simulation succeeds.
It does not test a login or save system configuration. The regular build
excludes the [experimental lock changes](../experiments/locked-rdp/README.md).
A successful simulation does not qualify those changes for live use.
The separate VM-only build includes ten packages. Its additional two are
gnome-shell and gnome-shell-common. Use the matching experiment checkout,
including `experiments/locked-rdp/versions`. Select `--locked-rdp-lab` for
preflight, installation and each audit of the ten packages. The eight-package
examples below describe the standard build.
Never mix packages from different variants.

### Clipboard upgrade from lock6

The clipboard trial uses all ten lock8 packages. The upgrade checks the
installed lock6 versions, validates both manifests and simulates the
transaction. It preserves the existing RDP credentials and configuration.
The recovery command restores lock6 from the backup created at upgrade time.

Run the preflight from the checkout as the desktop user.

```sh
./deploy-resolute clipboard-preflight build/resolute/lock6-packages build/resolute/lock8-packages
```

For an upgrade, save work, disconnect RDP and sign out of GNOME. Use a
tested SSH terminal. On physical hardware the command requires the explicit
physical trial flag. Omit that flag in the VM.

```sh
sudo ./deploy-resolute clipboard-upgrade build/resolute/lock6-packages build/resolute/lock8-packages --allow-physical-trial
```

Save the printed recovery command before rebooting. After reboot, use
`./deploy-resolute audit --clipboard-trial` and repeat the clipboard tests.
To restore lock6, sign out and run the recovery command over SSH, reboot,
then run `./deploy-resolute audit --lock6`.

### Physical lock trial

The experimental ten-package set remains restricted to a VM unless the
`install` command includes `--allow-physical-trial`. The option is accepted
only with `--locked-rdp-lab`. It leaves all other installer checks in place.
The laptop must have a working SSH or console recovery path, and Desktop
Sharing must be turned off so port 3389 is free. Save open work because
the package change and reboot interrupt GNOME. A completed preflight saves
verified stock archives but does not create the configuration backup. The
installer creates that backup and prints the exact rollback command before
changing packages.

From the checkout on the laptop, after reviewing the preflight and recovery
path, use the package and stock cache directories from the same build. Skip
the first command when its stock cache already exists from a successful
preflight on the current APT candidates.

```sh
./deploy-resolute preflight build/resolute/lock7-packages build/resolute/lock7-stock --locked-rdp-lab
sudo ./deploy-resolute install build/resolute/lock7-packages gateway --locked-rdp-lab --allow-physical-trial --stock-cache build/resolute/lock7-stock
```

Choose a new stock cache directory if repeating preflight. After installation,
save the printed rollback command, reboot, and run
`./deploy-resolute audit --locked-rdp-lab`. Test local login and Windows mstsc
at 3440 × 1440 before relying on the remote path. The VM results do not
establish physical graphics or long-duration color behavior.

To reuse the archives during installation, append
`--stock-cache build/resolute/stock` to the install command. The wrapper
checks each copy against APT metadata again and stops if any file is
missing or invalid. Keep the independent backup and SSH recovery path.

## Prepare

1. From the desktop account run `./setup-handoff-user.sh --check`. If needed, run `./setup-handoff-user.sh --apply`. Record the previous setting.
2. Record the current Desktop Sharing setting and any locked-desktop extension. Turn off Desktop Sharing and disable the extension during the trial. This avoids a second RDP listener on the user desktop. Sign out of every graphical user session.
3. From a separate SSH terminal, check `sudo -v`, reboot access and recovery console access. Refresh APT indexes, then run `./deploy-resolute audit`. All eight packages must report stock. Check available disk space. System Remote Login and global handover must initially be disabled.
4. Use a trusted checkout and packages from your own verified build. The package directory must contain the eight runtime packages in their respective source subdirectories and a SHA256SUMS file with relative paths. The manifest detects corruption. It cannot authenticate the builder.

## Install in the test VM

From the checkout over interactive SSH, run the following with a dedicated gateway username.

```sh
sudo ./deploy-resolute install build/resolute/packages gateway
```

The wrapper checks versions, architecture, holds, graphical sessions, SSH and port 3389. It verifies the stock packages against APT metadata, using the package cache or downloading missing originals. Before installation it simulates the transaction and records original package files, auto/manual marks, GDM configuration and system RDP settings and credentials. The root-only recovery directory contains sensitive data. Keep it private and retain the printed recovery command off the target machine.

Enter a unique RDP gateway password at the terminal prompt. Ubuntu authentication follows the gateway login when connecting. Check the displayed TLS fingerprint against the connecting client. Reboot the guest after successful staging, then test SSH first. Run `./deploy-resolute audit` again. All eight packages should report patched.

The audit uses the current APT indexes and exits unsuccessfully on a mixed stack or changed candidate. Run it after refreshing indexes and before planned upgrades. It does not run automatically or hold back security updates. If versions drift, review the patches against updated sources and rebuild before continuing.

## Recover over SSH

Save open work and sign out. If GDM is unusable and no unsaved work remains, stop it from SSH with `sudo systemctl stop gdm3`. This terminates graphical sessions. Use the exact backup path printed at install time. To identify it, run `sudo ls -lt /var/backups/rdp-handoff` and check the matching state.json.

```sh
sudo /var/backups/rdp-handoff/REPLACE_WITH_BACKUP_ID/deploy-resolute rollback
sudo dpkg --audit
sudo reboot
```

Rollback verifies the local backup, simulates downgrades, disables the two newly enabled units and restores packages, APT marks and configuration. It uses local package files. The replaced configuration is retained inside the root-only backup. After reboot confirm the stock login, then restore any user settings changed in preparation.

The wrapper refuses to replace unrelated updates or proceed with an inconsistent dpkg database. Recovery from a half-configured package or damaged backup may require the independent snapshot. This is a manual rollback, not an automatic reboot watchdog.
