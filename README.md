# Kitsunping - Android Network Optimizer, Ping Fix & Gaming Latency Reducer (Magisk Module)

![License](https://img.shields.io/badge/license-MIT-green)
[![Kitsunping CI](https://github.com/Angeles-HO/kitsunping/actions/workflows/ci.yml/badge.svg)](https://github.com/Angeles-HO/kitsunping/actions/workflows/ci.yml)

## Introduction

Kitsunping is a Magisk module for rooted Android devices that focuses on Android network optimization, lag fix, and lower latency.
It runs automatically in the background and adapts settings based on connection state (Wi‑Fi or mobile data).

## SEO Summary

Kitsunping is a rooted Android network optimizer designed for lower ping, reduced lag spikes, and more stable gaming sessions on Wi‑Fi and mobile data.
It includes automatic profile switching, local diagnostics, and router-aware integration for advanced users.

## Search Intent (Who is this for)

- Users searching for Android ping fix on rooted phones.
- Players looking for lower latency in PUBG Mobile, Free Fire, COD Mobile, Wild Rift, and similar games.
- Users needing Wi‑Fi/mobile transition stability with profile-based tuning.
- Advanced users wanting Magisk network module diagnostics without telemetry.

## Purpose

Its main goal is to reduce unstable behavior, high ping, and inconsistent network performance across carriers/regions
by applying suitable profiles for the active network.

## Features (SEO)

- Reduce ping / latency for online gaming (for example: PUBG Mobile, Wild Rift, Free Fire).
- Android network lag fix for unstable Wi‑Fi and mobile data transitions.
- TCP congestion control optimization references (for example: BBR / Cubic depending on device and kernel support).
- DNS tweak references for faster browsing and reduced DNS lookup delay.
- Bufferbloat reduction strategy through profile-based tuning and safer defaults.
- Automatic profile switching (`speed`, `stable`, `gaming`) based on connectivity events.
- Optional custom profile on boot (`none`, `stable`, `speed`, `gaming`, `benchmark_gaming`, `benchmark_speed`).
- Local logs and cache diagnostics for troubleshooting without telemetry.
- Router protocol client for compatible external router agents via documented HTTP/JSON endpoints.

## Keyword Index

Android lag fix, Android ping reducer, Magisk network module, rooted Android network optimization, mobile gaming latency fix, Wi‑Fi jitter reduction, mobile data stability, bufferbloat mitigation Android, Android TCP optimization, Android DNS latency optimization.

## What it does and what this README contains

### What it does

- Detects network context (for example, transport type and connection state).
- Applies network profiles when state changes.
- Sets the fastest public resolver as Android Private DNS (can be changed or disabled).
- Stores diagnostic results in local logs and cache files.

### Technical highlights (from Docs)

- Profile system with `speed`, `stable`, and `gaming` modes (see `Docs/10-runtime/network-profiles.md`).
- Event-driven daemon flow for profile changes (`PROFILE_CHANGED`) with cache state tracking.
- Per-profile TCP settings: receive buffer limits, hystart, congestion control (`bbr` only where the kernel has it) and SACK.
- MTU optimization references (`ro.ril.set.mtusize`) for mobile data alignment.
- Wi‑Fi and vendor-specific property references (Qualcomm / MediaTek dependent behavior).

> Note: Exact tunables applied at runtime can vary by kernel, ROM, vendor implementation, and device compatibility.

### Quick start

1) Flash the ZIP in Magisk.
2) Reboot the device.
3) Check `logs/` and `cache/` to review activity and results.

### CI and release validation

- Run local verification: `sh tools/test_all_local.sh`
- Run release metadata gate only: `sh tools/release_gate_local.sh --skip-tests`
- Run full release gate: `sh tools/release_gate_local.sh`

Reference guide: [Docs/00-overview/local-ci-and-release-gate.md](Docs/00-overview/local-ci-and-release-gate.md)

### Documentation by topic

- Docs hub (ordered index): [Docs/README.md](Docs/README.md)
- Daemon flow and events: [Docs/10-runtime/daemon.md](Docs/10-runtime/daemon.md)
- Internal implementation: [Docs/10-runtime/implementation.md](Docs/10-runtime/implementation.md)
- Wi-Fi properties: [Docs/10-runtime/wifi-properties-reference.md](Docs/10-runtime/wifi-properties-reference.md)
- Speed/stability profile notes: [Docs/10-runtime/network-profiles.md](Docs/10-runtime/network-profiles.md)
- Router/App integration boundary: [Docs/20-router/router-integration-boundary.md](Docs/20-router/router-integration-boundary.md)
- Historical benchmark archive: [Docs/90-archive/testing-results-history.md](Docs/90-archive/testing-results-history.md)

> Note: Advanced parameters (technical props/tunables) are documented in the files above to keep this main page simple.

## Router Integration Boundary

Kitsunping includes only the client-side integration needed to exchange data with a compatible router agent.
That integration is limited to documented protocol calls such as authenticated `POST` and `GET` requests.

Router-side implementations, including KitsunpingRouter, are distributed separately, are not part of this MIT repository,
may use a different license, and may evolve independently as long as they remain protocol-compatible.

## GitHub Topics

- `magisk-module`, `android-root`, `network-optimizer`, `ping-fix`, `latency-fix`, `android-gaming`, `sysctl-tweaks`, `tcp-optimization`, `dns-tweaks`, `bufferbloat-reduction`, `wifi-optimization`, `mobile-data-optimization`, `event-driven-daemon`, `local-logs`, `cache-diagnostics`, `router-integration`, `app-integration`, `open-source`, `MIT-license`.


## FAQ

### Does it work on Android 14?

In most cases, yes on rooted devices with compatible kernels/ROMs, but behavior can vary by vendor and security policy.

### Does it always improve ping for gaming?

It can improve consistency and responsiveness, but final ping depends on carrier routing, server region, signal quality, and device modem behavior.

### Does it support both Wi‑Fi and mobile data?

Yes. Kitsunping detects network state and applies profile logic according to current connectivity.

### Is data sent to remote servers?

The module has no telemetry and keeps logs/cache on the device. It does send DNS test queries and, by default, sets a public DNS resolver for the phone; see the privacy document.

## Acknowledgements

Thanks to **Zackptg5** for binaries/contributions used in this project (for example: `ping`, `KeyBin`, `iw`, `bc`).

All credits belong to their respective authors.

## Privacy

Kitsunping does **not** use telemetry. By default it sets a public resolver (Cloudflare, Google or Quad9) as the phone's Private DNS, so that provider receives your DNS queries.

- No background uploads.
- No remote logging.
- Operational data stays local on the device.

Detailed reference: [Docs/00-overview/privacy-and-telemetry.md](Docs/00-overview/privacy-and-telemetry.md)

## Security

For vulnerability reporting and security contribution rules (including binary provenance requirements), see [SECURITY.md](SECURITY.md).

## License

This project is released under the MIT License.
This MIT distribution covers the Kitsunping module and its client-side router integration code in this repository only.
Compatible router agents are separate distributions and may use different licensing terms.
See [LICENSE](LICENSE).
