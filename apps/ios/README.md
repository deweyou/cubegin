# Cubegin for iPhone and iPad

[![English](https://img.shields.io/badge/English-blue)](README.md) [![中文](https://img.shields.io/badge/%E4%B8%AD%E6%96%87-blue)](README_ZH.md)

Cubegin is a native SwiftUI speedcubing timer for iOS and iPadOS 26 or later. It supports system light and dark appearance and adapts to portrait, landscape and resizable iPad windows.

## Features

- **Timing and training** — Time solves with touch or a hardware keyboard. Choose from 16 standard events and 94 training types, and see each scramble with its diagram.
- Open **Tools → Multiplayer** to race with two to four players on one device. Each player times the same scramble independently. Rank by average time or rounds won, share the report, and swipe left on a match in Match History to delete it. With iCloud sync on, existing matches, new matches, and deletions sync across your devices. Temporary nicknames are never saved.
- **Timer display and manual entry** — In **Settings → Timer**, choose real time, whole seconds, or observation only. Finished results still show milliseconds. Choose manual entry to tap the timer page and enter a result, with optional +2 or DNF.
- **Result confirmation** — In **Settings → Timer → Result confirmation**, tap a preview to choose Auto-save (default), Ask to save, or Minimal. Minimal saves automatically and hides the dialog and result buttons. Tap Confirm, +2, or DNF to save and close the dialog. Tap Delete to discard the unsaved result immediately. After an upgrade, a red dot appears on Settings and Result confirmation when the option first becomes available. It disappears when you open the option or after 72 hours.
- **Swipe shortcuts** — In **Settings → Timer → Gestures**, assign a shortcut to each swipe direction (up, down, left, or right). All default to None. While idle, swipe to open the result panel, delete the last result, generate a scramble, or enter a result manually. Tap +2 or DNF in the panel to toggle a penalty. After you confirm deletion, the timer shows the previous result in the group or zero if the group is empty.
- **Puzzle colors** — In Settings → Puzzles → Puzzle colors, choose NxNxN, Pyraminx, Skewb, Square-1, Megaminx or FTO. Standard and training scrambles for FTO share one palette. Tap a face to choose a preset or grid color. Under Custom, drag across the spectrum or enter RGB values. To swap colors, touch and hold a face, then drag it onto another face. Colors used by other faces show the face name and cannot be selected. If a custom color matches another face, change it to enable Done. Similar colors trigger a warning but can still be saved. Cubes from 2×2 to 7×7, one-handed and blindfolded events share one palette. Scramble diagrams, hint markers and shared images follow your colors.
- **Formula hints** — Tap ✨ on the timer to choose a solution method for the current puzzle. Each event and solve group remembers its last method and the order of alternative solutions. Choose an event and method in Settings → Puzzles → Formula hints or tap the gear in the ✨ panel. For hints covering multiple faces, turn on “Use face colors” to replace face letters below the scramble with color swatches. Training hints are available for Easy Cross, Easy XCross and F2L.
- **Record celebrations** — Celebrate the first valid result and new single, Ao5, and Ao12 personal bests in the current solve group. Tap the celebration button next to the solve controls to replay while the result still qualifies.
- **Results and statistics** — Organize solves into groups, apply +2 or DNF, and review individual attempts, rolling averages, trend charts and time distributions.
- **Share results** — Share a single solve or an average from its details. Current personal bests get a medal and confetti. Take a screenshot after stopping the timer, then return from the screenshot preview and tap **Share this solve** or dismiss the prompt with ×. Single-solve images can include the scramble except for relays and Multi-Blind. Average images for Ao50 and smaller can include the full solve list.
- **Share statistics** — Share the current project's group overview from Statistics. Multi-Blind images include four summary metrics and the top 12 results, including ties. For other events, choose whether to include the trend and time distribution charts independently.
- **Settings** — Follow the system language or choose Simplified Chinese, Traditional Chinese, English, Japanese, or Korean. Change the theme, adjust the timer start delay, and turn timer haptics on or off.
- **DCTimer import** — Open **Settings → Import → Import from DCTimer**. In the file picker, tap Browse and go back to Locations. Open DCTimer² under On My iPhone or On My iPad, then select `spdcube.sqlite`. Groups with new results are selected by default. Tap an event to change it under Standard or Training. Tap Groups to choose a destination. If you tap Import first, the Groups row is highlighted. Choose a destination there, then tap Import again to confirm. Previously imported results stay unchanged. You can undo the latest import and import the same results again, even with iCloud sync enabled.

In **Settings → About**, read the [changelog](CHANGELOG.md) offline or check for App Store updates.

[Development guide](DEVELOPMENT.md) · [GPL-3.0-only](LICENSE)

Leaving the app cancels a pending hold or inspection. An active solve includes time spent away. Regular solves and relays stop automatically at 10 hours and save the maximum display time of `9:59:59.999`. Multi-Blind reminders pause in the background. If the limit passes, the entry form opens at 60 minutes when you return. Unsaved attempts cannot be recovered if the app terminates.

Optional WCA inspection includes 8- and 12-second voice calls and automatic inspection penalties. In Settings → Timer → Voice announcements, preview and choose a shared voice for inspection and Multi-Blind. You can turn each set of reminders on or off independently. Previews and reminders use media volume even in Silent mode. Release to enter inspection or start the solve without waiting for the configured hold delay.

On a partially folded iPhone Duo in portrait, the scramble, summary and diagram are above the fold. The timer and its controls are below.

Use Settings → General → Sync to sync results, groups, match history, and supported settings across devices signed into the same iCloud account. Supported settings include puzzle colors, result confirmation and formula hint preferences. Each device remembers its own selected puzzle event. The Sync screen shows upload progress for pending changes and the last successful sync time.

To copy the device ID and the shared user ID when available, tap **Version** five times under **Settings → About**. Choose whether to share diagnostics and usage data on first launch. Change your choice or open the [privacy policy](../../docs/privacy-policy.md#cubegin-privacy-policy) under **Settings → About → Privacy**.

Open **Settings → About → Feedback & Reviews** to send feedback from the app. You can include an email address and up to three screenshots. Tap **Review on the App Store** to leave a rating or review.
