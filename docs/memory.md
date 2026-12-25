# Memory after returning to the console

The default daemon released 102 MiB on request while glibc's in-use
arena space stayed at 1.98 MiB. That confirms substantial retention of
freed memory. A single trim left 261 MiB resident, so it does not explain
every page. Fixing the mmap threshold reduced the footprint across the
last eight cycles without requiring periodic trimming.

| Handover process, MiB | Default | Fixed 128 KiB |
| --- | ---: | ---: |
| Median RSS after returns 9–16 | 356 | 101 |
| Median anonymous memory after returns 9–16 | 269 | 13 |
| RSS after 30 seconds idle | 363 | 120 |
| RSS two seconds after trimming | 261 | 100 |

Both processes kept their original PID and had zero systemd restarts.
All 32 remote captures had a worst channel error of 2/255. A separate
round trip with the installed daemon and the optional drop-in, without
the probe, returned to 118 MiB RSS and passed the same display checks.

Allocator-reported in-use arena space grew by about 0.2 MiB over the
default run from the first to last return. A smaller leak remains possible.
Repeat a longer series with the laptop's hardware encoder and the Windows
client before adopting this as a default. Flat color bars in FreeRDP
cannot establish Windows color fidelity.

## Test design

Two Ubuntu 26.04 VMs ran the same patched GNOME Remote Desktop 50.2
with glibc 2.43 and software rendering. Each VM completed 16 round trips
between a 2560×1080 console and a 3440×1440 FreeRDP client. One used
glibc defaults. The other set `MALLOC_MMAP_THRESHOLD_=131072` only for
the desktop user's handover service. Each round trip checked the session,
GNOME Shell and editor identities, display transitions and remote color bars.

The [measurements](handover-memory.csv) cover one handover process per VM.
RSS includes shared pages. PSS apportions them among processes. Anonymous
memory helps isolate the change from shared libraries. A temporary probe
in the daemon's GLib main loop recorded glibc mallinfo2 counters. The
mappings and mapped_bytes fields describe glibc mmap allocations, and
arena_free_bytes and arena_used_bytes describe allocator accounting.
Arena totals include nonresident space and cannot be added to RSS.

After the last return we waited 30 seconds, sampled idle memory, called
[malloc_trim(0)](https://man7.org/linux/man-pages/man3/malloc_trim.3.html)
once and sampled again two seconds later. A trim_result of -1 means no
call was made. The probe was confined to the lab.

## Optional VM experiment

The [glibc allocator guide](https://sourceware.org/glibc/manual/latest/html_node/Memory-Allocation-Tunables.html)
explains how a fixed threshold disables dynamic threshold adjustment.
Large allocations can then use separate mappings that glibc releases
when freed. This can increase mapping calls. CPU cost and frame latency
remain unmeasured.

From the repository root as the test desktop user, on a VM with the
handover packages installed, first check for an existing override of the
same name. The deployment scripts do not enable this experiment.

```bash
d="$HOME/.config/systemd/user/gnome-remote-desktop-handover.service.d"
install -Dm644 contrib/90-handover-memory.conf "$d/90-handover-memory.conf"
systemctl --user daemon-reload
```

Save work, sign out locally and sign back in. Avoid restarting the service
during a remote connection. To undo the experiment, remove only the file
you installed, reload and repeat the sign-out and sign-in.

```bash
rm "$HOME/.config/systemd/user/gnome-remote-desktop-handover.service.d/90-handover-memory.conf"
systemctl --user daemon-reload
```

For a read-only check without the probe, run `test/handover-memory 1 local`
after reclaiming the console. Change the cycle number and use the phase
`base`, `remote`, `local` or `idle` as appropriate. Output is cycle, phase,
PID, process start ticks, RSS, PSS, anonymous and private dirty memory
(all four in KiB), descriptor count and thread count. Start a new series
if the PID or start ticks change.
