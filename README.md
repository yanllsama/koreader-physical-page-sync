<p align="center">
  <img src="screenshots/0.jpeg" alt="Physical Page Sync Pro Banner" width="820">
</p>

# Physical Page Sync for KOReader

If you read EPUBs in KOReader and ever get annoyed that changing your font size turns a 380-page novel into 940 "pages" — throwing off your reading stats, chapter lengths, and Goodreads/Hardcover progress — this project fixes that.

It maps KOReader's synthetic page system to the real physical page count of the book you are reading, and keeps your reading statistics, Book Map, Page Browser, and chapter estimates aligned with those numbers.

This repository now includes **two editions** so you can pick what fits your setup best:

1. **Physical Page Sync Pro (`physicalpagesyncpro.koplugin`) — v4.0** *(Recommended)*
   A full KOReader plugin with its own bottom menu tab, live page preview, live-preview reading layout profiles, online page count lookup, library long-press setup, and a cleaner modern UI.
2. **Physical Page Sync Lite (`2-physical-page-sync.lua`) — v3.12**
   The original lightweight user patch. No extra UI tabs or visual overhaul — just the core sync engine, stats aggregation, layout lock, and Book Map alignment inside KOReader's standard menus.

> **Upgrading from the Lite patch (`v3.x`)?** You don't even have to delete the old patch manually. On first launch, Physical Page Sync Pro (`v4.0`) automatically detects any active `2-physical-page-sync*.lua` (and `1-physical-page-sync-lang*.lua`) files in your `koreader/patches/` folder, safely deactivates them by renaming them to `.lua.disabled`, and prompts you for a one-tap KOReader restart so everything runs cleanly with zero conflicts.

---

## Which Edition Should You Choose?

| Feature | Lite Patch (`v3.10`) | Pro Plugin (`v4.0`) |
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

---

## Screenshots (Pro Plugin)

<table>
  <tr>
    <td align="center" width="50%">
      <img src="screenshots/1.png" alt="Bottom Menu Tab" width="380"><br>
      <sub><b>Bottom Menu Tab</b> — Quick slider, toggles, and tools</sub>
    </td>
    <td align="center" width="50%">
      <img src="screenshots/4.png" alt="Live Page Preview" width="380"><br>
      <sub><b>Live Page Preview</b> — Page View, Chapters, Bookmarks & Notes</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="screenshots/5.png" alt="Reading Layout Profiles" width="380"><br>
      <sub><b>Reading Layout Profiles</b> — Live preview before applying</sub>
    </td>
    <td align="center" width="50%">
      <img src="screenshots/6.png" alt="Chapter Lengths" width="380"><br>
      <sub><b>Chapter Lengths</b> — Physical pages & reading time per chapter</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="screenshots/2.png" alt="Advanced Settings Page 1" width="380"><br>
      <sub><b>Advanced Settings (1/2)</b> — Navigation, UI style & lock options</sub>
    </td>
    <td align="center" width="50%">
      <img src="screenshots/3.png" alt="Advanced Settings Page 2" width="380"><br>
      <sub><b>Advanced Settings (2/2)</b> — Calibration, goals & session summary</sub>
    </td>
  </tr>
</table>

---

## Physical Page Sync Pro (`v4.0`)

### What's Inside

**Sync & Statistics Engine**
- **Ninja Engine v4:** Maps multiple e-reader screen turns to a single physical page and aggregates your actual reading time into `statistics.sqlite3` without inflating your page count.
- **Online Page Count Lookup:** When setting up a book, you can fetch the printed page count directly from Open Library or Google Books, or just type it in yourself. If online lookup fails or you're offline, it brings you right back to the choice screen.
- **Library Long-Press Setup:** You don't even have to open a book first. Long-press any book in your File Browser, History, Collections, or Search results to set its physical page count ahead of time; it syncs automatically on first open.
- **Pause Statistics:** Flip a switch in the bottom menu whenever you're skimming, hunting for a quote, or showing a page to someone. After 1 minute, it asks if you'd like to resume recording so you don't forget it paused.
- **Smart Idle Screen Filter & Auto-Pause:** Pauses the reading timer automatically when the device sleeps or when you have the top/bottom menu open.
- **Goals & Session Summary:** Set a daily physical page goal or a target number of days to finish your current book. When you close a book, a clean summary card shows how many physical pages you read and how long you spent (with a manual Close button so it doesn't vanish before you read it).
- **Calibration, Shared Memory & Legacy Conversion:** Offset page numbers if your book has long front matter, automatically remember page counts across copies of the same book, and convert older screen-based stats into physical pages.

**Navigation & UI**
- **Bottom Menu Tab:** Everything lives in a dedicated tab in KOReader's bottom menu — live page scrubber, Active toggle, Layout Lock toggle, Pause Statistics toggle, and quick buttons for Book Map, Page Browser, Chapter Lengths, Page Count, Status Summary, and Reset.
- **Live Page Navigation Preview:** Tap the navigation bar to open a centered live preview of your current page, or drag along the bar to scrub to another page. Switch between **Page View**, **Chapters**, **Bookmarks**, and **Notes**, then tap the page or the jump pill to go there.
- **Chapter Lengths:** A clean, paged chapter index showing each chapter's physical page count, page range, and estimated reading time based on your actual pace.
- **Modern Bottom Menu & Color Support:** Optional card-based styling across KOReader's bottom tabs with optimal height. On color e-ink devices (like Kobo Libra Colour), you also get a **Soft Color Accents** toggle with 6 pastel themes and a color welcome banner. On monochrome devices, color-only options stay hidden and a crisp B&W banner is used.

**Reading Layout Profiles & Layout Lock**
- **Live-Preview Profiles:** Accessible right from KOReader's `Aa` (Font) tab. Each profile saves 6 settings together: font face, font size, line spacing, word spacing, left/right margins, and top/bottom margins.
- **Preview Before Applying:** Tapping a profile card updates the live book page preview at the top of the window without committing anything until you tap **Apply**.
- **Layout Lock Compatibility:** Even when Font Size Lock or Full Layout Lock is turned on (to prevent accidental pinch-to-zoom or menu taps), switching to a saved profile temporarily bypasses the lock, applies the profile cleanly, and re-locks automatically.

**Languages**
- Uses standard `.po` translation files in `locale/`: English (`en`), Turkish (`tr`), German (`de`), Spanish (`es`), French (`fr`), Italian (`it`), Dutch (`nl`), Polish (`pl`), and Portuguese (`pt`).

### Installing the Pro Plugin

1. Download the `physicalpagesyncpro.koplugin` folder from the latest release (or clone this repo).
2. Copy the entire `physicalpagesyncpro.koplugin` folder into your device's `koreader/plugins/` directory.
   - Example path: `koreader/plugins/physicalpagesyncpro.koplugin/main.lua`
3. Restart KOReader.
4. Open any EPUB book — the setup wizard will greet you on the first open, or open the bottom menu and tap the book icon tab to get started. (If you skipped setup earlier, a manual **Start Setup Wizard** button stays at the top of Advanced Settings until you configure the book.)

---

## Physical Page Sync Lite (`v3.10`)

If you prefer KOReader's stock interface without extra tabs or visual tweaks, the Lite user patch is still maintained here.

### Lite Patch Features
- **Ninja Engine v4:** Accurate physical page synchronization and multi-screen reading time aggregation in `statistics.sqlite3`.
- **Zero-Second Startup Caching:** Remembers the calculated characters-per-page (CPP) so books open instantly with no recalculation delay.
- **Auto-Pause Reading Timer:** Automatically pauses reading time tracking during sleep and while top/bottom menus are open.
- **Font Size Lock & Full Layout Lock:** Protects your calibrated layout from accidental font or margin changes.
- **Calibration / Page Offset:** Aligns your current page number with your printed copy when front matter differs.
- **Publisher `page-list` Preservation:** Keeps embedded EPUB3 real page numbers intact when a book already includes them.
- **Cross-Device Ratio Adaptation:** Recalculates screen-to-page ratio automatically if you read the same book on devices with different screen sizes.
- **Book Map & Page Browser Alignment:** Displays physical page tick marks and accurate tap navigation.
- **Shared Book Catalog, Daily Goal, Setup Wizard & Legacy Stats Conversion:** Full core workflow without modifying KOReader's UI.
- **Pro Coexistence:** If you upgrade to Pro (`v4.0`), the Pro plugin automatically detects and deactivates the Lite patch (renaming it to `.lua.disabled`) so you never have to worry about conflicts.

### Installing the Lite Patch

1. Copy `2-physical-page-sync.lua` into your device's `koreader/patches/` folder (create the `patches` folder if it doesn't exist).
2. *(Optional)* If you use KOReader in Turkish, German, Spanish, French, Italian, Dutch, or Portuguese, also copy `1-physical-page-sync-lang.lua` into `koreader/patches/`.
3. Restart KOReader.

---

## Credits & Inspiration

This project wouldn't look or feel the way it does without the great work already shared by the KOReader community:

- **[Wolfazzo](https://github.com/Wolfazzo/Koreader-2-fonts-menu)** (`2-fonts-menu-profile.lua`) — Huge thanks for the original bottom-menu font strip and reading profiles idea that inspired the live-preview Profiles feature in Pro.
- **[lautaroelkin](https://github.com/lautaroelkin/page_scrubber.koplugin)** (`page_scrubber.koplugin`) — Thanks for the clean, minimalist design inspiration behind our live page navigation preview, thin progress slider, and chapter index layout.

---

## Open Source & License

This project is completely **open source** under the **GNU AGPLv3** license (the same license as KOReader).

You are free to use, modify, fork, translate, or borrow any part of the code for your own KOReader patches or plugins. If you spot a bug, want to add a language `.po` file, or have an idea that would make reading better, issues and pull requests are always welcome.
