<div align="center">
  <img src="assets/physical-page-sync-logo.svg" width="76" height="76" alt="Physical Page Sync Logo">
  <h1>Physical Page Sync</h1>
  <p><em>Real book pages, not screen turns — accurate EPUB page sync &amp; reading stats for KOReader.</em></p>
  <p>
    <a href="https://github.com/yanllsama/koreader-physical-page-sync/releases/latest">
      <img src="https://img.shields.io/github/v/release/yanllsama/koreader-physical-page-sync?style=flat&label=Release&color=0EA5E9&labelColor=18191B&logo=github&logoColor=white" alt="Release">
    </a>
    <a href="https://github.com/yanllsama/koreader-physical-page-sync/releases">
      <img src="https://img.shields.io/github/downloads/yanllsama/koreader-physical-page-sync/total?style=flat&label=Downloads&color=0EA5E9&labelColor=18191B" alt="Downloads">
    </a>
    <a href="https://github.com/yanllsama/koreader-physical-page-sync/commits/main">
      <img src="https://img.shields.io/github/last-commit/yanllsama/koreader-physical-page-sync?style=flat&label=Updated&color=0EA5E9&labelColor=18191B" alt="Updated">
    </a>
    <a href="LICENSE">
      <img src="https://img.shields.io/github/license/yanllsama/koreader-physical-page-sync?style=flat&label=License&color=0EA5E9&labelColor=18191B" alt="AGPLv3 License">
    </a>
  </p>
  <p>
    <a href="https://github.com/yanllsama/koreader-physical-page-sync/releases/latest"><strong>Download Latest</strong></a>
    &nbsp;&middot;&nbsp;
    <a href="#which-edition-should-you-choose">Editions</a>
    &nbsp;&middot;&nbsp;
    <a href="#install">Install</a>
    &nbsp;&middot;&nbsp;
    <a href="#screenshots">Screenshots</a>
    &nbsp;&middot;&nbsp;
    <a href="#physical-page-sync-pro-v400">Pro</a>
    &nbsp;&middot;&nbsp;
    <a href="#physical-page-sync-lite-v310">Lite</a>
  </p>
</div>

<p align="center">
  <img src="assets/showcase.png" width="100%" alt="Physical Page Sync — Real book pages, not screen turns">
</p>

| Version | Author | Compatibility | Languages | License |
| :---: | :---: | :---: | :---: | :---: |
| **Pro `v4.0.0` · Lite `v3.10`** | [`yanllsama`](https://github.com/yanllsama) | KOReader (EPUB) | 9 Pro (`.po`) · 8 Lite (`.lua`) | AGPLv3 |

If you read EPUBs in KOReader and ever get annoyed that changing your font size turns a 380-page novel into 940 "pages" — throwing off your reading stats, chapter lengths, and Goodreads/Hardcover progress — **Physical Page Sync** fixes that.

It maps KOReader's synthetic page system to the **real physical page count** of the book you are reading, and keeps your reading statistics, Book Map, Page Browser, and chapter estimates aligned with those numbers.

This repository includes **two editions** so you can pick what fits your setup best:

1. **Physical Page Sync Pro (`physicalpagesyncpro.koplugin`) — `v4.0.0`** *(Recommended)* — A full KOReader plugin with its own bottom menu tab, live page preview, live-preview reading layout profiles, online page count lookup, library long-press setup, and a cleaner modern UI.
2. **Physical Page Sync Lite (`2-physical-page-sync.lua`) — `v3.10`** — The original lightweight user patch. No extra UI tabs or visual overhaul — just the core sync engine, stats aggregation, layout lock, and Book Map alignment inside KOReader's standard menus.

> **Upgrading from the Lite patch (`v3.x`)?** On first launch, Physical Page Sync Pro automatically detects any active `2-physical-page-sync*.lua` (and `1-physical-page-sync-lang*.lua`) files in `koreader/patches/`, safely deactivates them by renaming them to `.lua.disabled`, and prompts you for a one-tap restart with zero conflicts.

## Which Edition Should You Choose?

| Feature | Lite Patch (`v3.10`) | Pro Plugin (`v4.0.0`) |
| :--- | :---: | :---: |
| Physical page sync & accurate reading time stats (Ninja Engine v4) | Yes | Yes |
| Zero-second book open caching & cross-device ratio adaptation | Yes | Yes |
| Font size lock & Full layout lock (margins, line spacing) | Yes | Yes |
| Calibration / page offset & embedded publisher `page-list` support | Yes | Yes |
| Book Map & Page Browser physical page alignment | Yes | Yes |
| Shared book catalog, daily goal & legacy stats conversion | Yes | Yes |
| Dedicated bottom menu tab & modern card UI (optional) | — | Yes |
| Online page count lookup (Open Library & Google Books) | — | Yes |
| Set physical page count from Library (long-press book menu) | — | Yes |
| Live Page Navigation Preview (Page View, Chapters, Bookmarks, Notes) | — | Yes |
| Redesigned Chapter Lengths window with reading time estimates | — | Yes |
| Live-Preview Reading Layout Profiles on the `Aa` tab | — | Yes |
| Pause Statistics switch (with 1-minute resume reminder) | — | Yes |
| End-of-Session Summary card & Book Finish Goal | — | Yes |
| Hardware-aware Soft Color Accents (color e-ink screens only) | — | Yes |
| Translations | 8 languages (`.lua`) | 9 languages (`.po`) |

## Install

> **[Download the latest release from GitHub Releases ›](https://github.com/yanllsama/koreader-physical-page-sync/releases/latest)**

### Pro Plugin (`physicalpagesyncpro.koplugin`)
Unzip **`physicalpagesyncpro.koplugin.zip`** and copy the **`physicalpagesyncpro.koplugin`** folder into KOReader's `plugins` directory, then restart KOReader:

- **Kindle:** `koreader/plugins/`
- **Kobo:** `.adds/koreader/plugins/`
- **Android:** `koreader/plugins/` in app storage

Open any EPUB book — the setup wizard will greet you on first open, or open the bottom menu and tap the book icon tab to get started.

### Lite Patch (`2-physical-page-sync.lua`)
1. Copy **`2-physical-page-sync.lua`** into your device's `koreader/patches/` directory (create `patches` if it does not exist).
2. *(Optional)* Copy **`1-physical-page-sync-lang.lua`** into `koreader/patches/` for Turkish, German, Spanish, French, Italian, Dutch, or Portuguese translations.
3. Restart KOReader.

## Screenshots

<table>
  <tr>
    <td width="33%" valign="top"><a href="screenshots/1.png"><img src="screenshots/1.png" alt="Bottom Menu Tab"></a><br><sub><b>Bottom Menu Tab</b> — Quick slider, toggles, and tools.</sub></td>
    <td width="33%" valign="top"><a href="screenshots/4.png"><img src="screenshots/4.png" alt="Live Page Preview"></a><br><sub><b>Live Page Preview</b> — Page View, Chapters, Bookmarks &amp; Notes.</sub></td>
    <td width="33%" valign="top"><a href="screenshots/5.png"><img src="screenshots/5.png" alt="Reading Layout Profiles"></a><br><sub><b>Reading Layout Profiles</b> — Live preview before applying.</sub></td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="screenshots/6.png"><img src="screenshots/6.png" alt="Chapter Lengths"></a><br><sub><b>Chapter Lengths</b> — Physical pages &amp; reading time per chapter.</sub></td>
    <td width="33%" valign="top"><a href="screenshots/2.png"><img src="screenshots/2.png" alt="Advanced Settings Page 1"></a><br><sub><b>Advanced Settings (1/2)</b> — Navigation, UI style &amp; lock options.</sub></td>
    <td width="33%" valign="top"><a href="screenshots/3.png"><img src="screenshots/3.png" alt="Advanced Settings Page 2"></a><br><sub><b>Advanced Settings (2/2)</b> — Calibration, goals &amp; session summary.</sub></td>
  </tr>
</table>

## Physical Page Sync Pro (`v4.0.0`)

**Sync & Statistics Engine**
* **Ninja Engine v4:** Maps multiple e-reader screen turns to a single physical page and aggregates actual reading time into `statistics.sqlite3` without inflating your page count.
* **Online Page Count Lookup:** Fetch the printed page count directly from Open Library or Google Books, or type it in yourself.
* **Library Long-Press Setup:** Long-press any book in your File Browser, History, Collections, or Search results to set its physical page count ahead of time; it syncs automatically on first open.
* **Pause Statistics & Auto-Pause:** Pause recording whenever you're skimming (with a 1-minute resume reminder), and automatically pause during sleep or while menus are open.
* **Goals & Session Summary:** Set a daily physical page goal or target days to finish your current book; view a clean summary card when closing a book.
* **Calibration, Shared Memory & Legacy Conversion:** Offset page numbers for long front matter, share page counts across copies, and convert older screen-based stats.

**Navigation, UI & Profiles**
* **Dedicated Bottom Menu Tab:** Live page scrubber, Active toggle, Layout Lock, Pause Statistics, and quick buttons for Book Map, Page Browser, Chapter Lengths, Page Count, Status Summary, and Reset.
* **Live Page Navigation Preview:** Tap the navigation bar to preview your page or drag to scrub; switch between **Page View**, **Chapters**, **Bookmarks**, and **Notes**.
* **Chapter Lengths:** Paged chapter index showing each chapter's physical page count, page range, and estimated reading time based on your actual pace.
* **Modern Bottom Menu & Soft Color Accents:** Optional card-based styling with 6 pastel themes on color e-ink devices (kept hidden on monochrome devices).
* **Live-Preview Reading Layout Profiles:** Accessible from the `Aa` (Font) tab — saves font face, font size, line spacing, word spacing, and margins together with live preview and full Layout Lock compatibility.
* **9 Languages (standard `.po` system):** English (`en`), Turkish (`tr`), German (`de`), Spanish (`es`), French (`fr`), Italian (`it`), Dutch (`nl`), Polish (`pl`), and Portuguese (`pt`).

## Physical Page Sync Lite (`v3.10`)

* **Ninja Engine v4:** Accurate physical page synchronization and multi-screen reading time aggregation in `statistics.sqlite3`.
* **Zero-Second Startup Caching:** Remembers calculated characters-per-page (CPP) so books open instantly.
* **Auto-Pause Reading Timer:** Automatically pauses tracking during sleep and while top/bottom menus are open.
* **Font Size Lock & Full Layout Lock:** Protects your calibrated layout from accidental font or margin changes.
* **Calibration, `page-list` & Cross-Device Ratio Adaptation:** Handles front matter offsets, preserves embedded EPUB3 real page numbers, and adapts ratios across different screen sizes.
* **Book Map, Page Browser & Shared Catalog:** Physical page tick marks, accurate tap navigation, daily goal, setup wizard, and legacy stats conversion.

## Acknowledgements

This project wouldn't look or feel the way it does without the great work shared by the KOReader community:

- **[Wolfazzo](https://github.com/Wolfazzo/Koreader-2-fonts-menu)** (`2-fonts-menu-profile.lua`) — For the bottom-menu font strip and reading profiles idea that inspired the live-preview Profiles feature in Pro.
- **[lautaroelkin](https://github.com/lautaroelkin/page_scrubber.koplugin)** (`page_scrubber.koplugin`) — For the minimalist design inspiration behind the live page navigation preview, thin progress slider, and chapter index layout.

## Contributing

Bug reports, translation `.po` files, feature suggestions, and pull requests are always welcome via [GitHub Issues](https://github.com/yanllsama/koreader-physical-page-sync/issues) and Pull Requests.

## License

GNU AGPLv3 (see [`LICENSE`](LICENSE)) — the same license as KOReader. Developed by [`yanllsama`](https://github.com/yanllsama).
