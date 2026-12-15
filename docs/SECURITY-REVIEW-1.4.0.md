# Relay 1.4.0 pre-release review

16 December 2026 · Apple Silicon · macOS 27.3 · Swift 6.3.1 · Build 7

**Recommendation — complete the remaining platform checks and hosted CI before publishing.** This is a source review, regression run and local integration test. It does not certify security or cover browser internals, Apple services, the GitHub account or external infrastructure.

## Findings and changes

| Area | Finding | Candidate behavior |
| --- | --- | --- |
| Link warnings | Six regression cases previously missed a warning | Recognizes alternate numeric IPv4 forms and final DNS root dots. Warnings continue to take precedence over automatic routing when enabled. |
| URL validation | Foundation can retain encoded control characters in a host | Rejects residual percent signs, control characters, selected forbidden delimiters and out-of-range ports. This conservative rule also excludes scoped IPv6 addresses containing a percent sign. Encoded paths and ordinary IPv6 remain supported. |
| Source rules | Frontmost app could differ from the actual sender | Only the Apple event source is used for incoming links. An unknown source can still match domain rules. Source identity is a routing hint, never authentication. |
| Local rules | Settings could be written with mode 0644 | New saves use an owner-only temporary file and atomic rename. New directories use 0700. Existing files change on the next successful save. Older backups retain their previous permissions. |
| Chrome | Directory keys were accepted without path checks | Restricts keys to a single name and checks availability against parsed profiles. Cached names and directories are discarded on read failure. Settings explains missing profiles. |
| Picker | Long hosts could lose the domain suffix on screen | Middle truncation keeps the end visible. The details control shows cleaned or original status. Review the full URL before opening unfamiliar links. |

## Boundaries reviewed

- Web entry, clipboard fallback, redirect unwrapping, warning precedence, picker queue and browser launch. Relay accepts HTTP and HTTPS and uses explicit application targets. The cleaner follows a local list of redirect formats for up to three hops. It cannot verify the eventual network destination.
- Browser discovery trusts Launch Services registrations and bundle IDs. A registered handler can be an app other than a browser. Relay does not verify each publisher. Review destinations after installing new handlers. Consider labeling other handlers in the picker as well as Settings.
- Send Tab uses Apple Events with a restricted identifier alphabet and timeouts. Access depends on macOS Automation consent. Clipboard fallback displays its source. Chrome profile and Incognito launches pass the URL as a process argument, which may be visible to local process inspection. No URL logging or app-operated network client was found in the application sources.
- Local storage, schema handling, recovery and login settings. Rules remain plaintext. File permissions do not protect against other software running as the same user. Pending links are held in memory. A dedicated actor handles browser discovery and profile reads. The main actor publishes a complete snapshot before routing the next link.
- SwiftPM has no external package dependencies. The reviewed workflows pin actions by commit, use read-only pull request permissions and grant repository write access to the tag publication job. Repository settings, action internals and hosted CI execution were outside this check. Protect release tags and review the exact commit before publication.
- The local build uses ad-hoc signing. Checksums validate integrity against the supplied manifest. They do not authenticate the publisher. Consider Developer ID signing and [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) before wider distribution.

## Verification

- The local executable suite passed 216 expectations. Added coverage includes permission errors, missing files, profile directory validation, persistence, and compatibility with saved settings that lack manual entries.
- The unmodified 1.3.1 candidate opened cleaned links in installed Chrome 159 and Safari 27.3. The native picker accepted pointer actions, arrow keys, Return and numbered shortcuts. The original-link toggle restored the removed parameter. Both HTTP and HTTPS continued to use the installed Relay.
- macOS denied automatic access to Chrome’s Local State. The production bundle displayed the fallback. A separate test build used temporary settings and a disposable Chrome data directory. Two entries added through Settings persisted across restart. A saved domain rule selected a named profile. Removing that entry prompted for a browser on the next matching link.
- The loopback server set distinct temporary test markers for two regular profiles and Incognito. Each regular profile returned only its own marker. Incognito initially returned neither, then returned only the private marker. After restarting the disposable Chrome instance directly into Incognito, the private marker was absent and the two regular markers persisted. The test establishes session separation for this scenario.
- Cold and warm launches exposed a focus race that dismissed waiting links. After the change, an eight-link queue survived Chrome activation, browser changes, Skip and Escape. A later Safari handoff also exposed a focus change. The final build delivered a filtered Safari link followed by a filtered Chrome link. During the first three seconds the next panel can regain focus once for the target browser or Relay, or stay clickable if another application takes focus. An immediate intentional switch to that same browser can also cause a retry.
- An instrumented build asserted discovery ran off the main thread and 100 overlapping refresh requests shared one task. A readable synthetic Local State restored automatic entries in preference to manual ones. Light and dark appearances and a deliberately reserved shortcut were checked. No end-to-end speedup was measured.
- Local arm64, macOS 15 deployment target, metadata, license, ad-hoc signature, SHA-256, disk image verification and ZIP integrity checks passed. Build tools warned about remapped module-cache paths and deprecated disk image creation syntax.

## 1.4.0 follow-up

The 1.4.0 build includes the maintenance changes tested in the earlier 1.3.1 candidate. In an isolated 1.4.0 build with temporary preferences, the compact picker opened installed Chrome with the first pinned shortcut and Safari via Right and Return. Both loopback requests preserved the expected parameter and removed tracking. Both layouts kept pinned entries first after restart. Nine destinations exercised wraparound and horizontal scrolling. The rule editor rejected invalid domains, preserved a canceled draft’s original rule, confirmed deletion and updated the preview after changing priority with the arrow buttons. Dragging did not reliably change order during automation.

The 1.4.0 production bundle and test archives passed local validation. The UI tests used synthetic settings. They do not validate an in-place upgrade on a daily-use installation.

## Remaining release checks

1. Run hosted CI and check the oldest supported macOS on a separate host or VM. A deployment target check only verifies metadata.
2. Use a disposable installation for the legacy bundle upgrade, default registration, login item and Send Tab Automation consent and denial. The live session preserved the installed app, user permissions and real browser sessions. Cold launches used an isolated Chrome instance. Safari and ordinary Chrome were already running.
3. Exercise VoiceOver, increased contrast, small displays and multiple monitors. One display was available. Accessibility tree inspection does not replace a VoiceOver pass.
4. Review the release diff and decide whether to retain ad-hoc signing before tagging. Nothing was published during this review.

Reference material includes [Chromium profile paths](https://chromium.googlesource.com/chromium/src/+/HEAD/docs/user_data_dir.md), the [WHATWG URL host parser](https://url.spec.whatwg.org/#concept-host-parser) and [Apple security release index](https://support.apple.com/en-us/100100).
