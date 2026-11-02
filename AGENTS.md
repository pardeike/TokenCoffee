# Local workflows

- Use `Scripts/build.sh` for every normal build. It always builds the real
  `com.pardeike.TokenCoffee` target with Xcode-managed signing and provisioning,
  verifies the signed identifier and sandbox, and runs real app-owned Keychain
  create/read/update/delete checks. No unsigned or ad-hoc fallback.
- `Scripts/test.sh` runs the full signed test suite and the signed build checks.
- `Scripts/build.sh --run` runs those checks, stops previous Token Coffee processes,
  transfers prototype metadata/settings/history once if the normal account registry
  does not exist, then launches only the normal app from `.build/Normal`.
- `Scripts/build.sh --verify` verifies without launching the normal dashboard.
- `Scripts/build.sh --deploy mba.home.arpa` tests, signs, and installs the app and
  closed-lid sleep support on the Air. It preserves the previous installed app,
  verifies app-owned Keychain access, and verifies real kernel sleep-state changes.
  Sleep support uses the existing permission for exactly
  `sudo -n /usr/bin/pmset -a disablesleep 0` and `1`. It never adds a sudo permission.
  `Scripts/package-release.sh` delegates to the same signed workflow with
  `--package`. It creates a local ZIP only; no upload, publication, or release.
- `Scripts/package-release.sh --sleep-support` runs the signed tests and builds a
  Developer ID-signed disk image for the optional native agent. Add `--notarize`
  to submit it to Apple, staple and validate its ticket, and verify Gatekeeper.
  Neither mode uploads to GitHub. Public release requires explicit authorization.
- Default development team is W65292CD8T and default CloudKit environment is
  Development. Development/Production change tokens are kept separately. Bundle
  identity remains com.pardeike.TokenCoffee. Keep cloud production publishing out
  of local verification unless explicitly requested.
- Preserve the prototype source, binaries, and container until Andreas confirms
  the normal app. Never start any prototype or account probe. The standard script
  rejects their former launch modes. Historical instructions are archived under
  Scripts/AccountProbe; they are not current execution instructions.
- Full output goes to ignored `.build/logs/`. Print exactly `ok` only after all
  requested checks pass; on failure show the failed step, concise diagnostics,
  log path and nonzero exit code. Stop dependent steps and propagate cancellation.

# Normal application

- Mac awake uses TokenCoffee's own Display sleep delay. It requests real display
  sleep after that idle delay and immediately when the lid closes. Screen on
  keeps the desktop rendering, dims the built-in backlight when closed, and
  optionally dims and covers idle displays. The two delays remain independent.
  Off restores owned brightness and releases assertions. Desktops do not need
  the privileged lid-sleep override. There is no repeating display-idle timer.

- Sleep support runs as a signed native user agent managed by `launchd`.
  The sandboxed app connects through a private socket in its own container.
  Both peers verify the other's signing identity. The agent accepts one session
  and waits for socket closure or app termination, without a polling timer.
  It restores only power and brightness changes it owns. `launchd` restarts the
  agent after a crash, and startup recovers interrupted changes before accepting
  a new session. No runtime uses `NSUserUnixTask` or ScriptMonitor.
  Quit Token Coffee before running `Scripts/install-sleep-support.sh`.
  The installer preserves the former script helper for rollback but never runs it.

- The multi-account dashboard is normal startup, with the existing real power
  controller, screen-blackout behavior, menu-bar lifecycle, account manager and
  predictor editor. Dummy UI is retained only for offline tests.
- Accounts own authentication, discovered values and usage history. Predictors
  own account/scope references, names, colours and order. Linking/refreshing must
  not silently add predictors. An adopted legacy single Codex account may seed
  its original chart once; intentionally empty predictor lists remain empty.
- Preserve the fixed-size account/predictor management window and the adaptive
  dashboard's position, size and arrangement. Committed predictor count changes
  grow the selected arrangement before falling back to another layout.
- Status-icon clicks show the dashboard on the clicked monitor. Each monitor
  retains its own position, size and arrangement locally; new monitors start
  at the top right of their visible area. Same-monitor clicks keep the existing
  hide/focus behavior. Store monitor-relative frames keyed by display UUID.
- Claude uses an independent PKCE browser grant, profile-only scope, secure
  code#state entry, and app-owned renewal. Never rotate or copy CLI credentials.
  Codex uses native device-code login. Relinking verifies the original provider
  identity and preserves account UUID, names, predictors, and history.
- Normal credentials use the normal application's data-protection Keychain,
  separate per provider and credential ID. Stage new credentials before metadata
  commit. Cleanup may remain queued but must not block unrelated logins/reads.
  Diagnostics must retain the operation and OSStatus without exposing secrets.
- The one-time transfer copies only metadata, known values, predictors, layout,
  and account-partitioned history. It leaves all prototype data untouched and
  requires explicit reauthorization rather than copying prototype credentials.
  The normal app may adopt its own previous default Codex login by verified
  provider identity, with only one running owner of token renewal.
- Every account/scope uses a CloudKit zone keyed by provider identity and scope,
  independent of which Mac adopted it. Never sync through the unowned legacy zone.
  Preserve unpartitioned history as an archive; do not silently assign it to an
  account. The former Codex account mirrors verified scoped history to the local
  legacy consumer file, preserving that file once before replacement. Secrets never sync.
- Restore saved account diagrams before network reads and mark them cached/stale.
  Maintain continuity confirmation per account and scope before publishing new
  readings. Pending browser authorization must not stop unrelated account reads.
- TokenEspresso owns reset matching, canonical provider identity, history encoding,
  prediction policies, provider clients and shared SwiftUI views.
  Update its public package dependency when adopting shared changes.
  Run its verification and both consumer workflows when changing the history contract.
  Consumers must match provider identity and scope, never an email or list position.
- Account removal is confirmed and keeps predictors/history for reassignment.
  Predictor removal must never remove accounts or history.
- Use a single dashboard for overview, chart detail and About, with clickable
  Back. Editors use the separate management window. During resize retain the
  normal material with grey schematic tiles; choose layout in real time and
  correct dimensions only on release. Preserve rounded-corner hit targets.

# Mac App Store releases

- App Store Connect app: `6766599809`, bundle `com.pardeike.TokenCoffee`.
- Xcode Cloud workflow: `7FB6CE56-73D5-46F9-95DB-AD0FA7E00A44` (`Default`).
  It archives `TokenCoffee.xcodeproj`, scheme `TokenCoffee`, on changes to `main`.
- Bump `MARKETING_VERSION` in `project.yml`, update `CHANGELOG.md`, and run
  `Scripts/build.sh` (or `Scripts/test.sh` when code changed). Commit the generated
  Xcode project too. Keep `CURRENT_PROJECT_VERSION` at `0`; Cloud assigns it.
- Use `codex-apple` for App Store Connect. Create the macOS version, update its
  listing and review notes, and check screenshots against the current interface.
  Push the release commit; match the cloud run to its full SHA, then attach its
  processed build, validate and submit. Read back the review state. A successful
  local build or push does not prove cloud upload or App Store submission.
