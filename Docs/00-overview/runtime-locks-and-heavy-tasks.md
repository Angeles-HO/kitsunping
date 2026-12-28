# Heavy-task locks and interactions

Locks and properties used to keep expensive work from overlapping.

## Locks and signals

- `cache/executor.lock` (`EXECUTOR_LOCK_DIR`): only one executor run at a time.
- `cache/dns.lock`: only one DNS measurement or change at a time.
- `cache/heavy_activity.lock` with `kitsunping.heavy_load`: marks the daemon's heavy router work. `service.sh` clears both at boot.

Network calibration, its lock and its starvation guard were removed in 7.0.4.
Some helpers (`kitsunping.calibration.priority`) and `calibrate.*` state fields
remain for compatibility; nothing runs a calibration.
