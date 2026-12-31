# Agent Notes

## Open observations (not yet fixed)

### iCloud capability is not declared in the entitlements files

`CloudSync` (`App/Services/CloudSync.swift`) uses `NSUbiquitousKeyValueStore`,
which relies on the iCloud "Key-value storage" capability. However, neither
entitlements file declares any iCloud keys:

- `Resources/Cadence.entitlements` — only the App Group
  (`group.com.cadence.countdown`), wired via `CODE_SIGN_ENTITLEMENTS` in
  `project.yml`.
- `Resources/Widgets.entitlements` — only the App Group, wired via the
  `entitlements` key of the `CadenceWidgets` target in `project.yml`.

Consequence: on the simulator this is not enforced, so the code paths work.
On a physical device, cross-device sync may silently do nothing if the iCloud
capability is not enabled for the provisioning profile.

If sync misbehaves on a real device, the first thing to check is the iCloud
capability: enable it in the target's Signing & Capabilities (or add the
corresponding `com.apple.developer.icloud-services` /
`com.apple.developer.icloud-container-identifiers` keys to **both**
entitlements files, and keep them in sync between app and widget targets).

Note: when adding capability keys, keep `Resources/*.entitlements` consistent
with `project.yml` — the app target sets them through
`settings.base.CODE_SIGN_ENTITLEMENTS`, while the widget target uses the
`entitlements.path` key.
