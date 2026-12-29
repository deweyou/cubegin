<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/deweyou/cubegin/main/apps/ios/Design/LegacyIcons/brand/svg/cubegin-lockup-dark.svg">
    <img src="https://raw.githubusercontent.com/deweyou/cubegin/main/apps/ios/Design/LegacyIcons/brand/svg/cubegin-lockup.svg" alt="Cubegin logo" width="260">
  </picture>
</p>

[![English](https://img.shields.io/badge/English-blue)](https://github.com/deweyou/cubegin/blob/main/docs/README.md) [![中文](https://img.shields.io/badge/%E4%B8%AD%E6%96%87-blue)](https://github.com/deweyou/cubegin/blob/main/docs/README_ZH.md)

Cubegin is a speedcubing timer and training project. It includes a native iPhone and iPad app and a reusable Rust cube engine.

## iPhone and iPad app

Time solves or enter results manually, practice with event and training scrambles, and track results by group. View rolling averages and charts, review each group’s event before importing DCTimer results, and sync results and groups across devices with iCloud. Tap ✨ on the timer to choose from the solution methods available for the current puzzle. Choose from six themes for text, monochrome icons, timer digits, and backgrounds. The app uses SwiftUI and supports iOS and iPadOS 26 or later. The interface is available in Simplified Chinese, Traditional Chinese, English, Japanese, and Korean.

Open **Tools → Multiplayer** to race with two to four players on one device. Each player times the same scramble independently. Rank by average time or rounds won, share the report, and swipe left on a match in Match History to delete it. With iCloud sync on, existing matches, new matches, and deletions sync across your devices. Temporary nicknames are never saved.

For 3x3 Multi-Blind, choose 2–100 cubes in Scrambles. Reminders sound every 10 minutes. Preview and choose one voice for Multi-Blind and inspection, with separate switches for each. The timer stops at 60 minutes either way. Enter the number solved to save the result and all scrambles in the same group across attempt sizes. Share the group summary and top 12 results as an image from Statistics.

[Explore the iOS app](https://github.com/deweyou/cubegin/blob/main/apps/ios/README.md)

The Cubegin website has English and Simplified Chinese homepages with an App Store download link and a Smart App Banner in Safari on supported Apple devices. The iPhone screenshots follow the website’s light or dark theme.

Open **Algorithms** in the website navigation to browse 119 three-by-three CFOP cases with recognition diagrams.

## Cube engine

For everyday practice, use `random_event_algorithm` in Rust or `randomEventAlgorithm` in Swift and Kotlin. Seeded APIs remain available for reproducible tests.

The Rust engine provides standard and training scrambles, full and auxiliary solving, SVG puzzle diagrams, and 3D move playback. Roux first-block hints can keep one bottom color fixed and show a solution for each of the four adjacent sides. The engine is available through Swift, Kotlin and Web/WASM. Open **Playground** in the website navigation to try the Web SDK.

The **Scramble Generator** creates scrambles and displays the final state net. The **Puzzle Renderer** uses `cubegin/render` and includes a 3D Clock preview and scramble playback. For sticker puzzles, it lets you set the starting orientation and edit the face colors for each puzzle. It can export the current view as a PNG with a transparent or custom-colored background, or record the full algorithm as a video in supported browsers.

[Swift SDK](https://github.com/deweyou/cubegin/blob/main/sdk/swift/README.md) · [Android SDK](https://github.com/deweyou/cubegin/blob/main/sdk/android/README.md) · [Web SDK](https://github.com/deweyou/cubegin/blob/main/sdk/web/README.md)

[Development guide (中文)](https://github.com/deweyou/cubegin/blob/main/DEVELOPMENT.md) · [GPL-3.0-only](https://github.com/deweyou/cubegin/blob/main/LICENSE)
