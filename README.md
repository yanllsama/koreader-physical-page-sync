<p align="center">
  <img src="Reader_Sari Yuz - R. F. Kuang.epub_p.png" alt="Hata Ekranı">
</p>

<p align="center">
  <img src="Reader_Sari Yuz - R. F. Kuang.epub_p.png" alt="KOReader Physical Page Sync Preview">
</p>

# KOReader Physical Page Sync (Ninja Engine v4)

A non-destructive KOReader User Patch that synchronizes e-reader page turns with the actual physical pages of a printed book. If you care about reading statistics and tracking the real number of pages you have read, this patch is designed for you!

Tired of the default "1 screen = 1 page" or the generic 1500 characters per page (cpp) calculation? This patch dynamically links your screen turns to the printed book's actual page count, accurately tracks reading durations, adapts automatically when you change font size or rotate your screen, and survives KOReader updates without touching core files.

---

## Features

- **Zero-Touch User Patch Architecture:** Does NOT overwrite any core KOReader or plugin files. It loads safely into memory at runtime and survives KOReader updates without breaking.
- **True Physical Page Count:** Aligns the bottom progress bar, chapter remaining pages, estimated reading times, reading statistics, and database records to the exact page count of the printed book.
- **Smart Ninja Engine v4:** Accurately maps screen turns to physical pages. Intermediate reading durations across multiple screen turns are accumulated and recorded into the correct physical page without losing a single second — even during font or screen orientation changes.
- **Bottom Menu Quick Settings Tab:** Adds a dedicated open-book tab (*Physical Page Sync Settings*) right inside KOReader's bottom menu for one-tap access to all settings.
- **First-Open Setup Wizard:** Automatically offers a guided setup when you open a new reflowable book (EPUB, etc.) without a physical page count set, including direct font size adjustment before entering the page count.
- **Automatic Ratio Recalculation (Font Size & Screen Rotation):**
  - Unlocking Font Size and changing the font automatically recalculates the screen-to-page ratio once you close the menu or finish pinching.
  - Rotating the device between portrait and landscape (auto-rotation or menu) automatically recalculates the ratio for the new screen layout while keeping your Font Size Lock intact.
- **Font Size Lock & Protection:** Once synchronized, your font size is auto-locked to prevent accidental pinch-to-zoom or layout changes from disrupting your page ratio. Unlock anytime with a single tap.
- **Instant 0-Second Startup:** Precalculates and caches the optimal synthetic page layout (CPP), eliminating the 5–10 second freeze on book open.
- **Full Book Map Integration:** Fixes the Book Map widget — tick marks scale 1:1 to physical pages, TOC chapters and reading position arrows align properly, and tapping a tick takes you to the exact page in the book.
- **Optional 8-Language Pack (`1-physical-page-sync-lang.lua`):** Keeps the core patch clean English while offering full UI translation in **Turkish, Spanish, French, German, Portuguese, Italian, Polish, and Dutch**, automatically matching KOReader's active language.
- **PDF-Safe & One-Tap Reset:** Automatically stays out of the way on PDF files, and lets you restore KOReader's default pagination for any book with one tap.

---

## Installation

No file replacing, no backing up `main.lua`! Installing is as simple as dragging and dropping files into your `patches/` folder:

1. Connect your e-reader to your computer via USB (or SSH/SFTP).
2. Open your KOReader directory:
   - **Kindle:** `extensions/koreader/patches/` (or `koreader/patches/`)
   - **Kobo:** `.adds/koreader/patches/` (or `.koreader/patches/`)
   - **Android / Other:** `koreader/patches/` *(If the `patches` directory doesn't exist, simply create a new folder named `patches`.)*
3. Copy `2-physical-page-sync.lua` into the `patches/` folder.
4. *(Optional — for Turkish, Spanish, French, German, Portuguese, Italian, Polish, or Dutch UI)* Also copy `1-physical-page-sync-lang.lua` into the same `patches/` folder.
5. Restart KOReader.

---

## Usage

### Option 1: First-Open Setup Wizard (Easiest)
1. Open any reflowable book (EPUB, etc.) that doesn't have a physical page count set yet.
2. Tap **Yes, Set Up** on the welcome prompt.
3. Confirm whether your preferred font size is already set (or adjust it directly on the spot).
4. Enter the total physical page count of your printed edition and tap **Calculate & Save**.
5. The patch computes the optimal ratio, auto-locks your font size, and syncs your progress bar and statistics!

### Option 2: Bottom Menu or Statistics Menu
Open the **open-book tab** in KOReader's bottom menu (between Contrast and Settings gear), or go to **Top Menu → Reading Statistics → Physical Page Sync**.

**Available Controls:**
- **Active (Off / On):** Enable or disable Physical Page Sync for the current book.
- **Lock Font Size (Off / On):** Toggle font protection. Turn it off whenever you want to change font size — the patch will automatically recalculate the ratio for you!
- **Enter Page Count:** Enter or update the printed book's physical page count (unlock Font Size first if locked).
- **Reset Settings:** Clears all custom physical page settings for the current book and restores KOReader defaults.

---

## License

This project inherits the **GNU AGPLv3** license from the original KOReader project. All original credits go to the KOReader development team.
