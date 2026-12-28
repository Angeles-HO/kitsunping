# What Kitsunping Changes

Kitsunping is a root module intended to monitor and tune network behavior. Its
effects depend on the module version, selected profile, device, ROM, kernel,
root manager, and available permissions. A setting listed by the module is not
necessarily supported or applied on every device.

Many settings that work on one device—even when the same variables are applied—may not work on others, as the corresponding file paths do not exist on every device. This means that the effectiveness of Kitsunping can vary significantly depending on the specific device and configuration.

For this reason, Kitsunping is undergoing iterative development, and its effectiveness may vary based on the device and the specific configuration in use.

## Runtime Flow

```mermaid
graph TD
    A[Network observations] --> B[Profile decision]
    B --> C[Apply supported settings]
    C --> D[Local state and logs]
```

The daemon observes network conditions and can request a profile. The executor
applies profile settings when a change is needed. Depending on configuration, an app mapping, a manual
request, or an automatic decision can influence profile selection.

## Areas It May Change

- **Network kernel settings:** profiles attempt to adjust network parameters
  under `/proc/sys/net`, including TCP buffers and congestion control.
- **Memory and writeback settings:** some profiles also attempt to adjust
  `/proc/sys/vm` parameters, including swappiness and writeback thresholds.
- **Android properties:** the module supplies module-specific properties and
  network, radio, and vendor properties. Support and behavior vary by device and root manager.
- **Android Private DNS:** the fastest public resolver (Cloudflare, Google or
  Quad9) is set as Private DNS. A Private DNS you chose yourself is left alone,
  and the previous setting returns if the network blocks it or you uninstall.
  Disable with `persist.kitsunping.dns_apply=0`; choose one with
  `persist.kitsunping.dns_mode` or `dns:` in `target.prop`.
- **Wi-Fi controls:** certain profiles can change Android Wi-Fi settings and
  request Wi-Fi performance or low-latency modes when available.
- **Module files:** configuration, cache, state, and logs are stored in the
  module's directories. Network probes may contact configured targets.
- **Optional router integration:** when configured and paired, the module can
  exchange information or requests with a compatible local router agent.

For implementation details, see [Network Profiles](../10-runtime/network-profiles.md),
[Implementation Notes](../10-runtime/implementation.md), and
[Privacy and Telemetry](privacy-and-telemetry.md).

## Display

The module Kitsunping is not designed to adjust any of display, screen rendering, or
display hardware. This does **not** prove that a visual problem is unrelated:
system-wide changes, device-specific behavior, or interactions with other
software may have indirect effects. Reports of screen artifacts, brightness
problems, crashes, or restarts should be investigated, not dismissed.

## If a Problem Appears

```mermaid
graph TD
    A[Problem appears] --> B[Disable module using root manager]
    B --> C[Restart when safe]
    C --> D[Report what changed]
```

If the device is unstable, stop using the module and disable it through the
installed root manager. Follow that manager's recovery instructions if Android
cannot boot. Do not repeatedly reproduce a crash or reinstall solely to collect
logs. A restart, disable, or uninstall does not guarantee restoration of every
persistent or vendor setting.

Please include the following in a report:

- Device model and chipset, Android/ROM and kernel versions.
- Kitsunping version and root manager name and version.
- The name and version of each additional active module, including any that
  were active when the problem occurred. State if there were none.
- What happened, when it started, and whether it changed after disabling the
  module and restarting. Distinguish a full reboot from a UI restart if known.
- Preferably, relevant Kitsunping logs captured around the problem and, when
  available, Android logs or previous-boot crash records. Remove private data,
  network identifiers, and tokens before sharing them.

The result of disabling the module is useful evidence, but it does not by
itself identify the failing component or prove a specific root cause.