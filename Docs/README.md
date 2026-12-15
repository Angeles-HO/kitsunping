# Kitsunping Documentation Hub

Last update: 2026-07-10

This index is the canonical entry point for project documentation. Files are grouped by lifecycle stage to reduce noise and make release work easier.

## 00-overview

- [`00-overview/what-kitsunping-changes.md`](https://angeles-ho.github.io/kitsunping/Docs/00-overview/what-kitsunping-changes.html): user-facing scope, system changes, and reporting guidance.
- [`00-overview/privacy-and-telemetry.md`](https://angeles-ho.github.io/kitsunping/Docs/00-overview/privacy-and-telemetry.html): privacy boundaries and local-data behavior.
- [`00-overview/runtime-locks-and-heavy-tasks.md`](https://angeles-ho.github.io/kitsunping/Docs/00-overview/runtime-locks-and-heavy-tasks.html): lock model and heavy-task coordination.
- [`00-overview/local-ci-and-release-gate.md`](https://angeles-ho.github.io/kitsunping/Docs/00-overview/local-ci-and-release-gate.html): CI path, failure triage, and pre-release validation commands.
- [`00-overview/references-applicability-matrix-v7-beta.md`](https://angeles-ho.github.io/kitsunping/Docs/00-overview/references-applicability-matrix-v7-beta.html): mapping from `lib/references` topics to current executable Kitsunping scope.

## 10-runtime

- [`10-runtime/daemon.md`](https://angeles-ho.github.io/kitsunping/Docs/10-runtime/daemon.html): daemon behavior and runtime flow.
- [`10-runtime/implementation.md`](https://angeles-ho.github.io/kitsunping/Docs/10-runtime/implementation.html): boot stages, runtime components, and state files.
- [`10-runtime/property-discovery-methods.md`](https://angeles-ho.github.io/kitsunping/Docs/10-runtime/property-discovery-methods.html): methods to discover properties not exposed by plain getprop/build.prop.
- [`10-runtime/network-profiles.md`](https://angeles-ho.github.io/kitsunping/Docs/10-runtime/network-profiles.html): profile model and selection flow.
- [`10-runtime/wifi-properties-reference.md`](https://angeles-ho.github.io/kitsunping/Docs/10-runtime/wifi-properties-reference.html): Wi-Fi property reference.
- [`10-runtime/binary-paths.md`](https://angeles-ho.github.io/kitsunping/Docs/10-runtime/binary-paths.html): bundled/system binary resolution.
- [`10-runtime/conflicts-param.md`](https://angeles-ho.github.io/kitsunping/Docs/10-runtime/conflicts-param.html): notes on potential system property conflicts.
- [`10-runtime/failsafe-module-status-reference.md`](https://angeles-ho.github.io/kitsunping/Docs/10-runtime/failsafe-module-status-reference.html): failsafe and module-status lifecycle.

## 20-router

- [`20-router/router-integration-boundary.md`](https://angeles-ho.github.io/kitsunping/Docs/20-router/router-integration-boundary.html): public integration contract and license boundary.
- [`20-router/band-selector.md`](https://angeles-ho.github.io/kitsunping/Docs/20-router/band-selector.html): Wi-Fi band-aware profile switching behavior.
- [`20-router/m4-passive-notifications.md`](https://angeles-ho.github.io/kitsunping/Docs/20-router/m4-passive-notifications.html): passive channel recommendation notifications.
- [`20-router/qos-flow-mvp.md`](https://angeles-ho.github.io/kitsunping/Docs/20-router/qos-flow-mvp.html): router QoS MVP plan (design reference, not release validation).

## Design

- [`design/onnx-infer-contract.md`](https://angeles-ho.github.io/kitsunping/Docs/design/onnx-infer-contract.html): ONNX inference interface and input contract.

## 90-archive

- [`90-archive/testing-results-history.md`](https://angeles-ho.github.io/kitsunping/Docs/90-archive/testing-results-history.html): historical benchmark log for older versions.
- [`90-archive/scoring-snippets-legacy.md`](https://angeles-ho.github.io/kitsunping/Docs/90-archive/scoring-snippets-legacy.html): legacy scoring notes and scratch snippets.

## Maintenance Rules

1. Keep active release/runtime docs in `00` to `30` folders only.
2. Move old benchmarks and scratch notes to `90-archive`.
3. When a release is prepared, update:
   - `module.prop`
   - `update.json`
   - `CHANGELOG.md`
   - local release notes under `Docs/gui-reference-local/`
4. Avoid adding new docs at `Docs/` root (exception: `plan.md` as release roadmap).
5. Keep private or in-progress guides under `Docs/gui-reference-local/` (gitignored; not published).
