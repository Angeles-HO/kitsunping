# Kitsunping Changelog

All notable changes to this project will be documented in this file.

## 7.0.4 - Unreleased

- [new] The module card shows a banner in managers that support `banner=` in module.prop.

- [fix] A mode picked in the app could not be released, which kept per-app rules blocked. The app can now return to Automatic.
- [removed] Network calibration. On a Galaxy S22 (Android 15) nothing reads the RIL category properties it changed, and changing them made no measurable difference. Installing no longer asks for a volume key.
- [removed] The speed profile no longer changes memory writeback or swappiness settings.
- [fix] Switching profiles no longer keeps values from the previous one: anything the new profile does not set goes back to its value after boot.
- [updated] App profiles apply a few seconds after opening the app, instead of after several daemon cycles.
- [new] Properties that nothing on your ROM reads are no longer set. Checked in the background once per Android build (`persist.kitsunping.prop_filter=0` to disable).
- [new] "Measure DNS" in the app measures the public DNS servers and suggests the fastest. The phone's DNS is not changed unless you choose one; a chosen one is restored if the network blocks it or you uninstall.
- [new] DNS can be chosen globally (`persist.kitsunping.dns_mode`) or per app (`dns:` in target.prop): system (default), auto, cloudflare, google, quad9 or a custom host.
- [updated] Receive buffers now differ by profile: gaming 512 KiB (lower ping while downloading, less throughput), stable 4 MiB, speed 16 MiB.
- [updated] Stable now turns TCP hystart on in the kernel (far fewer upload retransmissions); the other profiles leave it off. The property that claimed to do it had no effect.
- [removed] `ro.telephony.default_network=9`, a network mode without 5G.
- [fix] The previous DNS setup used `ndc resolver`, which current Android no longer accepts, so it had no effect.

## 7.0.3 - Beta Patch

- [updated] Installing no longer waits for calibration. By default it now runs by itself after reboot, once there is internet. Volume Down calibrates during install; Volume Up applies fixed values.
- [fix] Values calibrated after reboot are now kept across later reboots.
- [fix] Fixed mode no longer triggers a calibration after reboot.
- [fix] The volume key prompt ends after its timeout (10s by default) instead of waiting over a minute.
- [updated] Lower CPU use: the daemon runs under the root manager's BusyBox.
- [fix] Mobile signal values are parsed correctly on devices without jq.

## 7.0.2 - Beta Patch

- [fix] Updating the module no longer replaces the original settings backup. If you updated from an earlier version, your backup may already contain module values.
- [fix] Uninstalling now runs the cleanup: persistent properties from the backup are restored and Kitsunping properties are deleted.
- [updated] SELinux stays enforcing during boot; the module no longer switches it to permissive.
- [updated] ONNX inference and online learning are disabled by default until a real model is bundled.
- [updated] The installer log shows the detected root manager (Magisk, KernelSU or APatch). KernelSU and APatch are not tested yet.
- [new] Added `tools/build_zip.sh` to build the release ZIP from tracked files.

## 7.0.1 - Beta Patch

- [fix] Removed default application mappings to avoid unexpected profile changes.
- [updated] Show the optional KitsunApp download link after installation outside recovery.
- [docs] Explain system changes and the information useful for issue reports.

## 7.0 - Beta

- [new] Added a local release gate script (`tools/release_gate_local.sh`) to validate version metadata consistency before publishing.
- [new] Added baseline GitHub Actions CI workflow to run local verification checks on push and pull requests.
- [new] Added deterministic fixture suites for router channel/push HTTP error paths.
- [new] Expanded function I/O contract tests for parsing, normalization, and width/band inference.
- [updated] Local test runner now includes runtime fixture suites so regressions are caught earlier.
- [updated] Compatibility and conflict-detection helpers support local fixture execution through environment overrides.

## 6.01 - Release

- [new] Finalized the 6.01 stable line for the Kitsunping module.
- [fix] End-to-end router pairing hardened, including compatibility with legacy app flows and stricter remote operation gating.
- [fix] Priority propagation corrected across app, module, and router so the selected runtime target reaches the router consistently.
- [fix] Channel recommendation flow completed with a visible channel-switch action when the recommended channel differs from the active one.
- [fix] Launcher asset pipeline aligned with the stable release so the app/module bundle ships with the corrected icon setup.

> Note: The 6.01 release includes all features introduced in the 6.0 beta, plus the stability and integration fixes required for the final stable rollout.

## 6.0 - Beta

- [new] Router-aware app/module flow hardened with pairing-gated remote operations while keeping local profiles always functional.
- [new] Channel recommendation and channel-change request flow integrated from app to daemon with explicit user confirmation path.
- [new] Runtime observability improved with richer cache/state exports and local telemetry counters.
- [updated] Wi-Fi decision logic tuned with anti-churn guards, hold period handling, and improved 2.4GHz/5GHz behavior.
- [updated] Installer/runtime shell compatibility hardening for broader `sh` portability.
- [fix] Critical POSIX incompatibilities removed from install/uninstall paths and key selector utilities.
- [fix] Local test workflow improved with reproducible checks (`tools/check_posix_compat.sh`, `tools/test_all_local.sh`, `tools/test_wifi_parsing.sh`).

## 5.01 - Release

- [new] New integration with future KitsunApp for better user experience and easier configuration.
- [new] Better stability on network changes with improved detection and handling of Wi‑Fi and mobile data transitions.
- [refac] Internal code cleanup and re-organization for easier maintenance and less duplicated code.
- [fix] Fixes some issues with the previous beta related to path detection and background runs, improving stability and battery usage.
- [fix] Improved installation process to ensure all components are properly installed and configured across different devices and Android versions.

> Note: The 5.01 release includes all the improvements and fixes from the 5.0 beta, so if you were using the beta, you should see a smoother experience with the final release. If you were not using the beta, you will benefit from all the new features and stability improvements right away with the 5.01 release. Also, this version have better suport for the future Application, so if you want to use it, make sure to update to 5.01 or later.
 
## 5.0 - Beta

- [new] More accurate connection-quality detection to adjust automatically on Wi‑Fi and mobile data.
- [new] Smarter calibration: if you stay on the same operator/provider, it reuses previous results to avoid repeating tests on every reboot.
- [new] Fewer unnecessary changes: better control over when changes are applied for improved stability.
- [updated] More stable switching between Wi‑Fi and mobile data (less jumping and inconsistent decisions).
- [updated] Better efficiency during measurement/calibration so results stay accurate.
- [updated] More reliable installation across devices (fixes internal permission issues that could break module functions).
- [updated] Updated tuning with more conservative values to prioritize compatibility and stability.
- [fix] Prevents duplicate background runs, improving stability and battery usage.
- [fix] Improved internal path detection when running components (fewer failures from wrong paths).
- [refactor] Internal cleanup and re-organization for easier maintenance and less duplicated code.

## 4.86

- Fixed missing congestion control settings in service script.
- Refactored update-binary script for better clarity.
- Fix some issues on calling scripts.

## 4.85

- Initial release of Kitsunping.
