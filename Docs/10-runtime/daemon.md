# Daemon - Kitsunping

### Description

The daemon is a background service that continuously monitors network connectivity and quality.
Kitsunping uses it to evaluate latency, packet loss, and stability, then emit events and trigger profile application when conditions change.

### Features

- **Continuous Monitoring**: Supports interval-based and event-based monitoring to balance responsiveness with battery, CPU, and RAM usage.
- **Customizable Ping Targets**: Users can define which servers to ping for more relevant results.
- **Adaptive Algorithms**: Utilizes algorithms like sigmoid to evaluate network status more accurately in such way that it adapts to changing network conditions in smoother way.
- **Event Emission**: Can emit events based on network status changes, useful for apps that need to respond to connectivity changes.
- **Debugging Support**: Provides detailed logging options for troubleshooting network issues. Allows developers to fine-tune the daemon's performance.
- **Performance Tuning**: Users can adjust parameters like ping timeout and check intervals to balance accuracy and resource consumption.
- **Lightweight**: Designed to have minimal impact on device performance and battery life.
- **Compatibility**: Works across various Android versions and device configurations.
- **Open Source**: Available for customization and improvement by the community.

### Configuration

When the module is installed the user can select Static (Stable) or Dynamic (Adaptive) mode for Kitsunping Daemon from the Kitsunping App settings.

### Usage

The module works autonomously once installed and configured. Users can monitor behavior through the Kitsunping logs and cache state files.

### Execution summary

Below is a diagram showing the daemon execution flow.

After installing `Kitsunping.zip` and rebooting, the daemon starts from Android late-service (`installer/service.sh`) without additional manual steps.

During normal use, the daemon checks network state on the configured interval and can also react immediately on event-based transitions.

When conditions are met, the daemon emits events and spawns the **Executor**, which applies the target profile.

The target engine is the sole writer of the desired profile in `policy.request`; Wi-Fi, mobile, and the alternative policy engine publish only `policy.auto_request` candidates. The executor treats a valid current request as authoritative over details from the event that woke it, compares it with `policy.current`, applies the profile when they differ and updates `policy.current`.

When a profile change is required, the policy path resolves and executes the corresponding `*_profile.sh` script in `net_profiles/`.

---

## Timing and cadence

This section documents the time-related behavior of the daemon.

### Daemon loop

- **Main loop interval**: `kitsunping.daemon.interval` (seconds, default: 10). The daemon polls interfaces and updates `cache/daemon.state` every loop.
- **Event debounce**: `persist.kitsunping.event_debounce_sec` (seconds, default: 60 in current beta track). This suppresses repeated events within the window. The daemon auto-raises debounce to at least the polling interval.
- **Emit events toggle**: `persist.kitsunping.emit_events` (0/1 or true/false). When disabled, no events are emitted and the executor is not spawned.
- **Mobile signal sampling**: `SIGNAL_POLL_INTERVAL` (loops, default: 5). Signal quality is sampled every N loops when mobile is the egress path.
- **Wi-Fi probe interval**: `NET_PROBE_INTERVAL` (loops, default: 3). Optional probe runs every N loops when Wi-Fi is the default route.

#### Debounce vs interval coupling (practical)

- Effective debounce is never lower than the daemon loop interval, because values below `kitsunping.daemon.interval` are auto-raised.
- Practical rule: start with `persist.kitsunping.event_debounce_sec = kitsunping.daemon.interval` and then increase debounce only if event bursts are noisy.
- Low-latency profile switching example: `kitsunping.daemon.interval=5`, `persist.kitsunping.event_debounce_sec=5`.
- Conservative/battery-oriented example: `kitsunping.daemon.interval=15`, `persist.kitsunping.event_debounce_sec=20`.
- Fractional debounce is not currently supported (integer seconds only). If finer responsiveness is needed, reduce `kitsunping.daemon.interval` instead of attempting decimal debounce values.

### Work done on each loop

- **DNS:** only when the user chose a resolver: applied when the interface changes and checked about once a minute (`network/dns/auto_dns.sh`).
- **TCP buffers:** the applied profile's values are written back if Android replaced them.
- **Foreground app:** a watcher wakes the daemon when the app in front changes, so per-app profiles apply within seconds.

Network calibration was removed in 7.0.4. The app's "Measure DNS" button measures DNS servers and records a suggestion.

### Policy event payload

- File: `cache/policy.event.json`, updated at the end of every executor run.
- Fields:
    - `ts`: epoch seconds captured after the executor run completes.
    - `target`: profile the executor attempted to apply.
    - `applied_profile`: 1 if the profile script/resetprop pipeline completed, else 0.
    - `props_applied`: count of BEST_* properties that were successfully written through `resetprop`.
    - `props_failed`: count of properties that failed (missing `resetprop`, permission issues, or rc != 0).
    - `props_failed_list`: array with each failing property name; useful for APK polling/debug dashboards.
    - `calibrate_state` / `calibrate_ts`: kept so existing clients can read the payload.
    - `event`: static `EXECUTOR_RUN` marker so clients can sanity-check the payload source.
- Client guidance:
    - Early APKs can poll this file (atomic write) to render progress boards.
    - When the daemon later exposes broadcasts, the same structure will be reused to avoid schema drift.

```mermaid
flowchart TD
    A[System boot] --> B[Magisk stage: post-fs-data.sh]
    B --> C[Magisk stage: service.sh]
    C --> D{sys.boot_completed == 1?}
    D -->|wait| D
    D -->|yes| E[Apply base network tweaks<br/>sysctl + defaults]
    E --> F[Start Kitsunping daemon<br/>addon/daemon/daemon.sh]

    F --> G[Init logs + cache + pidfile]
    G --> H[Detect binaries<br/>ip/ping/jq/bc/resetprop]
    H --> I[Main loop<br/>every INTERVAL]

    I --> J[Read iface + Wi-Fi state]
    I --> K[Read mobile state]
    J --> L[Compute Wi-Fi score<br/>link/ip/egress + RSSI + probe]
    K --> M[Compute mobile score<br/>link/ip/egress]
    M --> MM[If mobile egress: poll signal<br/>write signal_quality.json]
    L --> N[Write daemon.state]
    M --> N

    N --> O{State changed?}
    O -->|iface wifi signal| P[Write event files<br/>daemon.last + event.last.json]
    P --> Q[Spawn executor async<br/>policy executor.sh]
    O -->|no| I

    %% Profile decision:
    %% - Daemon emits PROFILE_CHANGED when desired profile changes
    %% - Executor is the single-writer of policy.target/policy.current
    Q --> R{EVENT_NAME == PROFILE_CHANGED?}
    R -->|yes| S[Write policy.target using atomic]
    R -->|no| T

    T --> TT{policy.target exists?}
    TT -->|no| I
    TT -->|yes| U[Compare policy.target vs policy.current]
    U --> V{Different?}
    V -->|no| I
    V -->|yes| W[Apply profile if available]

    W --> Y[Update policy.current]
    Y --> AB[Write policy.event.json]
    AB --> I

    subgraph State_Files[State files cache/]
        SF1[daemon.state]
        SF2[daemon.pid]
        SF3[daemon.last]
        SF4[event.last.json]
        SF5[signal_quality.json]
        SF6[policy.request]
        SF7[policy.target]
        SF8[policy.current]
        SF9[policy.event.json]
    end

    subgraph Logs[Logs logs/]
        LG1[daemon.log / daemon.err]
        LG2[policy.log]
        LG3[services.log]
    end

    N -.-> SF1
    F -.-> SF2
    P -.-> SF3
    P -.-> SF4
    MM -.-> SF5
    S -.-> SF7
    Y -.-> SF8
    AB -.-> SF9
```
---

#### Daemon / Kitsunping Properties
### Property convention (recommended)
- **persist.kitsunping.x**: runtime toggles meant to be switched by user/tests without rebuilding the module.
- **kitsunping.daemon.x**: daemon behavior and cadence settings.
- **kitsunping.router.x**: legacy/compat fallback namespace for router options.
- **persist.kitsunrouter.x**: current router namespace used for runtime toggles such as `enable` and `debug`.

### Debugging and Performance Tuning
- **kitsunping.daemon.interval**: Sets the interval for daemon checks in seconds (default: 10 seconds).
- **persist.kitsunping.debug**: Toggles debug mode for detailed logging (0: disable | 1: enable).

### Runtime logging policy

`persist.kitsunping.debug` is the single runtime switch for detailed module logs.

- `0` (default): emit warnings and errors only. Runtime state, policy state,
  ONNX state/data continue to be written normally.
- `1`: additionally emit informational and debug traces for diagnosis.

The shared logging helpers read the property at emission time, so changing it
does not require a daemon restart. `atomic_write` also accepts an optional
second argument, `debug_only`; this is reserved for future diagnostic snapshots.
When debug is disabled it consumes the supplied input and succeeds without
creating or changing the target. Do not pass this mode for cache state,
ONNX data, locks, or other runtime inputs.

### Direct-write audit — 2026-07-14

The runtime was audited for writes outside `atomic_write`.

| Classification | Treatment |
| --- | --- |
| Runtime state and policy files | Keep/reuse `atomic_write`; state must not depend on Debug Mode. |
| ONNX data | No change in this stage; these are algorithm outputs, not debug logs. |
| Shared `log_info` / `log_debug` paths | Centrally gated by `persist.kitsunping.debug`. |
| Warnings, errors, failsafe, and installer logs | Keep direct and visible; they are operational diagnostics. |
| Legacy direct cache marker writes in app target/state helpers | Follow-up migration candidate; do not conflate with logging policy. |

The audit also found duplicate guarded `atomic_write` fallbacks in the daemon
and policy helpers. They now expose the same optional `debug_only` contract;
consolidating their implementation is deferred to avoid changing loader and
installer behavior during this logging hardening.
- **persist.kitsunping.emit_events**: Enables/disables emitting events and spawning the executor (0/1 or false/true; default: true).
- **persist.kitsunping.event_debounce_sec**: Debounce window for events in seconds (integer > 0; default: 60 in current beta track; auto-raised to at least `kitsunping.daemon.interval`).
- **persist.kitsunping.direct_broadcast**: Optional direct daemon->APK broadcast (`com.kitsunping.ACTION_UPDATE`) for immediate UI refresh without waiting for file polling (default: enabled).

### Router / OpenWrt
- **persist.kitsunping.router.experimental**: Master gate for router fingerprint/cache logic (default: 0).
- **persist.kitsunping.router.openwrt_mode**: Enables router capability event emission path for OpenWrt lab setup (default: 0).
- **persist.kitsunrouter.debug**: Preferred verbose router parsing/debug flag in daemon (default recommended: 0; enable only in tests).
- **kitsunping.router.debug**: Legacy fallback read by daemon when `persist.kitsunrouter.debug` is unset.
- **persist.kitsunping.router.cache_ttl**: TTL in seconds for `cache/router_<bssid>.info` (default: 3600).

When `router.experimental=0`, daemon skips router parsing/signature pipeline and behaves as stable baseline.

### Wi‑Fi decision
- **kitsunping.wifi.speed_threshold**: Wi‑Fi quality threshold used to choose profile (score 0–100). If `wifi.score >= threshold` the daemon tends to request `speed`, else `stable`.

### Scoring weights

- **kitsunping.sigmoid.alpha**: Alpha parameter for composite scoring (default fallback is applied if unset).
- **kitsunping.sigmoid.beta**: Beta parameter for composite scoring (default fallback is applied if unset).
- **kitsunping.sigmoid.gamma**: Gamma parameter for composite scoring (default fallback is applied if unset).