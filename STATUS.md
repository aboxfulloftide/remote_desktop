# Remote desktop work status

Updated 2026-12-25 17:10 EST

## Goal

Connect from Windows to the laptop's existing GNOME desktop, including after the laptop locks, and resume the same applications and session. The Windows monitor is 3440 × 1440. The laptop's local screen may lock while the remote client has control.

## Current state

The `+rdphandoff2~lock5` GNOME RDP experiment is built and installed in the disposable test VM. Its source changes are in this working tree but are not yet committed. The last pushed commit is `65b1b48` on `main`.

The VM tests confirmed that a second remote client can take control of the same desktop, cancel its login without disturbing the first client, and yield control back to a local console login. The interrupted-login test previously crashed the handover daemon. The lock5 change stopped that observed crash and left the inactive desktop locked after the connection ended. In the checked run, the current boot had no handover daemon restart or lock error.

## Open issue

After the interrupted-login test, a new RDP connection appears to stall at the GDM login screen. The RDP handover reports that it is waiting, but the user's desktop does not resume. This is the next issue to diagnose and fix. The package is **not ready to install on the laptop**.

## Activity right now

There is no build or test client running. Four QEMU lab VMs are running, including the disposable lock5 target on port 2225. An idle VM is not an active test. Work was interrupted before the reconnect problem was resolved.

## Next work

1. Reproduce the stalled reconnect in VM 2225 and collect GDM, handover daemon, and session state at the same time.
2. Fix the handover transition and rebuild the changed package set.
3. Repeat interrupted-login, reconnect, local reclaim, lock, and two-client tests.
4. Review the remaining security and display behavior before installing anything on the laptop.

The test plan is in `docs/TESTS.md`. The experiment notes are in `experiments/locked-rdp/README.md`. Test VMs and build artifacts are under `~/.local/share/rdp-lab` and `build/resolute`.

This file is the durable progress record. Update it after each confirmed result or change in direction.
