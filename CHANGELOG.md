# Changelog

## 1.2.2

- Follow a usage limit that the provider resets early. The chart shows the drop, and the forecast still knows the whole week.
- Show the remaining credits or extra usage when a subscription limit is reached.

## 1.2.1

- Place blackout covers correctly on secondary monitors, including displays to the left of the main monitor.
- Request sleep for all displays in Mac awake, even when the main display is already asleep.

## 1.2.0

- Give Mac awake its own display-sleep delay, including when macOS display sleep is set to Never.
- Dim supported backlights with the optional black cover while Screen on remains active.
- Add optional native sleep support for closed-lid operation and restore owned power and brightness settings after exits or crashes.
- Run sleep support as a native background agent without the ScriptMonitor gear.
- Add a Sleep support menu item with installation instructions.
- Improve diagnostics for Claude authorization failures without recording credentials or private provider responses.

## 1.1.0

- Follow multiple Codex and Claude accounts in one adaptive dashboard.
- Choose the usage limits to display, with custom predictor names, colours and ordering.
- Keep each account and usage limit's history separate, with private iCloud sync across Macs.
- Restore saved readings immediately and reconnect accounts without losing their settings or history.
- Open the dashboard on the monitor whose menu icon you click, with a separate saved position, size and arrangement for each monitor.

## 1.0.6

- Made initial iCloud history sync catch up much faster by fetching consecutive change pages while respecting CloudKit retry delays.
- Preserved downloaded history when uploads fail or a local history-file write is interrupted.
- Added detection and retry backoff for stalled iCloud sync cursors.

## 1.0.5

- Restored reliable menu-item toggling, immediate window focus, and title-area dragging on current macOS betas.

## 1.0.4

- Added an optional multi-display blackout while `Screen on` is active, dismissed immediately by keyboard or mouse input.
- Added persistent popup-menu choices for turning blackout off or starting it after 1, 2, 5, 10, or 60 idle minutes.

## 1.0.3

- Made the menu bar icon toggle the panel on macOS 27 beta without leaving the status item highlighted.
- Kept the macOS 27 menu bar integration buildable with older Xcode Cloud SDKs.
- Built the project with Apple Swift 6.4.

## 1.0.2

- Fixed the menu bar icon on macOS 27 beta by using the new status item expanded interface path while keeping older macOS behavior unchanged.
- Reworked quota sample iCloud sync to use incremental CloudKit zone changes instead of full-table queries.
- Added CloudKit rate-limit backoff and a `sync paused` status so throttling is no longer reported as a generic sync failure.
- Added bounded remote cleanup for `QuotaSample` records older than the current weekly graph window, including a throttled bridge for records written by earlier builds.

## 0.1

- Added macOS menu bar app with compact power controls.
- Added no-sleep modes for keeping the Mac awake with optional display wake.
- Added automatic closed-lid sleep prevention while awake modes are active.
- Added Codex weekly and 5h usage display.
- Replaced the bundled Codex helper path with native ChatGPT/Codex sign-in and usage reads.
- Added 7-day forecast graph with day sections, deadline marker, and over-limit coloring.
- Added local quota sample history and burst-aware weekly projection.
