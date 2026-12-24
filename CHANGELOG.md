# Changelog

## Unreleased

## 1.0 alpha (27)

- Reduced the work the calculator does for each expression by reusing formatters and skipping checks that can’t match.
- Fixed Retry in Files mode so it searches again with the query you typed.
- Fixed emoji searches made up only of punctuation matching every emoji.
- Alias and keyword errors now list every reserved prefix, including `?` and `#`.

## 1.0 alpha (26)

- Matched the Apps pill’s contrast to the other launcher modes and removed its Tab hint. Tab still switches modes.

## 1.0 alpha (25)

- Added on-device chat using Apple’s Foundation Models framework.
- Fixed editing shortcuts in the launcher when the search field has focus.

## 1.0 alpha (24)

- Grouped Calculator and Quicklinks separately from launcher modes in the settings sidebar.
- Fixed inconsistent launcher corners and glass effects and aligned result highlights.
- Added a Results tab to Apps settings to choose what apps search includes: System Settings sections, system commands, calculator answers, quicklink keywords, and quicklink suggestions.
- Added Running and System settings panes to turn those modes on or off and give each its own keyboard shortcut.
- Hiding system commands from apps search no longer turns off System mode. Each is now set separately; System mode keeps your earlier choice.

## 1.0 alpha (23)

- The Familiar cat is Conjuror’s new app icon in both light and dark appearances. A matching cat replaces the wand in the menu bar.

## 1.0 alpha (22)

- Simplified the launcher into a single Liquid Glass layout with a fixed width, a frosted collapsed capsule, and no custom border or appearance settings.
- Replaced the bottom footer bar with inline actions on the selected row, inline confirmations for destructive system commands, an inline name and action bar in Emoji mode, and side-by-side previews for files and clipboard history.
- Replaced the leading mode icon in the search field with a trailing mode pill, and shortened the main search placeholder to "Search apps…".
- Added Shift+Tab to cycle backwards through launcher modes.
- Stored app data under a single bundle identifier directory.

## 1.0 alpha (21)

- No new features or visible changes. This release tidies up Conjuror behind the scenes to keep future updates reliable.

## 1.0 alpha (20)

- Mode shortcuts can now be a tap of fn (🌐) on its own. This needs Accessibility access, and Settings warns when macOS's own "Press 🌐 key to" action is still enabled.
- Shortcuts that couldn't be registered, such as fn before Accessibility access is granted, are retried when Conjuror becomes active instead of staying inactive until relaunch.

## 1.0 alpha (19)

- Added a Command Bar appearance in Settings → General, with keyboard hints and side-by-side previews for files and clipboard history.
- Made Return paste the selected emoji into the app you were using when Conjuror has Accessibility access. ⌘Return copies it instead.
- Shortcuts now refresh each time you open Shortcuts mode. Cached shortcuts stay available while it refreshes.
- Fixed a password AutoFill popup that could appear when first opening the launcher.

## 1.0 alpha (18)

- Added searchable clipboard history. Enable it in Settings → Clipboard, then type `#` or press ⌥⇧V to open it.
- Added month and year duration conversions to the calculator.
- Redesigned Settings with a mode sidebar, grouped controls, and an About pane with permission status and support links.
- Added switches to turn off Emoji and Shortcuts modes. Disabled modes are skipped in the launcher and their hotkeys are inactive.
- Fixed cancelled shortcuts being unable to run again.
- Kept currency rate refreshes from changing results outside the calculator.
- Reset the launcher selection after copying an emoji or clipboard item.

## 1.0 alpha (17)

- Added app aliases: type a short keyword such as `vs` to rank its app first.
- Added per-app hotkeys that open or switch to an app, or hide it when it's already in front.
- Added controls for app aliases and hotkeys in Settings → Apps → Aliases & Hotkeys.
- Added app exclusions in Settings → Apps to hide selected apps from search and recent results.
- Made the Settings window resize vertically and remember its height between launches.
- Kept other hotkeys working when one can't be registered.
- Added system commands such as Lock Screen, Sleep, Restart, and Empty Trash to application search, and `!` to list them, with confirmation for Empty Trash and Eject All Disks.
- Ignored held Return key repeats in the launcher.
- Added quicklinks that open URLs from the launcher. Use keywords such as `gh swift testing` and choose the app each one opens in.
- Added a web search row at the end of app results, opened with Return or ⌥Return, using a search engine chosen in Settings.
- Added a running apps mode: type `@` to switch to, hide, quit, force quit, or relaunch running apps.
- Kept apps hidden when closing the launcher after hiding them.
- Added ⌘Return to reveal the selected app or file in Finder.
- Added `now + 2 hours` and `now - 3 days` relative dates, and seconds as a relative date unit.
- Added date differences such as `now - 1 aug 2025 in days`, and offsets from typed dates such as `1 aug 2025 + 30 days`.
- Added arithmetic currency amounts such as `500*21 GBP in USD`, and naming the source currency with a connector, as in `500*21 in GBP in USD`.

## 1.0 alpha (16)

- Restored focus to the previous app after copying an emoji or calculation result, or running a Shortcut.
- Restored focus to the previous app when closing the launcher with Escape or its hotkey.

## 1.0 alpha (15)

- Rendered the menu bar icon as a bolder monochrome symbol.
- Ranked multi-word and acronym file searches the same way as application search.
- Fixed a failed file open replacing file results with a search error.
- Restored file search and its error when reopening the launcher after a failed file open.

## 1.0 alpha (14)

- Showed separate installations of the same app in search with distinct names and preserved launch history.
- Refreshed application results when app folders change.
- Included executable apps such as Icon Composer in application search.
- Fixed scrolling to the selected file result when navigating with the keyboard.
- Ignored invalid saved hotkey values.
- Rejected relative date calculations with amounts too large to represent.

## 1.0 alpha (13)

- Added a Minimal launcher appearance with tighter spacing and smaller result rows.
- Fixed launcher resizing and hide/show transitions flickering as results change.
- Reduced Shortcuts icon memory by generating thumbnails in the catalog helper.
- Released the Settings window and SwiftUI view hierarchy when closed.
- Reduced typing allocations by reusing the application search index until its catalog changes.
- Released the decompressed emoji source text after parsing the catalog.

## 1.0 alpha (12)

- Reduced idle memory usage by loading emoji, Shortcuts, and application icons on demand.
- Reduced memory after hiding the launcher by releasing its window and SwiftUI view hierarchy.
- Reduced loaded Shortcuts memory by moving catalog extraction into a short-lived helper process.
- Reduced search memory usage by compacting application, Shortcut, and emoji indexes.
- Reduced search allocations by precomputing candidate acronyms.
- Removed action counts from Shortcut results.

## 1.0 alpha (11)

- Added iCloud Drive to protected folder access requests.
- Fixed broad fuzzy file searches continuing indefinitely.
- Fixed multi-word fuzzy file searches failing to match across filename words.
- Fixed single-word file searches crashing before Spotlight could start.

## 1.0 alpha (10)

- Added a dedicated Apps section in settings.
- Added an accent colour setting shared by the launcher border and mode icons.
- Added fuzzy file and folder name search.
- Added System Settings sections to application search.
- Fixed Keychain Access and Passwords missing from application search.
- Fixed the settings window reopening on a previously active macOS Space.

## 1.0 alpha (9)

- Added a setting to configure the launcher border.
- Added a setting to disable file and folder search.
