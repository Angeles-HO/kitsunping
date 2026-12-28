# Network Profiles

Kitsunping can apply different “profiles” (sets of tunables) depending on current connectivity and quality.

Profiles are implemented as shell scripts and are applied by the policy executor.

## Available profiles

These are the profiles currently present in this repo:

- **speed**: prioritizes throughput (download/upload).
- **stable**: prioritizes stability and safe defaults.
- **gaming**: intended for lower latency / responsiveness (still evolving).

Profile scripts live in: `net_profiles/`

## What differs between them

| | gaming | stable | speed |
|---|---|---|---|
| Receive buffer limit (`rmem_max`, `tcp_rmem`) | 512 KiB | 4 MiB | 16 MiB |
| TCP hystart (affects uploads) | off | on | off |
| Android Wi-Fi low-latency mode, when supported | requested | restored | restored |

Measured on a Galaxy S22 over Wi-Fi at about 100 Mbit/s (December 2026):

- **gaming** while downloading: median ping 21 ms instead of 30-31 ms, and 83 instead of 100 Mbit/s. The throughput cost grows with faster or more distant connections.
- **stable** and **speed** download at the same rate at this speed: 4 MiB is already more than it needs.
- **hystart** cut upload retransmissions sharply (1494 to 9 and 1147 to 33 in two runs of 8 MB uploads) without a consistent speed change.
- Mobile data and MediaTek devices were not measured.

Android rewrites the TCP buffer sizes when the network changes; the daemon puts the profile's values back within seconds.

The `benchmark_gaming` and `benchmark_speed` profiles are for testing.

## How a profile gets selected

High-level flow:

1) The daemon monitors Wi‑Fi/mobile status and writes state to `cache/daemon.state`.
2) When an event happens (Wi‑Fi join/leave, iface change, degraded signal), the daemon triggers the executor.
3) If a profile decision is made (built-in or via `policy/rules/decide_profile.sh`), a `PROFILE_CHANGED` event is emitted.
4) The executor writes/reads `cache/policy.target`, compares it vs `cache/policy.current`, and applies changes when needed.

See the full flow diagram in `Docs/10-runtime/daemon.md`.

## Trade-offs / notes

- Profiles that increase TCP buffers or aggressive tuning may increase RAM usage and slightly affect battery.
- Some tunables can be vendor/ROM dependent (Qualcomm vs MediaTek behavior differs). Properties that nothing on the ROM reads are not set.
- Known issue: the per-profile Qualcomm Wi-Fi file (`WCNSS_qcom_cfg.ini`) does not take effect reliably, and the driver only reads it when it loads.
- If you want to add a new profile, keep it:
	- idempotent (safe to re-run),
	- defensive (skip missing files/props),
	- quiet unless debug is enabled.

## Contributing

PRs are welcome:

- New profile scripts under `net_profiles/`
- Improvements to selection logic (policy)
- Better documentation per-device (MTK vs QCOM)
