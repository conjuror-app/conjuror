<p align="center">
    <img src="docs/conjuror.png" alt="Conjuror — A keyboard-first macOS launcher" width="600">
</p>

# Conjuror

Conjuror is a keyboard launcher for macOS. Press a hotkey, type a query, and press
Return. It opens apps, files, and links, and switches between running apps. It also
runs Apple Shortcuts and system commands, copies emoji, and evaluates calculations
and unit conversions.

Conjuror is alpha software; features and settings may change.

## Installation

Conjuror needs macOS 26 or later.

Download the latest ZIP from [GitHub Releases](https://github.com/conjuror-app/conjuror/releases),
unzip it, and move `Conjuror.app` into `/Applications`. You can ignore the `.dSYM.zip`
files. They hold debug symbols and Conjuror runs without them.

You can also install the alpha with Homebrew:

```fish
brew install --cask conjuror-app/tap/conjuror@alpha
```

Conjuror runs in the menu bar and has no Dock icon. To start it when you log in,
turn on Launch at login in the General pane of Settings.

### Building from source

You need macOS 26 or later and Xcode.

```fish
git clone https://github.com/conjuror-app/conjuror.git
cd conjuror
make build
open '.derivedData/Build/Products/Debug/Conjuror (Dev).app'
```

Debug builds use the name `Conjuror (Dev)` and the `dev.tombell.conjuror.dev` bundle
identifier, so macOS gives them separate entries in System Settings. To install your
build, copy `Conjuror (Dev).app` from `.derivedData/Build/Products/Debug` into
`/Applications`. Run `make test` to run the tests.

### Experimental calculator

On Apple Silicon with Blood 0.0.20 installed, quit any running development copy
and use `make blood-run` to try the [native Blood backend](experiments/blood/README.md).
The choice lasts for that launch. Ordinary builds use Swift and require only Xcode.

## Usage

Press `⌥ Space` to show or hide Conjuror. Type to search, pick a result with the arrow
keys, then press Return or click it. Press `⌘ Return` to reveal the selected app or file
in Finder. The menu bar item has Settings and Quit.

A character at the start of the search switches mode:

| Prefix | Mode |
| --- | --- |
| none | Apps, System Settings, system commands, quicklinks, and calculations |
| `@` | Running apps |
| `>` | Apple Shortcuts |
| `:` | Emoji |
| `/` | Files and folders |
| `!` | System commands |
| `?` | On-device chat |

Shortcuts, emoji, and files also have their own hotkeys, which open Conjuror in that
mode. The defaults are `⌥⇧ Space` for Shortcuts, `⌥⇧ E` for emoji, and `⌘⇧ F` for
files. Change or turn them off in the matching Settings pane.

### Apps

Type part of an app's name to find it. Matching sections of System Settings, such as
Bluetooth or Displays, appear with your apps. Turn them off in the Apps pane of
Settings.

In the Apps pane of Settings, open Aliases & Hotkeys to assign an alias, a hotkey, or
both to an app. Typing an alias, such as `vs` for Visual Studio Code, puts that app
first. Typing the start of an alias also matches the app. Results show the alias next
to the app name. A hotkey opens the app, or switches to it if it's already running.
Press the hotkey again while the app is in front and Conjuror hides it. You don't need
to open Conjuror to use an app hotkey.

To hide an app from search and recent results, add it to Excluded in the Apps pane of
Settings. Exclusions match the app's path, so if you move the app, exclude it again.
An excluded app's alias stops working, but its hotkey still works. Aliases and hotkeys
keep working when you move an app, as long as you have only one copy installed.

### Chat

Type `?`, enter a prompt and press Return. Replies stream into the launcher.
Ask a follow-up in the same field. In Chat, leading punctuation is part of
your message. Use Tab to switch modes.

Press `⌘ Return` to copy the latest reply or `⌘ N` to start a new chat.
Escape stops a reply in progress or closes the launcher. Leaving Chat stops
any unfinished reply. Completed turns stay in memory until you start a new
chat or quit Conjuror.

Chat uses Apple’s on-device Foundation Models framework on supported Macs.
It has no cloud fallback or automatic access to your clipboard or files.
You can turn Chat off in General settings.

### Calculations

Calculations appear above matching apps. Select one to copy the result and close
Conjuror.

- Arithmetic: `2 plus 3 times 4`, `100 + 15%`, `20% of 50`, `2pi`
- Number bases: `255 to hex`, `0o377 to binary`
- Units: `10 km to miles`, `10kg + 500g`, `30 °C to °F`, `5 ft 3 in`
- Relative dates: `5 days from now`, `2 weeks ago`, `now + 90 seconds`, `now - 3 months`
- Dates: `now - 1 aug 2025 in days`, `today - 1 jan 1990 in years`, `1 aug 2025 + 30 days`
- Timezones: `10:00 BST in EST`, `9am GMT → PDT`
- Currency: `100 USD to EUR`, `$50 in GBP`, `500*21 in GBP in USD`

Duration conversions support seconds, minutes, hours, days, weeks, months, and years,
including `90 days in months` and `2 years in days`. A year is a fixed 365.25 days
and a month is one twelfth of a year, or 30.4375 days. These are average durations,
not calendar intervals. A bare number of days, such as `1000 days`, converts to weeks.
Results use unit symbols such as `wk`, `mo`, and `yr` for both singular and plural values.

Any of `to`, `in`, `->`, or `→` works for a conversion.

Currency conversion is off by default. Turn it on in the Calculator pane of Settings
to download daily exchange rates from [Frankfurter](https://frankfurter.dev). Conjuror
requests only the rates and never sends your search text. Cached rates work offline.
Turning currency conversion off deletes the cache.

### Quicklinks and web search

A quicklink is a saved URL with an optional keyword. Type the keyword and some search
text, such as `gh swift testing`, to search GitHub for "swift testing". Typing part of a
quicklink's name also finds it below matching apps. Press Return on a keyword with
nothing after it and Conjuror fills in the keyword so you can keep typing.

Conjuror includes Google `g`, DuckDuckGo `ddg`, GitHub `gh`, and Wikipedia `wiki`.
Add, edit, or remove quicklinks in the Quicklinks pane of Settings. Put `{query}` in the
URL where the search text should go, as in `https://kagi.com/search?q={query}`. A URL
without `{query}` opens as it is. Each quicklink opens in the default app for its URL
unless you pick a different one. Restore Built-ins restores any of those four quicklinks
if you deleted them.

The last row in app results searches the web for whatever you typed. Press `⌥ Return` to
run that search from any row. Pick the search engine, or remove the row, in the
Quicklinks pane of Settings.

Conjuror sends your search text to a site only when you open one of its quicklinks.

### Running apps

Type `@` to list running apps, then press Return to switch to one. Excluded apps don't
appear.

| Key | Action |
| --- | --- |
| `⌘ H` | Hide the app |
| `⌥ ⌘ H` | Hide other apps and switch to this one |
| `⌘ ⌫` | Quit the app |
| `⌥ ⌘ ⌫` | Force quit the app |
| `⌘ R` | Quit and reopen the app |
| `⇧ ⌘ ⌫` | Quit every listed app except Finder |
| `⌘ Return` | Reveal the app in Finder |

Force quit and quitting every app ask for confirmation. Press Return to confirm or
Escape to cancel.

### Apple Shortcuts

Type `>` to search your shortcuts, then select one to run it. Shortcuts that need input
don't appear. macOS may ask for Automation permission the first time. Turn Shortcuts
mode off in the Shortcuts pane of Settings.

### System commands

Type a command's name, such as `lock`, `sleep`, or `empty trash`, and it appears with
your apps. Type `!` to list them all:

- Lock Screen
- Sleep
- Sleep Displays
- Start Screen Saver
- Show Desktop
- Toggle Dark Mode
- Eject All Disks
- Empty Trash
- Log Out
- Restart
- Shut Down

Empty Trash and Eject All Disks require a second Return before running. Press Escape
to cancel. Log Out, Restart, and Shut Down show the macOS confirmation dialog.

The first time you empty the Trash, macOS asks whether Conjuror can control Finder.
The first time you toggle dark mode, macOS asks whether Conjuror can control System
Events. Turn system commands off in the Apps pane of Settings.

### Emoji

Type `:` to search emoji by name, gender, or skin tone, then press Return to copy one.
With an empty search, your recent emoji appear first. Set a preferred skin tone in the
Emoji pane of Settings and Conjuror applies it to every emoji that supports one. Turn
emoji mode off in the same pane.

### Files and folders

Type `/` to search files and folders by name. File search uses Spotlight, so files that
Spotlight doesn't index don't appear. Press Return to open the selected item.

The first time you search, Conjuror requests access to Desktop, Documents, Downloads,
and iCloud Drive. You can also grant access, or turn file search off, in the Files pane
of Settings.

### Appearance

The General pane of Settings has a Minimal appearance with tighter spacing and smaller
rows, an accent colour for the Conjuror border and mode icons, and a limit on how many
results show before the list scrolls.

## Feedback

Report bugs and suggest changes in [Issues](https://github.com/conjuror-app/conjuror/issues).

## Publishing releases

[The release instructions](docs/releases.md) cover signing, notarizing, and publishing
a release from this repository.

## Licence

Conjuror is licensed under the [BSD 3-Clause License](LICENSE).
