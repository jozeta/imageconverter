# imageconverter

A native macOS app for **batch image processing**. Drop in a pile of images or folders, build a
pipeline once (resize, crop, watermark, clean metadata, rename, convert) and run it over all of
them. It reads every image format your Mac can decode and writes the common ones. Everything happens
on your Mac: no uploads, and no network access except the optional update check and download from github.com.

For anyone who regularly prepares photos for the web, for sharing or for archiving, and is tired
of doing it one image or one operation at a time.

**Version:** 1.5.3 · **Status:** released — signed and notarized, sandboxed, works offline (only the optional update check and download, and Apple's enlargement model if you choose to download it, go online).
Started 2026-11-13. The full design is in
[docs/superpowers/specs/2026-11-13-imageconverter-design.md](docs/superpowers/specs/2026-11-13-imageconverter-design.md).

## Privacy

- **No network access except the optional update check and download from github.com.** No telemetry, no uploads. Nothing goes online until you allow it: the first launch asks once whether to check for updates when the app starts, and **Check Now** in About imageconverter checks on demand. A check asks GitHub's release API for the latest release; like any web request it shows GitHub your IP address and standard HTTP headers (such as your preferred languages), and the app adds only `User-Agent: imageconverter/<version>`. The app's only network entitlement is outgoing connections (`network.client`, no server), the networking code is one file (`Sources/Imageconverter/Update/UpdateClient.swift`), and a test fails the build if networking APIs or web addresses appear anywhere else. See [Updates](#updates).
- **Built only on Apple frameworks** (SwiftUI, AppKit, Foundation, Observation, Charts, ImageIO, Core Graphics, Core Image, Core Text, Core Services, Metal, Accelerate, Vision, UniformTypeIdentifiers, UserNotifications, Security, CryptoKit, VideoToolbox, Core Video, Core Media, Foundation Models, App Intents); no third-party code.
- **Alt text stays on this Mac.** [Generated alt text](#write-alt-text-on-this-mac) comes from Apple's on-device model (Apple Intelligence, macOS 27 and later): the image and the text never leave the Mac, and no server model is used. The app never asks macOS to download the model; when it isn't ready, no alt text is written.
- **Apple's enlargement model.** The only other network activity: if you choose to download Apple's enlargement model (for [Enlarge with machine learning](#enlarge-with-machine-learning), macOS 26 and later), macOS downloads it from Apple. imageconverter itself sends nothing; the download starts only from **Download…** in the Resize step, after you agree, and batches, jobs, the command line, services, scripts and links never start it.
- **Your files are untrusted input.** Images, SVG watermarks, preset and template files, `imageconverter://` links and AppleScript requests are all validated before use. Limits in force: images up to 250 megapixels, 65,535 px on a side, min(4 GB, a quarter of the Mac's memory) of decoded memory and 2 GB per file (first frame only); SVG files up to 1 MB, 20,000 elements, 64 levels deep; preset and template files up to 1 MB; links up to 16,384 characters. Help ▸ Privacy… shows these as built. See [SECURITY.md](SECURITY.md).
- **Privacy scan.** When you add images, the app reads each file's header and metadata (never the pixels) and looks for: GPS location (high), camera and lens serial numbers (high), an embedded thumbnail whose shape differs from the image, which may show the uncropped photo (high), owner or author names (medium), edit history and document IDs (medium), capture dates (low) and camera, device or software (low). A shield chip under the image count says what was found ("2 images share their location"); click it for a list per image with the values found (for example "GPS position: 59.3293° N, 18.0686° E" or "Body serial number: SN 1234…"; shown as plain text, at most 200 characters, the whole shown value on hover). Each image's name is a link: it selects the image, shows it in the preview (opening the preview when it is hidden) and opens the [metadata panel](#change-one-images-metadata) at the first finding; each value links to its own row there, highlighted. **Remove these from the output** which turns on the Metadata step with the matching removals (anything you already remove stays removed). The Metadata step's removals are a floor: images an **If … then … else** step sends to its own **Set metadata…** or to **Copy original unchanged** lose them too. The preview table's **Privacy** row shows what the original has and what the result would still carry, scanned from the output the app would write. Originals are never changed. The panel's opt-in **Also look for faces and text (on this Mac)** switch (off by default, remembered) also checks the pixels with Vision on this Mac and lists "2 images show faces" or "1 image contains text", each with **Add a Redact step**, which adds a configured [Redact step](#hide-faces-and-text) without running anything (for text a Solid colour step; an existing step that already covers it is left alone, a filling one is widened). It is a quick check with the Redact step's detection on a copy at most 2048 px long (the Redact step looks closer: small text in a large image may only be found by the step itself); images it couldn't check are listed as "Couldn't check 2 images: …" rather than counted as clean, and the panel's explanation then says it also looked at the pixels. When no metadata is found the chip says "No private metadata found", so the panel can still be opened.
- **Temporary files are deleted, not wiped.** Output is written to a hidden temporary file next to its destination and moved into place; on cancel, quit or a failed write the app deletes these files. On SSDs and APFS, deleting (or overwriting) a file does not reliably erase its old blocks, so the app does not claim to securely wipe anything.

<table>
  <tr>
    <td><img src="docs/privacy-panel.png" alt="The privacy panel" width="400"><br>The shield chip's panel: findings per image, with severity</td>
    <td><img src="docs/privacy-window.png" alt="The Privacy window" width="300"><br>Help ▸ Privacy…: the statement and the limits in force</td>
  </tr>
</table>

## What's new

### 1.5.3 (2026-12-15)

Bug fixes from a full bug check (details in [CHANGELOG.md](CHANGELOG.md)):

- **Updates and quitting**: the old version no longer hangs when it quits for the relaunch; ⌘Q, the Dock's Quit and logout work while an update question or offer is showing; nothing new starts while an update installs, and a failed relaunch is shown in the main window.
- **Jobs**: an interrupted job (crash, force quit, second Ctrl-C) no longer processes files it had already finished, which in Overwrite originals mode meant resizing or watermarking them twice.
- **Never lose files**: an original that a failed in-place replace left elsewhere is moved back or kept under `name (original).ext`; no empty files are left on exFAT after a forced stop.
- **Preview**: selecting an image is fast again with conditions that can skip images; the faces-and-text privacy check no longer piles up; filmstrip thumbnails don't stay blank; the list and Rename example update after Overwrite originals; the selection stays put when trashed originals are removed; VoiceOver reaches the histogram's Original/Result switch.

### 1.5.2 (2026-11-18)

- **Updates**: after **Install and Relaunch** the old version now quits instead of staying on "Installing…" (macOS won't quit an app with a sheet open). Updating *to* 1.5.2 from 1.5.1 or older can still leave the old copy open once: the update is installed, force-quit the old copy (⌥⌘Esc).

### 1.5.1 (2026-11-18)

- **Preview**: a transparent image converted to JPEG (or BMP) shows white on the After side, as it is written, instead of the checkerboard; while Redact looks for faces and text in a newly selected image, the previous image's result no longer stands in for it.
- **Histogram**: an opaque backing, so bright images don't wash it out, and a size that follows the preview (compact on short windows).
- **Output**: the "Output" heading and its **+** stay in view when the outputs scroll.
- **Redact**: the strength help now says the finest setting can leave a little of a text line's shape (Solid colour hides it completely).

### 1.5.0 (2026-11-18)

- **Histogram and clipping**: a chart button in the preview header (View ▸ Show Histogram, ⌥⌘G) shows the RGB and luminance histogram of the Original or the Result; View ▸ Show Clipping (⌥⌘J) marks clipped highlights red and crushed shadows blue.
- **Output cards**: every output is now a card under the Output heading: **Output 1**, then **Output 2**, **Output 3**, … all with the same look.
- **Redact**: the size sliders now work on every photo (**Blocks across**, Coarse to Fine, and Blur **Strength**, relative to each area), text on transparent images is found, and previews with Redact load much faster.
- **Faster**: clicking another image shows a quick preview at once ("Refining…") and then the exact one; faster downsampled JPEG decodes, HEIC thumbnails and adding large folders.
- **Never lose files**: runs at the same time into one folder can no longer replace each other's files (also on exFAT cards), and very long names are shortened instead of failing.
- **Fixes** from a full bug check: fresh privacy, estimate, metadata and thumbnails after an Overwrite originals run; GPS inside XMP location structures is found and removed; Shortcuts actions run one at a time; clean quits; nested conditions in a file can no longer crash the app; command-line `SIGTERM`/`SIGHUP`, `--` and quoted `--variant` values. See [CHANGELOG.md](CHANGELOG.md) for the full list.

### 1.4.0 (2026-11-16)

- **Shortcuts**: seven actions in the Shortcuts app — Convert Images, Apply Preset to Folder, Run Job, Strip Metadata, Resize Images, Convert Format and Get Image Metadata — that run in the background. See [Automate](#automate-with-shortcuts-applescript-and-the-command-line).
- **Output panels**: **+** at the top right of Output adds a full copy of the Output panel, with its own format, settings and **Save to** folder. The size estimate moved behind an **ⓘ** next to the format. A grab handle above Output collapses it with a click or resizes it with a drag.
- **Metadata panel**: a panel right of the preview (⌥⌘I, closed by default) shows the selected image's metadata; edit, remove or add fields for that image's outputs (the original isn't changed). Privacy findings now show the values found, with links that open the image and the field.
- **Color step**: re-color (tint, duotone, sepia, replace a colour, hue shift) and reduce colours (2–256, optional dithering, palette PNGs).
- **Perspective**: keep the original size, and fill empty areas with a colour, transparency or extended edges.
- **Adjust**: a Soft ↔ Sharp slider and presets, with 16 built-in looks.
- **Redact**: adjustable block size and blur strength (small sizes are raised so text stays unreadable), and much more reliable text detection, including small text in large photos.
- **Rename**: more insert options, and a step for the counter. Previews open in **Split** by default.

Older versions: see [CHANGELOG.md](CHANGELOG.md).

### 1.3.0 (2026-11-16)

Five on-device AI features, all running on your Mac with Apple's frameworks (nothing is uploaded):

- **Smart crop**: Crop and Resize's fill-and-crop get a **Focus** setting: Position, **Subject** or **Faces**, found with Vision.
- **Content conditions**: If … then … else can check what an image **shows**, how many **faces** it has, whether it **contains text**, and on macOS 15+ its **aesthetics score** and whether it's a **screenshot or document**. The `{labels}` token puts what Vision sees into keywords, Finder tags, subfolders and notes.
- **Redact step**: hides faces and/or text with blur, pixelation or a solid colour (the default for text). Best effort, so check the results; an image whose detection fails is not written. Face regions in the metadata are removed too. The privacy panel can optionally look for faces and text and suggest the step.
- **Enlarge with machine learning** (macOS 26+): a Resize mode using Apple's image super-resolution, 2×, 3× or 4×. macOS downloads Apple's model once, only when you press Download… and agree.
- **Alt text** (macOS 27+, Apple Intelligence): the Metadata step can write an alt-text description generated by Apple's on-device model, after any Redact step, so hidden faces and text stay hidden.

### 1.2.0 (2026-11-15)

- **Updates**: About imageconverter has **Check Now** and **Check for updates when the app starts**. The first launch asks once whether to check automatically; nothing goes online before you say yes. When a newer version is out, **Install and Relaunch** downloads it from GitHub, and a small installer service inside the app checks the download (checksum, size limits, your notarized Developer ID signature, no downgrades) before replacing the app and reopening it. The only network access is this check and download, to github.com.

### 1.1.0 (2026-11-15)

- **Extra outputs**: up to 8 more files per image in one run (**+** at the top right of the Output heading), each with its own format, compression, size, name suffix and optional subfolder, written beside the main output as new files. The size line lists every output, the preview shows a "+N outputs" chip, reports have a row per output, and failed extra outputs are shown in the end-of-run notice, notification and error log. Command line: `--variant "name=thumb,format=jpeg,quality=70,long=400,suffix=_thumb"`.
- **Lossless metadata edits**: when only metadata changes and the format stays the same, JPEG and HEIC image data is copied untouched instead of re-encoded ("Metadata only, pixels untouched"). The copy keeps only known-safe JPEG segments (no Photoshop previews, comments or embedded thumbnails) and is checked after writing; anything doubtful is re-encoded with a note.
- **When finished**: reveal the outputs in Finder and/or get a notification when a run ends; clicking the notification opens the Report.

### 1.0.0 (2026-11-14)

First release: a signed and notarized, sandboxed app with the command-line tool inside. The highlights:

- **README screenshots** are generated by `scripts/screenshots.sh` (sample images from `scripts/make-sample-images.swift`), and Installation covers the zip, building from source, Gatekeeper and the command-line tool.
- **Open images with the app**: drop images or folders on imageconverter's Dock icon, choose it in Finder's **Open With**, or run `open -a imageconverter photo.jpg`; they are added to the batch in the open window (no extra windows). In the sandboxed app a folder opened this way can be written into for the session, like a dropped one.
- **Folder Access ▸ Add Folder…** allows a folder ahead of time, so scripts, links and Quick Actions can use the files in it.
- **Overwrite with rename**: *Overwrite original files* now works with the Rename step. The renamed result is saved next to the original, which then goes to the Trash; an unchanged name and format still replaces the file in place.
- **Hover help**: rest the pointer on a step's title (or Output) for 1.5 s to see what it does and how to use it.
- **Many more conditions**: If … then … else can now check the file name, extension and folder, the date taken, created or modified, any metadata field (lens, ISO, copyright, keywords, …), megapixels, aspect ratio, bit depth, color space and profile, DPI, EXIF rotation and animation, each with **Not**; and its branches can save into a subfolder, add Finder tags or keywords, apply a saved preset, stop checking later conditions or add a note to the report. See [Process images differently](#process-images-differently-by-size-format-or-orientation).
- **App bundle and release script:** `scripts/release.sh` builds a universal, sandboxed `imageconverter.app` with the command-line tool inside (`Contents/Helpers/imageconverter`), and `scripts/install-cli.sh` puts that tool on your PATH. See [Build the app bundle](#build-the-app-bundle).
- **Folder access** for the sandboxed app: a run that needs a folder asks for it once with a pre-filled panel, and the answer is remembered (Help ▸ Folder Access… lists and removes them); the output folder, watermark images and an interrupted batch keep bookmarks so they still open after a relaunch. See [Folder access](#folder-access).
- **Privacy**: an automatic privacy scan with a shield chip and panel ("Remove these from the output"), a Privacy row in the preview table, and Help ▸ Privacy… with the offline statement and the limits in force. See [Privacy](#privacy).
- **Jobs** (Window ▸ Jobs, ⌘J): watch folders or run on a schedule with a saved pipeline or a linked preset, while the app is open; one run at a time per job, a catch-up run when watching starts, a report file per run, notifications, and an optional menu bar mode. See [Process a folder automatically](#process-a-folder-automatically).
- **Reports and history**: after a run the Report section shows summary cards with Export (CSV, JSON, HTML, text) and the error log, and Window ▸ History (⌥⌘H) keeps the last 100 runs, manual and jobs. See [Reports and history](#reports-and-history).
- **Performance**: Pause/Resume (⌥⌘.), "12 / 124 · 3.4 img/s · about 2 min left", each image's stage in the list and as a ring on the thumbnails, a Performance panel (CPU, memory, workers, img/s, MP/s, elapsed), Low-memory mode, Process Next, a preview that keeps working during a run, and an offer to resume a batch that was interrupted. See [Performance](#performance).
- Finder Quick Actions ("Convert with imageconverter" and up to 5 pinned presets), AppleScript commands (`convert`, `add files`, `run batch`, `presets`) and `imageconverter://` links, active once the app is packaged (milestone 6). See [Finder Quick Actions, AppleScript and links](#finder-quick-actions-applescript-and-links).
- Watermark editor: rotation (with 0°/−45°/45°/90° buttons), a Tiled layout (spacing, staggered rows), shadow and outline for text, an **Insert** menu for tokens such as `{filename}` and `{year}` with the text shown for the selected image, SVG logos (including Illustrator exports), and a **Templates** menu (Apply, Save as template…, Delete).
- If / then / else steps: test each image's size, file size, format, transparency, orientation, GPS or camera, and give it its own steps, output, metadata or rename, copy it unchanged or skip it; the preview shows which branch an image takes, and skipped files are counted apart from failures.
- Geometry editors: free angle and straighten, Perspective (Auto and keystone), Trim and the canvas Ratio mode.
- Compression modes in the Output row: Quality, Target size, Maximum size and Smart, Progressive JPEG, Optimise PNG and AVIF; the estimate shows the chosen quality.
- Compression report: size percentages in the estimate and preview, a "saved" toast after a run, and a Report section in the sidebar (per-file sizes, skipped files, notes).
- **Save to** dropdown in the Output row (new folder, same folder, overwrite originals) replaces the Settings window, and the same-folder suffix defaults to `_new`.
- Adjust step: exposure, brilliance, highlights, shadows, contrast, brightness, black point, saturation, vibrance, warmth, tint, hue, sharpness, definition and noise reduction.
- Find and replace (plain text or regular expression) in the Rename step.
- Size estimate ("Original → about") under the quality slider.
- Grab handles on the panel edges and View > Hide Preview (⌥⌘P) / Collapse Pipeline (⌥⌘L); the window resizes with them.
- Original | Result table under the preview (name, folder, dimensions, size); progress bar and Cancel above it during a run.
- Drop images or folders anywhere in the window (not only on the drop zone, also on a pipeline step); the window highlights while you drag. While a batch runs, nothing can be added (drops, **Add…** and File ▸ Add Images… are off); a folder still being scanned when a run starts (from a Finder service, a script or a link) is added after the run, with a note. **Clear** while "Adding…" shows also stops that scan: nothing comes back afterwards.
- Pipeline rows reorder with a drag handle (Move Up/Down in the context menu).
- Zoom the before/after preview with a trackpad pinch (or ⌘+ / ⌘− / ⌘0); both sides stay in sync, so encoder artifacts are easy to compare.
- Compare modes (View ⌘1…⌘4): Side by side, Split with a draggable divider, Difference (amplified, with PSNR and mean error) and Single (hold Space or press B for Before); a checkerboard shows transparency; "Compare quality…" encodes the image at 40/60/80/95 % to pick a quality; the batch shows as a filmstrip, grid or list (with each file's result after a run).
- Presets (save, save as, rename, delete, reset; three built-ins) and a collapsible before/after preview with a filmstrip of the batch.
- Watermark step: text (font, colour, shadow, outline, tokens such as `{filename}` or `{year}` filled in per image) or an image (e.g. a PNG or SVG logo, optional shadow), placed once at one of nine positions or tiled over the whole image, with size relative to the image, opacity, margin, rotation and reusable templates.
- Metadata step (remove location, camera details or everything; set artist, copyright and description) and Rename step with tokens ({date}, {camera}, {counter:000}, …) and a live example.
- Wide-colour (Display P3) photos keep their colour when resized and saved as JPEG; opaque images stay opaque through steps; memory use accounts for enlargement.
- Pipeline steps: resize, crop, rotate/flip, canvas/padding and color profile; steps can be reordered, switched off and removed; the pipeline is kept between launches. Large images are scheduled by memory use; file types macOS can't read (e.g. SVG) are ignored when adding folders.

### 0.1.0

- Project created. Older versions are listed in [CHANGELOG.md](CHANGELOG.md).

## Features

- **Reads** every format macOS can decode: HEIC, JPEG, PNG, TIFF, GIF, BMP, WebP, AVIF, PSD, camera
  RAW, JPEG 2000, ICNS and more. Animated and multi-page files are read using their first frame.
- **Writes** JPEG, PNG, HEIC and TIFF, plus GIF, BMP and JPEG 2000 where macOS supports them, with
  quality and compression options.
- **Several outputs per image**: besides Output 1, up to 8 extra outputs (for example a thumbnail and
  a web-sized copy), each a full output panel with its own format, quality, size, name suffix and **Save to**
  (beside Output 1, next to the original, in a subfolder next to it, or a folder of its own), written in
  the same run from one decode (see [Write several outputs per image](#write-several-outputs-per-image)).
- **Pipeline** of steps, applied in order to every image. Steps can be switched off and reordered:
  - (available) **Resize**: a grouped mode picker. *Pixels*: max width, max height, fit inside a box,
    exact size (stretch, fit and pad, or fill and crop, which has the same **Focus** as Crop), longest edge,
    shortest edge, minimum size.
    *Scale*: percentage (1 to 1000). *Machine learning* (macOS 26 and later): **Enlarge with machine learning**
    2×, 3× or 4× with Apple's super-resolution model, see [Enlarge with machine learning](#enlarge-with-machine-learning).
    *Print*: physical size in cm or inches at a DPI (leave one side empty
    to follow the aspect ratio; with both set the image fits inside). Every mode keeps the aspect ratio
    except Stretch. "Don't enlarge" is on by default and is hidden for the modes where it makes no sense
    (percentage, physical size, print sheet, minimum size, stretch). A **Presets** menu fills the editor, grouped:
    *Print* (Photo in cm: 9 × 13 to 50 × 70; Photo in inches: 4 × 6 to 16 × 20; Paper: A6 to A2, Letter, Legal,
    Tabloid; all at 300 dpi as a **Print sheet**, which fits the image inside the sheet turned the way round
    its own orientation needs, so a landscape photo into 10 × 15 cm gets 15 × 10 cm), *Web* (Thumbnail 150 px
    to Extra large 2560 px and Email 1024/1600, longest edge, don't enlarge), *Devices & wallpapers*
    (iPhone, iPad, MacBook screens, Full HD, 4K, 5K, ultrawide), *App & web assets* (avatar, profile, favicons,
    Open Graph, blog header), *Social media* sizes (exact size, fill and crop, enlarging) and *Resolutions*
    such as 1080p and 4K (fit inside, don't enlarge). Applying a preset never changes the resampling or the DPI
    setting. Pick the **resampling** (Lanczos, Bicubic, Bilinear, Nearest neighbour). **Set DPI** (default
    300) labels the output's print resolution without changing pixels.
  - (available) **Crop**: fixed size or aspect ratio (a menu of common ratios or a custom one), with a **Focus**:
    **Position** (an anchor point, the centre by default), **Subject** (what stands out, found on this Mac with
    Vision) or **Faces** (every face; without faces the subject, then the centre). See
    [Crop around the subject or faces](#crop-around-the-subject-or-faces)
  - (available) **Rotate / flip**: 90° turns, an **Angle** (slider −45…45°, or type −180…180°, clockwise) with
    **Fill corners** (white, transparent or a colour; the canvas grows) or **Crop to fit (straighten)** (the
    largest centred rectangle with the original ratio), **Mirror (flip horizontally)** and **Flip vertically**
  - (available) **Redact**: hides **faces**, **text** or both, found on this Mac with Vision, with a **blur**
    (default for faces), **pixelate** or a **solid colour** (default for text), each box grown by a **padding**
    (15 % by default). An image Vision can't check isn't written. Best effort: check the results. See
    [Hide faces and text](#hide-faces-and-text)
  - (available) **Perspective**: **Auto** finds a document or screen and squares it up (the report says "No
    document edges found" if there is none); **Vertical** and **Horizontal** keystone sliders (−100…100) are
    applied after it. **Output size**: **Fit the corrected image** (default) or **Keep original size** (exactly
    the source's width and height: the corrected image is scaled to fit inside, centred, or with *Crop to the
    image* scaled to fill and cut from the centre). **Empty areas**: **Crop to the image** (default; the largest
    rectangle with no empty corners; steps saved by 1.3 or earlier keep their earlier crop until you change them),
    **Fill with colour** (default white), **Transparent** (each output decides: JPEG and BMP outputs, extra outputs
    too, get the fill colour and the report says "No transparency in JPEG; filled with #FFFFFF"; PNG keeps alpha)
    or **Extend edges** (the image's edge pixels repeated outwards). The same choices apply to Auto
  - (available) **Trim**: removes a border of transparent pixels, one **Colour**, or the **Edge colour**
    (the colour of the top-left pixel); **Tolerance** 0–100 % and **Padding** in pixels keep a margin
  - (available) **Canvas / padding**: padding in pixels or percent, a fixed canvas size, or a **Ratio** (1:1 … 3:4 or
    custom) that grows the shorter side without cropping, with an anchor and a background colour
  - (available) **Color**: convert to sRGB, Display P3 or Gray (or keep the profile), then **Re-color** (Tint,
    Duotone, Sepia, Replace colour, Hue shift) and **Reduce colours** to a palette of 2–256 colours with or without
    dithering (PNG is then written as a palette PNG when it can be)
  - (available) **Adjust**: exposure, brilliance, highlights, shadows, contrast, brightness, black point,
    saturation, vibrance, warmth, tint, hue, soften ↔ sharpen, definition and noise reduction, plus 16 built-in
    looks and your own Adjust presets
  - (available) **Watermark**: text (with tokens, shadow and outline) or image (raster or SVG), single or tiled,
    with position, size, opacity, margin and rotation controls, and watermark templates
  - (available) **Condition** (if / then / else): up to 10 checks, all or any of which must hold, each of
    which can be turned around with **Not** ("is not", "does not contain", "has no"). Name & location: file
    name contains / starts with / ends with / is / matches a pattern (optionally matching case), extension,
    folder path. Dates: date taken (EXIF, else XMP), file created, file modified: before, after, between,
    within the last N days, in a year or month, or present at all. Metadata: camera make and model, lens, ISO,
    focal length, aperture, shutter speed, artist, copyright, title, description, keywords, software and any
    allowlisted EXIF/IPTC/XMP field (is, contains, is present, is missing; numbers also more than / less than /
    at least / at most). Image: longest edge, width, height, megapixels, aspect ratio, orientation, file size,
    format (a writable format or any file type, e.g. camera RAW), transparency (checked on a small
    thumbnail), bit depth, color space, embedded color profile, DPI, rotated by EXIF orientation, animated or
    multi-page, location, camera. Content (analysed on this Mac with Vision, best effort): **Shows** (any or all of
    chosen labels, e.g. dog, beach, food), **Face count**, **Contains text**, and on macOS 15 or later **Aesthetics
    score** and **Screenshot or document**. Each branch (up to 20 actions) can add image steps (not another condition)
    or **apply a saved preset**'s steps and settings, change the output format and settings, metadata or rename
    for that image, **save into a subfolder** (rename tokens, e.g. `{date:yyyy}/{date:MM}`), add **Finder
    tags**, add **keywords**, **copy the original** unchanged (same bytes and extension, nothing decoded; in
    overwrite mode the file is left as it is), **skip** it (nothing written; reported as "Skipped by a
    condition", not as a failure, and not given a counter number), **stop** checking later conditions, or add
    a **note** to the report. Conditions are tested against the **source file** (its header), not against the
    image part-way through the pipeline, so a resize before a condition doesn't change what it sees. With
    several conditions, later overrides win and skip wins over copy. The preview and size estimate follow
    each image's own branch.
  - (available) **Metadata** (always last, above Output): strip everything (with a keep list) or single
    groups, set title, artist, copyright, description, keywords, date taken, GPS and allowlisted extra fields,
    with templates; the color profile is always kept. On macOS 27 with Apple Intelligence it can also
    [write alt text on this Mac](#write-alt-text-on-this-mac)
  - (available) **Rename** (always last): a pattern such as `{date:yyyy-MM-dd}_{camera}_{counter:000}`,
    with a live example
- **Presets**: save a pipeline under a name (Save, Save as, rename, delete, reset to the saved version, and **More ▸ Clear All…** to empty the image list and start again from an empty pipeline), start from three built-ins, or set up a one-off run without saving. A preset holds the steps, output format and quality, metadata and rename; the output mode stays a global setting.
- **Live preview** of the selected image before and after the pipeline, with its new name and
  size, an Original | Result table (name, folder, dimensions, file size with a live estimate), and the batch as a filmstrip, grid or list; pinch to zoom in sync in every comparison mode (side by side, split, difference, single), with a checkerboard behind transparent images and a quality ladder to choose the output quality. A newly selected image renders at once; edits render in the background 300 ms after the last change (simple looks show a quick preview at once while you drag, marked "Refining…"). The preview (⌥⌘P) and the pipeline can both be collapsed for a compact window; the choice is remembered.
- **Histogram and clipping** (⌥⌘G, ⌥⌘J): RGB and luminance histogram of the original or the result, with the share of clipped highlights and shadows, and an overlay marking the clipped pixels. See [Preview before running](#preview-before-running).
- **Metadata panel** (⌥⌘I): the selected image's metadata by group, searchable; edit, remove or add fields for that image's outputs only (the original is never changed). See [Change one image's metadata](#change-one-images-metadata).
- **Safe runs**: progress with cancel, unreadable files skipped and listed at the end, no
  half-written files, and name collisions resolved with `_2`, `_3`, …. **Never loses files:** a file is moved
  into place only if nothing has its name, so two runs at once into one folder (a manual run next to a job, several
  Shortcuts actions, the command line) or a file another app saves meanwhile is never replaced: the new file takes the
  next free `_2`, `_3`, … and the report, Finder tags and "When finished" name the file really written; in overwrite
  mode the original goes to the Trash only after that file is in place. Names longer than the 255-character limit (a
  long source name plus the suffix, `_2` or a longer extension) are shortened at the end of the name instead of failing.
- **Updates**: Check Now in About imageconverter (and, if you allow it, a check at every launch) finds a newer
  GitHub release; **Install and Relaunch** downloads it, checks its checksum, Developer ID signature and
  notarization, swaps it in (the old app goes to the Trash) and relaunches (see [Updates](#updates)).

## Screenshots

Generated with `scripts/screenshots.sh` from synthetic sample images (nothing personal or copyrighted).

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/main.png" alt="Main window" width="400"><br>The main window: the batch, one resize step and the before/after preview</td>
    <td width="50%"><img src="docs/screenshots/compare-split.png" alt="Split compare" width="400"><br>Split compare: drag the divider to see Before and After on one image</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/quality.png" alt="Compare quality" width="400"><br>Compare quality: the image encoded at 40, 60, 80 and 95 % with file sizes</td>
    <td width="50%"><img src="docs/screenshots/pipeline.png" alt="Pipeline with Resize and Watermark" width="400"><br>A pipeline with Resize and Watermark open; hover a step title for help</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/adjust.png" alt="Adjust step" width="400"><br>The Adjust step: light and colour sliders, with the preview updating live</td>
    <td width="50%"><img src="docs/screenshots/output-target-size.png" alt="Output with a target size" width="400"><br>The Output 1 card set to a target size: the quality is chosen to fit the size</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/outputs.png" alt="Output panel with two extra outputs" width="400"><br>Two extra outputs, each with its own format and Save to; the ⓘ box lists every output's size</td>
    <td width="50%"></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/metadata.png" alt="Metadata step" width="400"><br>The Metadata step: remove location and camera details, and see what the result still carries</td>
    <td width="50%"><img src="docs/screenshots/rename.png" alt="Rename step" width="400"><br>The Rename step with tokens and a live example of the new name</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/condition.png" alt="Condition step" width="400"><br>An If … then … else step: different handling for large images that carry a location</td>
    <td width="50%"><img src="docs/screenshots/privacy.png" alt="Privacy panel" width="400"><br>The privacy panel: what each image shares, with severity and one click to remove it</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/jobs.png" alt="Jobs window" width="400"><br>Jobs: watch a folder or run on a schedule, with a pipeline of its own</td>
    <td width="50%"><img src="docs/screenshots/history.png" alt="History window" width="400"><br>History: every run, with per-file sizes and savings</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/about.png" alt="About window" width="400"><br>About: version, updates and the privacy statement</td>
  </tr>
</table>

## Installation

Requires macOS 14 (Sonoma) or later, on Apple silicon or Intel.

**Download (when a release is published):**

1. Download `imageconverter-<version>.zip` from the project's GitHub Releases page (no release has been published yet).
2. Double-click the zip, drag `imageconverter.app` to your Applications folder and open it.
3. On the first launch macOS checks the app once. A notarized build opens at once. The ad hoc or not-notarized builds
   that `scripts/release.sh` makes without a Developer ID are blocked by Gatekeeper ("can't be opened" or "unidentified
   developer") when they come from another Mac: right-click the app and choose **Open**, then confirm, or run
   `xattr -dr com.apple.quarantine /Applications/imageconverter.app`. A build you made on this Mac needs neither.
4. Check the download against the `.sha256` file next to the zip: `shasum -a 256 -c imageconverter-<version>.zip.sha256`.

**Build the app from source** (needs Xcode: a release with the Shortcuts actions can't be built with only the
Command Line Tools):

```sh
git clone <this repository> && cd imageconverter
scripts/release.sh          # builds dist/imageconverter.app and a zip, ad hoc signed
open dist
```

Copy `dist/imageconverter.app` to Applications. Signing with a Developer ID and notarizing are described in
[Build the app bundle](#build-the-app-bundle). For development, `swift run` opens the app window and `swift build`
compiles it (see CLAUDE.md for tests and lint).

**Command-line tool:** the app carries it at `imageconverter.app/Contents/Helpers/imageconverter`. Run
`scripts/install-cli.sh` to link it as `~/.local/bin/imageconverter` (no sudo; pass the app's path if it isn't in
`/Applications`; the script tells you if that folder isn't on your PATH). See [Command line](#command-line).

### Build the app bundle

```sh
scripts/release.sh                 # ad hoc signed: dist/imageconverter.app + dist/imageconverter-<version>-unsigned-adhoc.zip
SIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE=<profile> scripts/release.sh --notarize
```

The script reads the version from `VERSION` (must be `x.y.z`, three numbers without a suffix), checks that
Xcode's App Intents tool is there (it stops before building when it isn't, unless `SKIP_APPINTENTS=1`), builds a
universal (arm64 + x86_64) release (falling back to this Mac's architecture, with a warning, only when the
toolchain can't build a second architecture, i.e. Command Line Tools without Xcode, which is only possible with
`SKIP_APPINTENTS=1`; any other build error stops the script), and assembles the bundle in a temporary folder:
the app, `AppIcon.icns` (from `Resources/AppIcon.png`), the AppleScript dictionary, the Shortcuts actions'
metadata (`Contents/Resources/Metadata.appintents`, see below), and an `Info.plist` made
from `scripts/Info.plist.template` plus `Resources/Info-fragments.plist` (Services, AppleScript, `imageconverter://`
links), with `CFBundleShortVersionString` = `VERSION`, `CFBundleVersion` = the number of commits and the
copyright year from the last commit (holder from `LICENSE`). Only a signed and verified bundle is moved into
`dist/`, replacing the previous app and any older zips there; a failed run leaves `dist/` as it was.

| Setting | Default | Meaning |
| --- | --- | --- |
| `SIGN_IDENTITY` | `-` (ad hoc) | The codesign identity. Ad hoc builds run only on this Mac without a Gatekeeper warning. |
| `NOTARY_PROFILE` | none | A `notarytool` keychain profile (`xcrun notarytool store-credentials`); required by `--notarize`. |
| `SKIP_APPINTENTS` | unset | `1` builds the app without `Metadata.appintents`, so Shortcuts lists no actions; the script prints "App Intents metadata skipped (SKIP_APPINTENTS=1)". Only for CI, whose older Xcode can't run the metadata step. Refused with a real `SIGN_IDENTITY` or `--notarize`, before anything is built. |
| `--notarize` | off | Submit to Apple's notary service, wait, staple, and write `dist/imageconverter-<version>.zip`. Refused with an ad hoc identity or without `NOTARY_PROFILE`. When the submission isn't `Accepted`, prints the notary log and fails. |

Both executables get the hardened runtime. The app is signed with `Resources/imageconverter.entitlements`:
App Sandbox, user-selected read/write files and app-scoped bookmarks, and outgoing network connections only
(`network.client`, for the update check). The script checks the signature (`codesign --verify --strict --deep`),
that the sandbox and network client entitlements are there and that no network server entitlement is. The command-line helper is signed **without** the sandbox: you run it from Terminal with your
own permissions on whatever paths you name. A real identity without `--notarize` gives
`…-not-notarized.zip`. Every zip gets a `.sha256` file next to it. Credentials stay in the keychain.

**Shortcuts metadata.** Shortcuts lists an app's actions only when its bundle carries
`Contents/Resources/Metadata.appintents`. Xcode makes that file in a build step that `swift build` doesn't run, so
the release script runs Xcode's own `appintentsmetadataprocessor` on what the universal `swift build` leaves behind
(the app module's source list and the compiler's `.swiftconstvalues` for arm64 and x86_64), copies the result into
the bundle and checks that it lists all seven actions, that none opens the app, and that each has its App Shortcut.
This needs Xcode (not only the Command Line Tools): a release with Shortcuts actions is always built with Xcode
selected (`xcode-select -s /Applications/Xcode.app`). CI sets `SKIP_APPINTENTS=1` for its bundle check, so its
build has no Shortcuts actions. `swift build`, `swift run` and `swift test` are unchanged.

## Configuration

The output settings are in the Output panel of the sidebar (the Output 1 card) (there is no Settings window). The pipeline itself (steps and output format) is edited in the sidebar and saved automatically (UserDefaults key `currentPipeline`); if it cannot be read at launch you start with an empty pipeline and the default output.

| Setting | Options | Default |
|---------|---------|---------|
| Save to | New folder · Same folder as original · Overwrite original files (the "Save to" dropdown in the Output 1 card). Overwrite replaces each original; with a new name (Rename step) or format the result is saved next to it and the original goes to the Trash after the new file is saved | New folder |
| When finished | Nothing · Reveal in Finder · Notify me · Reveal and notify (the "When finished" dropdown under Save to). Applies to every run of the main window, including runs started from Finder Services, AppleScript and links; jobs have their own notifications. Reveal selects the written files in Finder (up to 50; with more it opens their folders). Notify posts "Run finished" with the counts and space saved, only when imageconverter is not the frontmost app. The first time you pick a notify choice macOS asks for permission; if notifications are off, a note says where to turn them on. Not stored in presets | Nothing |
| Extra outputs | Up to 8 more files per image, added with the **+** at the top right of the Output panel; each is a card of its own under the **Output 1** card. Each has a name (its label in the report; new ones are *Output 2*, *Output 3*, …, starting from Output 1's settings), its own format, quality or compression mode, a size (*Same as Output 1*, *Longest edge*, *Max width*, *Max height* in pixels, shrink only; or *Percentage* 1–1000 %, above 100 enlarges), a name **suffix** (required, different for every output, compared ignoring case, also between outputs in different folders; `/` and `:` become `-`), a **Save to** (*Beside Output 1* (default), *Same folder as original*, *Subfolder next to original* with a folder name, or *New folder* with a chosen folder; never overwrite) and an optional **subfolder** (rename tokens allowed, under Output 1's folder or the chosen folder). Saved with the pipeline, presets and jobs. Run stays disabled while a suffix is empty or used twice | none |
| Output folder | Any folder (used by "New folder") | asked on first run |
| Check for updates when the app starts | Checkbox in About imageconverter. Set by the question at the first launch (**Yes** / **No**); until you answer, nothing goes online. UserDefaults key `updateCheckOnLaunch` (absent until answered). See [Updates](#updates) | off until answered |
| Same-folder suffix | Added by "Same folder" only when the output would have the same name as the original | `_new` |

Metadata and Rename (pipeline steps, saved with the pipeline; "Always last"):

| Option | What it does | Default |
|--------|--------------|---------|
| Metadata | Switches the Metadata step on | off |
| Remove all metadata | Strips all metadata except the **Keep** list (copyright, author, date taken, camera details, location; orientation and the color profile are always kept) | off |
| Remove location / camera / author / thumbnail / IPTC / XMP | Individual removals (see "Metadata step" below) | location on, others off |
| Set title / artist / copyright / description | Writes the text after the removal (an empty text removes the field; the © button inserts the sign) | off |
| Keywords | Tokens added to, or replacing, the file's keywords | none |
| Date taken | Keep, Set (date and time) or Shift (earlier/later by days, hours, minutes). A saved setting that can't be read (a hand-edited preset) falls back to Keep, and the editor and the batch report say "Saved date setting was invalid and was ignored" | Keep |
| Set file dates to date taken | The output file's creation and modification dates follow the date taken | off |
| Location | Keep, Remove, or Set latitude, longitude and optional altitude | Keep |
| More fields | Extra EXIF/IPTC/XMP fields from the allowlist | none |
| Rename | Switches the Rename step on | off |
| Pattern | Rename pattern, see the token table below | `{name}` |
| Find / Replace | Replaces text in the name after the pattern; plain text or a regular expression | empty |
| Prefix / Suffix | Text added before and after the finished name (after find and replace) | empty |
| Remove spaces | Deletes all spaces from the name | off |
| Special characters | Keep, Replace (each run of other characters becomes one `-`, `_`, `.` or nothing; runs at the ends are trimmed) or Remove everything except letters (any language), digits, `-`, `_` and `.` | Keep |
| Case | Keep, lowercase, UPPERCASE, camelCase, PascalCase, snake_case, kebab-case or Title Case | Keep |
| Counter starts at | First `{counter}` value, 0 to 999 999 999 | 1 |
| Step | Added to `{counter}` for each image, −999 999 to 999 999; 0 is read as 1; a negative step counts down and stops at 0 (later images keep 0, and names that come out the same get `_2`, `_3`, …); saved as `counterStep` | 1 |

While the Metadata step is on, the file's XMP (Lightroom/Photoshop fields such as usage terms) is carried over
too, cleaned with the same rules: removing everything, the location, camera details, the author or IPTC also
removes those fields from the XMP. With the step off, only EXIF, IPTC and GPS are copied, as before.

Adjust (pipeline step, saved with the pipeline). Every slider defaults to 0 (no change); the step is applied in
this fixed order whatever order the sliders are moved in:

| Option | What it does | Range |
|--------|--------------|-------|
| Exposure | Brightens or darkens the whole image (±2 stops) | −100 to +100 |
| Highlights | Negative recovers bright areas, positive lifts them | −100 to +100 |
| Shadows | Positive opens up dark areas, negative deepens them | −100 to +100 |
| Brilliance | Positive lifts shadows and softens highlights, negative does the opposite | −100 to +100 |
| Black point | Positive deepens the blacks, negative lifts them to grey | −100 to +100 |
| Contrast | Lower or higher contrast | −100 to +100 |
| Brightness | Shifts all tones darker or lighter | −100 to +100 |
| Saturation | −100 is black and white, +100 doubles the colour | −100 to +100 |
| Vibrance | Like saturation, but mostly affects muted colours | −100 to +100 |
| Warmth | Positive is warmer (more yellow), negative cooler (more blue) | −100 to +100 |
| Tint | Positive is more magenta, negative more green | −100 to +100 |
| Hue | Rotates every colour around the colour wheel | −180° to +180° |
| Noise reduction | Smooths fine grain | 0 to 100 |
| Definition | Local contrast (a wide, gentle unsharp mask) | 0 to 100 |
| Soft ↔ Sharp | 0 in the middle changes nothing; right sharpens fine detail, left softens with a blur that scales with the image (at −100 the radius is 0.6 % of the shorter side, so a thumbnail and a 50 MP photo look the same). Pipelines saved by earlier versions kept a 0–100 *Sharpness*, which loads as the same amount of sharpening | −100 to +100 |
| Presets | Applies a built-in look or a saved preset; **replaces every Adjust value** (the sliders stay editable). **Save current as…** saves the sliders as a preset; **Duplicate** copies any preset (built-in ones too) under a new name; **Rename** and **Delete** work on your own presets. Stored one JSON file each in `adjust-presets/` next to the watermark templates | – |

Built-in Adjust looks (values not listed are 0):

| Look | Values |
|------|--------|
| Vivid | contrast +10, saturation +20, vibrance +30 |
| Vivid Warm | contrast +10, saturation +5, vibrance +15, warmth +70, tint +10 |
| Vivid Cool | contrast +10, saturation +15, vibrance +30, warmth −30, tint −2 |
| Dramatic | highlights −30, shadows −15, contrast +30, black point +10, saturation −20, definition 25 |
| Dramatic Warm | highlights −30, shadows −15, contrast +30, black point +10, saturation −15, warmth +70, tint +10, definition 25 |
| Dramatic Cool | highlights −30, shadows −15, contrast +30, black point +10, saturation −10, warmth −35, definition 25 |
| Mono | contrast +10, saturation −100 |
| Silvertone | brilliance +20, highlights +20, contrast −10, black point −15, saturation −100, warmth −8 |
| Noir | highlights +15, shadows −25, contrast +45, black point +25, saturation −100, definition 20 |
| Fade | highlights −10, contrast −20, black point −35, saturation −20 |
| Film | highlights −15, shadows +10, contrast +10, black point −20, saturation −10, warmth +12, tint +5, soften 10 |
| Golden Hour | exposure +5, highlights −20, shadows +15, vibrance +10, warmth +100, tint +15 |
| Cool Breeze | exposure +5, contrast −5, brightness +5, vibrance +10, warmth −35, tint −4 |
| Matte | brilliance +10, highlights −25, shadows +10, contrast −15, black point −30, saturation −5 |
| Punch | contrast +25, black point +5, saturation +10, vibrance +40, sharpen +30, definition 30 |
| Soft Portrait | brilliance +15, highlights −15, shadows +15, contrast −10, vibrance −5, warmth +10, tint +5, soften 25 |

Color (pipeline step, saved with the pipeline; runs Profile, then Re-color, then Reduce colours):

| Option | What it does | Default |
|--------|--------------|---------|
| Profile | sRGB · Display P3 · Gray · Keep original (no conversion) | sRGB |
| Re-color | None · Tint · Duotone · Sepia · Replace colour · Hue shift | None |
| Tint colour | The colour Tint tones the image in (black → it → white by lightness) | #3D6EA8 |
| Shadows / Highlights | Duotone's colours for the darkest and lightest tones | #1F1A4F / #F2C16B |
| Strength | Tint, Duotone and Sepia: how much of the result is mixed in | 100 % |
| Replace / With | Replace colour: the colour to replace and its new colour | #1E5AC8 / #C81E2D |
| Shading | Replace colour: **Keep** (lightness and saturation stay relative to the picked colour) or **Exact colour** | Keep |
| Tolerance | Replace colour: how far a hue may differ and still change (100 % = every hue; hue only) | 25 % |
| Softness | Replace colour: how much of the tolerance fades out instead of a hard edge | 50 % |
| Hue | Hue shift: degrees around the colour wheel | 0° (−180° to 180°) |
| Reduce to a palette | Reduces the image to a palette of a few colours | off |
| Colours | How many colours the palette has | 16 (2 to 256) |
| Dithering | Floyd–Steinberg error diffusion, so gradients stay smooth with few colours | on |

Saved files keep the old form (`{"colorProfile": {"_0": "sRGB"}}`) while Re-color and Reduce colours are untouched,
so older versions read them; older files load as a profile-only Color step.

Watermark (pipeline step, saved with the pipeline):

| Option | What it does | Default |
|--------|--------------|---------|
| Content | Text or Image | Text (a new step starts with `© ` and your full name) |
| Templates | Apply a built-in or saved watermark, save the current one as a template, delete a saved one | – |
| Text | The text to draw, on one line; may contain tokens (see below). Control and invisible characters are removed and it is cut to 200 characters | `©` |
| Insert | Adds a token at the end of the text; the line under the field shows the text for the selected image | – |
| Font | Helvetica Bold, Helvetica, Avenir Next Demi Bold, Georgia Bold, Menlo Bold or System bold | Helvetica-Bold |
| Color | Text colour (with transparency) | white |
| Shadow | Text or image: a drop shadow down and to the right, with colour, Blur (0 to 50 %) and Offset (0 to 50 %), both relative to the mark's height | off (when on: black at 60 %, blur 10 %, offset 6 %) |
| Outline | Text only: a stroke around the letters, under the fill, with colour and Width (0 to 20 % of the line height) | off (when on: black, 6 %) |
| Image | A logo or picture: any format the app reads (PNG, JPEG, HEIC, TIFF, …) or SVG (see below) | none |
| Layout | Single (one mark at the position) or Tiled (repeated over the whole image) | Single |
| Spacing | Tiled only: gap between marks, percent of the (rotated) mark's size (0 to 400 %) | 100 % |
| Stagger rows | Tiled only: every other row is shifted by half a step | on |
| Position | One of nine anchor points (not used when tiled) | bottom right |
| Size | Percent of the shorter side of the photo (1 to 100 %) | 4 % for text, 20 % for an image |
| Opacity | 0 to 100 % | 65 % |
| Margin | Distance from the edges, percent of the shorter side (0 to 25 %); not used when tiled | 3 % |
| Rotation | −180° to 180°, clockwise, about the mark's centre (buttons for 0°, −45°, 45° and 90°) | 0° |

Built-in watermark templates: **© corner** (`© {year} {artist}`, bottom right, 4 %), **Tiled diagonal**
(`© {artist}`, tiled at −30°, 15 % opacity) and **Filename + date** (`{filename} · {date}` with a shadow, bottom
left). Saved templates are JSON files in `~/Library/Application Support/imageconverter/watermark-templates/`;
an image template stores the image's path.

Watermark text tokens (unknown tokens are drawn as typed):

| Token | Becomes |
|-------|---------|
| `{filename}` | The original's name without its extension |
| `{filename.ext}` | The original's name with its extension |
| `{date}` | The date taken (from the photo's EXIF, else the file's creation date) as `2026-11-14`; a Set or Shift in the Metadata step is what it shows, and it is empty when the Metadata step removes everything without keeping the date |
| `{date:FORMAT}` | The same date in your own format, e.g. `{date:d MMM yyyy}` (Unicode date patterns) |
| `{year}` | The year of that date |
| `{copyright}` | The copyright: from the Metadata step when it sets one, else the file's own; empty when the Metadata step removes it |
| `{artist}` | The author, the same way (empty when the Metadata step removes the author) |

SVG watermarks: an SVG logo is checked and rewritten before it is drawn, and nothing is ever downloaded.
It can be at most 1 MB and must be plain SVG in UTF-8: shapes, paths, gradients, clip paths, masks, patterns and
text, linked only to parts of the same file. The standard SVG doctype and simple style sheets (as Adobe Illustrator
exports them: rules like `.st0{fill:#E30613;}` for classes, ids or element names, setting colours, strokes, fonts
and opacity, including `rgb()` and `hsl()` colours) are accepted, up to 2 000 selectors. Style rules are applied in a
simplified way: a later rule wins over an earlier one whatever its selector, and a colour or other setting written
directly on a shape wins over the style sheet (browsers let the style sheet win), so a file that mixes both can look
different here. Anything else is refused with the reason, shown
under **Choose image…** and for each file in the batch:
- "This SVG uses embedded images or links to other files, which aren't allowed." (embedded pictures, `data:` URLs,
  links to other files or websites, `@import`)
- "This SVG uses features that aren't supported (scripts, animation or advanced styling)." (scripts, animation,
  entities, CSS beyond simple rules, references that loop or expand to more than 10 000 shapes)
- "This SVG is too large (over 1 MB)." and "This file isn't a valid SVG."

When an SVG is refused, export the logo again as plain SVG (or as a PNG with a transparent background).

Jobs (Window ▸ Jobs, ⌘J; see [Process a folder automatically](#process-a-folder-automatically)):

| Setting | What it is | Default |
|---------|------------|---------|
| Jobs folder | `~/Library/Application Support/imageconverter/jobs/`, one `<UUID>.json` per job plus `<UUID>.ledger.json` (the files it processed) | created on first save |
| Pipeline | The job's own copy, or a preset whose current pipeline is used at run time | copy of the main window's pipeline (a link when an unmodified preset is selected) |
| Input folders | Up to 64 folders; **Include subfolders** watches inside them too | none, subfolders off |
| Save to | Same choices as the Output row (new folder, same folder with a suffix, overwrite) | the main window's Save to |
| Start | Manually · When files arrive (watch) · On a schedule every N minutes or hours (5 min … 30 days) | When files arrive |
| Report | None · CSV · JSON · Text · HTML, written next to the outputs after each run that processed files | CSV |
| Enabled | Off: never starts by itself (Run Now still works) | on |
| Pause all jobs | Bottom of the Jobs window or the menu bar; UserDefaults key `jobsPaused` | off |
| Keep running in the menu bar when the window is closed | Shows the menu bar item and hides the Dock icon once the last window closes; key `keepInMenuBar` | off |

Performance:

| Setting | What it is | Default |
|---------|------------|---------|
| Low-memory mode | At most two images at a time and a quarter of the memory budget; the preview pauses during a run. View ▸ Low-Memory Mode or the switch in the Performance panel; takes effect from the next image of a running batch. UserDefaults key `lowMemoryMode` | off |
| Performance panel | Shown or hidden with its disclosure arrow (not saved) | hidden |
| Run journal | `~/Library/Application Support/imageconverter/journal.json` while a batch runs; deleted when it finishes or is cancelled | — |

Presets and preview:

| Setting | What it is | Default |
|---------|------------|---------|
| Presets folder | `~/Library/Application Support/imageconverter/presets/`, one `<UUID>.json` file per preset | created on first save |
| Web export (built-in) | Resize fit 2048 × 2048, color sRGB, metadata strip location, JPEG 82 % | n/a |
| Instagram 4:5 (built-in) | Resize exact 1080 × 1350 fill & crop, sRGB, metadata strip location, JPEG 85 % | n/a |
| Archive TIFF (built-in) | No image steps, metadata off, TIFF LZW | n/a |
| Show preview | View → Hide Preview / Show Preview (⌥⌘P); UserDefaults key `previewCollapsed` | shown |
| Pipeline collapsed | The handle on the pipeline's edge or View → Collapse Pipeline (⌥⌘L); key `pipelineCollapsed` | expanded |
| Output collapsed | Click the handle above the Output panel or View → Collapse Output (⌥⌘U); collapsed it shows one line (format · quality · where files go), and clicking that line opens it again; key `outputCollapsed` | expanded |
| Output 1 card open | Click the **Output 1** card's title or chevron; closed it shows one line (format · quality · Save to); key `mainOutputExpanded` | open |
| Output height | Drag the handle above the Output panel (or focus it and press ↑ / ↓) between its one-line height and its full content; a shorter panel scrolls, and the steps above give way; key `outputHeight` | full content |
| Compare mode | The Compare control in the preview header or View → Side by side / Split / Difference / Single (⌘1…⌘4); key `compareMode`. The first launch of version 1.4 switches it to Split once (also when you chose another mode before; key `compareModeDefaultSplitApplied`); a mode you choose after that is kept | Split |
| Split position | Where the split divider sits (2…98 % of the width); key `compareSplitPosition` | 50 % |
| Batch view | Filmstrip, Grid or List under the preview; key `batchBrowserMode` | Filmstrip |
| Metadata panel | The panel right of the preview: the sidebar button in the preview header, View → Show Metadata / Hide Metadata (⌥⌘I) or a privacy link; it shows with the preview (opening it opens a hidden preview); key `inspectorOpen` | closed |
| Histogram | The chart button in the preview header or View → Show Histogram (⌥⌘G); key `showHistogram` | off |
| Histogram source | Original or Result above the histogram; key `histogramSource` | Result |
| Clipping overlay | View → Show Clipping (⌥⌘J) or a click on the Highlights / Shadows figure; key `showClipping` | off |
| Metadata panel width | Drag the panel's left edge (or focus its handle and press ← / →), 260–560 pt; the preview gives way; key `inspectorWidth` | 300 pt |
| Window height | The window's height when you resize it by hand (the window also grows and shrinks with the pipeline and the preview); key `expandedWindowHeight` | fits the content |
| Grid / list height | Drag the bar above the grid or list (90…420 pt); key `batchBrowserHeight` | 180 pt |

In *Overwrite originals* mode, a rename that only changes letter case keeps the original name.

CMYK and indexed-colour sources are converted to sRGB by pixel steps (colour-managed, so they
look the same). Gray images stay gray (with or without transparency), and wide-colour (Display P3)
images keep their colour space.

Choosing **Overwrite originals** shows a warning once, when you select it, and never during runs.
In this mode, when the format or name changes (for example HEIC → JPEG, or a Rename pattern), the new
file is written into the original's folder and only then is the original **moved to the Trash**. No other
file is ever replaced: a new name that is taken by another file, by another image of the batch or by
another image's new name gets `_2`, `_3`, … In "New folder" mode every result goes straight into the
chosen folder (the subfolders of a dropped folder aren't recreated), unless a condition's "Save into
subfolder" action picks one.

The packaged app (built by `scripts/release.sh`) runs in the App Sandbox, so it can only touch files
and folders you drop or pick. When you drop loose files and write next to them, it asks once per
folder for access and remembers your answer (see [Folder access](#folder-access)). `swift run` runs
unsandboxed.

## How to

### Save a preset

1. Build the pipeline, then press **⌘S** (or Save in the preset bar). On a built-in or a one-off
   pipeline this opens "Save as": type a name (1 to 80 characters, unique) and confirm.
2. Pick a preset in the preset bar to load it. If you have unsaved changes, you are asked
   "Discard changes to <name>?" first. Reset returns to the saved version; rename and delete are in
   the preset bar. Built-ins can't be changed or deleted.

### Preview before running

1. Add images; the preview pane on the right shows the first one before and after the pipeline,
   with an Original | Result table underneath (name, folder, `W × H`, file size; the result size is estimated and shows "Estimating…" while it is computed).
2. Click a thumbnail in the filmstrip, or focus it and press ← / →, to look at another image (it
   renders at once, with no wait). The
   picker above it switches to a **Grid** (← → ↑ ↓ move the selection; drag the bar on top, or focus it
   and press ↑ / ↓, to make the area taller or lower) or a **List** with each file's name, dimensions,
   file size, the estimated output size (for the selected image, once it is known) and, after a run,
   whether it was written, skipped or failed.
3. Edit a step: the preview updates 300 ms after your last change, and shows a spinner meanwhile.
   When every step looks the same on a smaller copy (Adjust without Sharpen, Noise reduction, Shadows or negative Highlights, Color
   without Reduce colours, 90° turns and flips, Resize by percentage, edge or fit), a quick preview
   made from a display-size copy shows at once, also while you drag a slider, with "Refining…" in the
   header; the full-size result replaces it 300 ms after the last change and is exactly what the batch
   writes. Crop, Canvas, Perspective, Trim, Watermark, Redact, conditions and exact-size resizes always
   wait for the full-size result. If an image can't
   be rendered, the reason is shown instead of the "after" image. The preview shows the name for
   that image alone; numbers like `_2` that avoid clashes within a batch appear only when you run it.
4. Hide the preview with the handle on its edge or ⌥⌘P (View menu); the window shrinks to the sidebar. While a batch runs, the progress bar and Cancel sit above the table.
5. Zoom in to compare quality: pinch on either image (both zoom around the pinch point and always
   show the same region), pan with two fingers or by dragging, double-click to switch between fit and
   100 % (one image pixel per screen pixel) at that point. View › Zoom In (⌘+ or ⌘=), Zoom Out (⌘−),
   Zoom to Fit (⌘0) and Actual Size (⌥⌘0) do the same from the keyboard. Zoom goes up to 800 %; the
   level shows next to the "Preview" title. Once the size estimate is ready, the zoomed view shows the
   full-size original and the really encoded result (above 100 % without smoothing), so JPEG blocks
   and other artifacts are visible. Selecting another image resets to fit; changing settings keeps
   the zoomed region. Both sides show the same region when the pipeline has no Crop, Rotate / flip
   or Canvas step (resize and format changes are fine); with those steps the two sides are zoomed to
   the same relative position, which is not yet the same part of the photo.
6. Choose how to compare with the **Compare** control in the preview header (or View ⌘1…⌘4):
   - **Side by side**: Before and After next to each other (stacked when the pane is under 560 pt wide).
   - **Split**: one image, Before left of a divider and After right of it. Drag the divider (or focus
     the image and press ← / →); its position is remembered. Zoom and pan work as usual.
   - **Difference**: the difference between the original and the really encoded result, amplified
     four times on black, with PSNR, mean and maximum error underneath. At fit it is computed on the
     whole image scaled down to at most 2048 px ("scaled down"); zoomed in, on the visible region only
     ("visible region"), at full resolution up to that size, again after each pan or zoom. It needs the
     size estimate and the same pixel size on both sides; otherwise it says "Not available: the size changes".
   - **Single**: After as large as possible. Hold Space **with the pointer over the image** (elsewhere
     Space keeps pressing the focused button), press B (not while typing or in the list), or click
     **Show Before** to see the original; the label says which one is shown.
   Transparent areas show a light or dark checkerboard (8 pt squares) in every mode and in the
   thumbnails.
7. For JPEG, HEIC, JPEG 2000 and AVIF, **Compare quality…** opens four tiles with the selected image
   encoded at 40, 60, 80 and 95 %, each with its file size and the change from the original. They
   show the region the preview shows (cropped again after a pan or zoom, without encoding again; only
   that crop and the encoded files are kept). Images over 100 megapixels show "Too large to compare
   here". Click a tile to use that quality (Target size and
   Smart switch to Quality; Maximum size keeps its limit). The tiles are rendered in the background
   and start again when you select another image or change the pipeline.
8. **Histogram and clipping**: the chart button in the preview header (or View ▸ Show Histogram, ⌥⌘G)
   shows a histogram in the preview's bottom-left corner: red, green and blue as translucent areas and
   luminance (Rec. 709) as a line, scaled so one tall spike doesn't flatten the rest. Choose **Original**
   or **Result** above it (remembered). It is measured on the preview image (at most 1024 px on the
   long side), not on the full-size file, and so is the clipping overlay below (it is coarse when you zoom
   in far); fully and nearly transparent pixels (alpha below 8 of 255) don't count. Under it, **Highlights**
   is the share of pixels with any channel at 255 (bright HDR values count too) and **Shadows** the
   share with all three at 0; above 0.1 % the figure turns red. Click either figure, or choose
   View ▸ Show Clipping (⌥⌘J), to mark the clipped pixels on the result: highlights red, shadows blue,
   in side by side, split and single mode (not in Difference), zoomed and panned with the image.
   Clipping is measured in sRGB, so wide-gamut (Display P3) colours beyond sRGB show as clipped.
   Both are off by default and remembered.

### Build a pipeline

1. In the sidebar, press **+ Add step** and pick Resize, Crop, Rotate / flip, Perspective, Trim, Canvas / padding,
   Color, Adjust, Watermark or **If … then … else** (see below). The step is added at the end and opens so you can set it.
2. Open or close a step by clicking its row; its settings (size, anchor, colour, profile, ...) are
   inside. The muted line under the name summarises them. The header shows how many steps are on.
3. Reorder by dragging the handle, or with the keyboard: the right-click menu has
   **Move Up**, **Move Down** and **Remove**.
4. Switch a step off with its toggle to skip it without losing its settings; it is dimmed.
5. Steps run top to bottom on every image. The **Output** panel is always last: under its heading every output is a
   card, starting with **Output 1** (format, quality and where files go; its line under the title reads
   "JPEG · 82 % · Converted" when it is closed), then any extra outputs as **Output 2**, **Output 3**, …
   Click a card's title or chevron (or focus the chevron and press Space) to open or close it. The handle on the pipeline's bottom edge (or ⌥⌘L) hides the whole list.
6. The handle above **Output** collapses it to one line ("JPEG · 82 % · Converted") with a click, or ⌥⌘U.
   Drag it up or down to give Output any height between that line and its full content (it scrolls when
   shorter; within 20 pt of the line it collapses). While you drag, the window keeps its height and the steps
   above give way; when you let go, a window left with empty room above Output fits its content again (or
   returns to the height you gave it). With the handle focused, ↑ and ↓ (or VoiceOver's adjust actions) do the
   same step by step; VoiceOver reads the height as "180 points of 320" or "Collapsed".

Your pipeline is kept between launches.

### Convert a batch

1. Drop images or folders onto the window (or onto the app's Dock icon, or use Finder's **Open With ▸
   imageconverter**), or press **Add…** (⌘O). Folders are searched
   recursively. File types macOS can't read (for example SVG or PDF) are ignored when you add
   them; broken files of a readable type are skipped during the run and listed at the end.
2. Under **Output** (the last panel of the pipeline), in the **Output 1** card, pick a format (JPEG, PNG, HEIC, TIFF, plus GIF, BMP, JPEG 2000 and AVIF where your
   Mac can write them). JPEG, HEIC, JPEG 2000 and AVIF have a **Compression** choice: *Quality* (the slider, 0–100 %),
   *Target size* (the highest quality that fits a size you type, in KB or MB, 1 KB = 1000 bytes), *Maximum size* (the slider's quality, lowered
   only as far as needed; files that can't fit are skipped) or *Smart* (the lowest quality that still looks the same, up to 95 %). JPEG has a
   *Progressive* toggle, PNG an *Optimise PNG* toggle (smaller, slower), TIFF a compression choice.
3. The **ⓘ** right of the format picker shows the size estimate for the selected image ("2.1 MB → about 1.1 MB"), with the chosen quality ("at 74 %") when a size
   or Smart mode searched for one, or why a maximum size can't be met; with extra outputs, every output's size. Use **Save to** to pick *Overwrite original
   files* (originals that are renamed or change format go to the Trash after the new file is saved), *Same folder as original* (the suffix, default `_new`, is added only if the output would have the same name as the original; or the Rename pattern applies) or *New folder*.
4. Press **Run on N images** (⌘R). In *New folder* mode with no folder chosen yet, you are asked to
   pick one first. Cancel with ⌘. at any time; files already finished stay, and no half-written
   files are left.
5. When it ends, a notice shows the result. Files that could not be converted are listed in the
   sidebar (name and reason) until the next run.

### Write several outputs per image

One run can write more than one file for every image, for example the full-size JPEG plus a thumbnail and a
web-sized HEIC:

1. Set up the pipeline and the **Output 1** card as usual.
2. Press **+** at the top right of the Output panel (VoiceOver: "Add output"). A new output card appears under the
   **Output 1** card, named *Output 2* with Output 1's format and compression, the same size and the suffix `_out2`.
   It has Output 1's format controls plus a few of its own: name, format, compression (quality, target or maximum size, Smart),
   Progressive / Optimise PNG, a size (*Same as Output 1*, longest edge, max width or height, percentage), the
   name suffix and its own **Save to**:
   - *Beside Output 1* (the default): into Output 1's folder (in overwrite mode, the original's
     folder), with an optional subfolder under it.
   - *Same folder as original*: next to each original, as a new file.
   - *Subfolder next to original*: a folder inside each original's folder (rename tokens allowed, `thumbs/{date:yyyy}`).
   - *New folder*: a folder of its own (**Choose folder…**), with an optional subfolder under it.
   There is no *Overwrite* here: an extra output never replaces an original. *Same folder as original* doesn't use a
   subfolder (one you typed before is kept for switching back, and the panel says it isn't used). Click the chevron or the title to fold
   a panel, the bin to remove it; add more with **+** (up to 8).
3. The **ⓘ** right of the main format picker shows the size estimate for the selected image when you point at it
   (click it, or press Space when it has keyboard focus, to keep the box open): one line per output, for example
   "Output 1 JPEG 2.1 MB → about 1.1 MB (−48 %)", "Thumbnail JPEG about 48 KB (−98 %)", with any notes. In the preview
   table the Result name has a "+2 outputs" chip; hover it to see each file's name (an output in another folder
   shows that folder's name).
4. Run as usual. Every image is loaded and processed once; each extra output is then resized (if it says so) and
   encoded with its own settings, as `<name><suffix>.<ext>` where its Save to says (in its subfolder, if set). The
   Rename step's name is the base name for all of them.

Rules worth knowing:

- Extra outputs are always new files, whatever their Save to. Beside Output 1 in *Same folder* and
  *Overwrite* modes they go into the original's folder; they never replace or trash anything, and a name that is taken (by any file, another image's original or
  another output) gets `_2`, `_3`, … In overwrite mode only Output 1 replaces the original (once); when it
  has a new name or format, the original goes to the Trash after the extra outputs are saved. An extra output's
  subfolder is used in every mode, overwrite included (under the original's folder there), unlike a condition's
  *Save into subfolder*, which overwrite mode ignores.
- An extra output's subfolder may use rename tokens, but they describe Output 1: `thumbs/{width}` gets the
  Output 1's width and `{format}` its format.
- If Output 1 fails, no extra output is written for that image. If an extra output fails (it can't be
  encoded or saved, or no free name is left), the image and its other outputs are still written, and the run says
  so: the report has a failed row for it under its image ("Extra output “Thumbnail” failed: …"), the end-of-run
  notice and the *When finished* notification add "· 2 extra outputs failed" (and the notice turns red), the error
  log gets a line per failed output, the history and exported reports count them, and the command line exits 1.
- Conditions: *Set output* changes only Output 1; the action **Skip extra outputs** (Output & files) writes
  only Output 1 for the images that match. An image copied unchanged (*Copy original unchanged*) gets no
  extra outputs. *Apply a saved preset* takes the preset's steps, output, metadata and rename, but not its extra
  outputs: the extra outputs are always the pipeline's own.
- A metadata-only extra output in the image's own format (no resize, Quality compression) is copied losslessly,
  like Output 1.
- Reports list each extra output as its own row under its image (the CSV's `output` column names it); counts such
  as "24 converted" are images, while Reveal in Finder includes every file written. The "saved" figure compares the
  main outputs with their originals; the report's output total includes every file. Jobs record every output, so
  none of them is processed again as a new input.
- A saved pipeline, preset or job with an extra output that can't be read or run (settings this version doesn't
  know, no suffix, a repeated suffix, more than 8) loads without it and says so: a notice when the app starts or
  the preset is chosen, the job's status line and error log on its next run that converts files, a warning on the
  command line.

### Metadata step

The Metadata editor has five collapsible groups and a **Templates** menu:

<img src="docs/metadata-editor.png" alt="Metadata editor with all groups open" width="400">

- **Remove**: all metadata (with a **Keep** checklist: copyright, author, date taken, camera details,
  location; orientation is always applied to the pixels (or kept as the EXIF flag in a lossless metadata-only
  copy, see below) and the color profile is never stripped, so those two
  are shown ticked and locked), or individually location (GPS), camera details, author, the embedded thumbnail,
  IPTC and XMP.
- **Describe**: title, artist, copyright, description and keywords. Keywords are tokens (Return or a comma
  adds one); **Add** merges them with the file's own, **Replace** replaces them (removing the last token in Replace mode clears them; switching mode keeps the tokens).
  On macOS 27 and later: **Generate alt text on this Mac** and **Also use it as the description**, see
  [Write alt text on this Mac](#write-alt-text-on-this-mac).
- **Date**: keep the date taken, **Set** it, or **Shift** it earlier or later by days, hours and minutes
  (files without a date keep none). **Set file dates to date taken** also changes the file's own dates.
- **Location**: keep, remove, or set latitude (-90 to 90), longitude (-180 to 180) and an optional altitude in
  metres; wrong or missing values show a message and, until the fields are valid, the location is removed (never kept).
- **More fields**: rows of namespace (EXIF, IPTC, XMP), field and value. Only fields on a fixed **allowlist**
  can be chosen (EXIF: ImageDescription, Artist, Copyright, Software, Make, Model, LensModel, UserComment,
  BodySerialNumber; IPTC: ObjectName, Headline, Byline, BylineTitle, Credit, Source, CopyrightNotice,
  CaptionAbstract, City, SubLocation, ProvinceState, CountryName, CountryCode, Writer, SpecialInstructions,
  OriginalTransmissionReference; XMP: dc, photoshop, xmpRights and Iptc4xmpCore fields). Anything else in a
  saved pipeline or template is dropped when it loads. A row with an empty value is ignored (to clear a field, use the removal options or a text field).
- **Templates**: *Apply* adds a template's settings on top of the current ones (removals only ever turn on,
  fields it sets replace yours, custom fields merge), *Save as template...* stores the current settings under a
  name, *Delete* removes a saved one. Three built-ins: Privacy, Web (keep copyright) and Remove everything.
  Templates are files in `~/Library/Application Support/imageconverter/metadata-templates/`.

**Metadata-only edits are lossless for JPEG and HEIC.** When an image's pipeline changes nothing but metadata
(the Metadata step is on, no image step is enabled after conditions are applied, the output format is the
file's own format, and the compression mode is plain *Quality*), the image data is copied as it is with the new
metadata instead of being decoded and re-encoded: a JPEG's compressed data stays byte for byte the same, and the
file barely changes size. The quality slider and progressive JPEG aren't used then. The EXIF
orientation flag is kept instead of turning the pixels upright (viewers show the photo the same way). The report
says "Metadata only, pixels untouched". Like every other output, the copy carries no embedded thumbnail. A JPEG
copy keeps only the parts a photo needs (the JFIF header without its thumbnail, EXIF without its thumbnail, XMP, the colour profile, Adobe colour
information, IPTC as the re-encode would write it, and the image data); Photoshop previews and other Photoshop
resources, comments, other vendor blocks and anything after the image end are dropped, and a JPEG whose
structure can't be read is re-encoded ("Lossless edit couldn't remove JPEG segments; re-encoded"). A HEIC with
an embedded thumbnail, more than one image or depth, matte or gain-map data is re-encoded. The written file is
read back and compared with what a re-encode would hold, values included; if anything the options remove is
still there (or a field that should be set or kept is missing or different), the image is re-encoded as before,
with the note "Lossless edit couldn't remove …; re-encoded" (or "couldn't write …"). PNG, TIFF, AVIF and other
formats are always re-encoded ("Re-encoded: lossless metadata edit isn't available for this format"; PNG and
TIFF re-encodes are lossless anyway): ImageIO keeps a PNG's EXIF chunk and a TIFF's own tags whatever metadata
the copy is given. Photoshop (PSD) files can't be written, so they are always converted. Target size, maximum size and Smart compression always
re-encode, since they ask for a smaller file. The same rule covers *Copy original unchanged* when the Metadata
step's removals force a conversion, the Privacy panel's **Remove these**, jobs and the command line, and the
size estimate shows the lossless file's real size. The quality comparison shows no ladder for such images.

Limits of ImageIO: the XMP packet can only be left out completely for JPEG and TIFF; PNG, HEIC and GIF keep
EXIF and IPTC inside XMP, so "Remove XMP" removes only the XMP-only fields there. Setting a title replaces
all of the file's language variants of it (only the one you typed remains).

### Strip location before sharing

1. In the pipeline, under **Always last**, open **Metadata** and switch it on.
2. In **Remove**, leave **Remove location (GPS)** on. Add **Remove camera details** to drop the make, model, lens
   and serial numbers too, or **Remove all metadata** to strip everything.
3. Optionally open **Describe** and tick **Set artist**, **Set copyright** or **Set description** and type the text; it is
   written after the removal, so it survives. Untick to leave a field as it is. A ticked field with empty text removes that field.
4. Run the batch. The removed information is not in the output files. The color profile is always
   kept, so the images look the same.

### Change one image's metadata

The **metadata panel** right of the preview shows the selected image's metadata and lets you change it for that
image's outputs. It is closed by default; open it with the sidebar button at the top right of the preview, View ▸
Show Metadata (⌥⌘I) or a link in the privacy panel. The window widens by the panel's width (a hidden preview opens
with it); drag its left edge to make it wider or narrower.

1. Select an image. The panel lists its metadata in groups: **File**, **Camera (EXIF)**, **Location (GPS)**,
   **Description (IPTC/XMP)**, **Rights**, **Technical (TIFF/colour)** and **Other**. Type in **Search metadata** to
   filter by name, value or field. Values are read from the file's header only (no pixels are decoded) and shown as
   plain text: invisible and right-to-left control characters appear as `<U+202E>`-style codes, and long values are
   cut with **Show all**.
2. **Edit** (pencil) a field the app can write: title, description, keywords, creator, copyright, date taken, GPS
   position, rating (XMP `xmp:Rating`, −1 for rejected to 5 stars), and the Metadata step's allowlisted EXIF, IPTC
   and XMP fields (see [Metadata step](#metadata-step) ▸ More fields). Type the new value and press **Apply to
   Outputs**. A field is written everywhere the Metadata step would write it (for example a title to IPTC, XMP and PNG).
3. **Remove** (minus) any field except the structural ones (pixel size, orientation, colour model and the like).
   Fields the app can't write (a lens serial number, an edit history) can only be removed.
4. **Add Field** adds a field the image doesn't have yet.
5. Changed rows say **Edited**, **Removed** or **Added**; the arrow reverts one field, **Revert All** the whole image.
   Edited images have a pencil badge in the filmstrip, grid and list.

The panel's header says it: *Changes apply to this image's outputs. The original isn't changed.* With **Save to:
Overwrite originals**, the output replaces the original, so the changes do end up in the original file; the panel
then says so in amber instead of "The original isn't changed": *Overwrite originals is on: these changes end up in
the original file when the batch runs.*
The changes are
applied after the Metadata step, for the image's main output and its extra outputs, in the preview's size estimate
and Privacy row, and in the run (also for a metadata-only lossless copy, which checks them, and for *Copy original
unchanged*, which is then converted with the note "Converted instead of copied to apply this image's metadata
changes"). **Precedence:** a field you set here is written even when the Metadata step removes it; a field you
remove here is left out even when the step keeps or sets it; everything else the step removes stays removed (its
privacy floor). With the Metadata step off, the image's metadata is written as it is, with your changes. XMP-only
fields and the rating can't be written when the step removes XMP.

Changes live with the batch for this session only: they go when the image is removed or the list is cleared, aren't
saved in presets, and aren't used by jobs, the command line, Finder services, scripts and links. A run resumed after
the app quit (or crashed) keeps them: they are saved with the interrupted batch's journal and used for its remaining
images. Nothing can be edited while a batch runs. Bidirectional control characters are left out of what you type, and
a privacy link opens the row once (choosing another image afterwards doesn't jump back).

### Write alt text on this Mac

Alt text is a short description of an image for people who use screen readers. imageconverter can ask Apple's
on-device language model to write one sentence per image and store it in the file.

**Needs** macOS 27 or later, a Mac that supports Apple Intelligence, Apple Intelligence turned on in System
Settings, and its model ready (macOS downloads it itself after you turn Apple Intelligence on; imageconverter never
starts that download). Below macOS 27 the option isn't shown. On macOS 27 without a ready model it is shown
switched off with the reason, for example "Not available: Apple Intelligence is turned off in System Settings."

1. Open **Metadata** (under **Always last**), switch it on and open **Describe**.
2. Tick **Generate alt text on this Mac**. Tick **Also use it as the description** to write the same sentence as
   the description too.
3. Select an image: the preview's table gets an **Alt text** row, "Generating…" and then the sentence the batch
   would write (or why there is none; with **Remove XMP** on and no description it doesn't ask the model, like the
   batch). It is cached per file version and image steps, so changing the output or
   other metadata settings doesn't ask again.
4. Run the batch. Read the sentences before you publish them: the model can get details wrong.

How it works:

- The model sees the image as the pipeline made it (after Crop, Rotate, Redact, Resize, Watermark and the other
  image steps, so redacted faces and text stay hidden from it), as an sRGB copy at most 1024 px on the long side.
  A metadata-only run (lossless JPEG/HEIC copy) shows it a 1024 px thumbnail of the original.
- The prompt is fixed and in English: one sentence, at most 250 characters, describing what is visible, not
  starting with "image of" or "picture of", and no guesses about who people are. Text in the image is mentioned
  (a sign, a document, a screen) but not copied: the prompt asks for no names, numbers, addresses or licence plates.
  The model can still slip; add a [Redact step](#hide-faces-and-text) to keep text and faces from it entirely.
- The answer is treated as untrusted text: control and formatting characters (bidirectional overrides,
  zero-width spaces) are removed (emoji joined with a zero-width joiner stay whole), line breaks and runs of spaces become one space, wrapping quotes and an
  "Image of …" opening are dropped, and it is cut to 250 characters at a word boundary.
- It is written to XMP `Iptc4xmpCore:AltTextAccessibility` (IPTC "Alt Text (Accessibility)", a language
  alternative with an `x-default` entry), after the removals, so **Remove all metadata** and **Remove IPTC** keep it.
  With **Also use it as the description** it is also the EXIF/TIFF image description, IPTC Caption and XMP
  `dc:description`. The metadata-only lossless copy writes and verifies it like any other field.
- **Remove XMP** leaves no place for alt text: the image then gets the note "Alt text not generated: Remove XMP is
  on, and alt text is stored in XMP" (unless it is also the description, which EXIF and IPTC hold).
- The model describes one image at a time across the whole app (the main window's batch, jobs, services, scripts
  and the preview). Images take turns in the order they arrive; the preview goes ahead of waiting batch images. Each
  image gets 30 seconds from its turn; waiting for the turn doesn't count. An image that timed out gets the note
  "no answer within 30 seconds" and its late answer is ignored, but the next image waits until the model has really
  finished with it, so no more than one request is ever running.
- If the model doesn't answer three images in a row, or is still busy a minute after a request that timed out, it
  counts as not responding: the remaining images in every run (and the preview) get "Alt text not generated: the
  on-device model stopped responding" at once, without waiting, until you quit and reopen imageconverter.
- Across all batches running at once, at most half the Mac's cores work on images that will ask the model; images
  that don't (no alt text asked for, Remove XMP with nowhere to store it, the model unavailable or not responding)
  take no part in that limit. While another batch holds all of those workers, an image that asks the model waits for
  one, and while it waits it keeps its place in its own batch's memory budget, so other images in that batch can
  start a little later.
- Every image that got alt text has the report note "Alt text generated on this Mac" (it is machine-written:
  check it). When there is no text (model not ready, an error, a refusal, no answer in time, an empty answer) the
  image is still written, without alt text, with a note such as "Alt text not generated: no answer within 30
  seconds". A copy of imageconverter built without the macOS 27 SDK says "this build of imageconverter can't
  generate alt text" on macOS 27.
- The size estimate and the quality comparison don't ask the model (one sentence of XMP doesn't change the size
  noticeably). Jobs, the command line, services, scripts and links write alt text the same way, with the same notes.

| Setting | Default | What it does |
|---|---|---|
| Generate alt text on this Mac | off | One sentence per image from Apple's on-device model, written as IPTC alt text in XMP |
| Also use it as the description | off | Also writes it as the description (EXIF, IPTC, XMP); when a sentence was generated it replaces **Set description** |

Saved in pipelines, presets and jobs as `"generateAltText": true` and `"altTextAsDescription": true` in the
metadata settings (left out when off; older files load with both off).

### Rename by date and camera

1. Open **Rename** (under **Always last**) and switch it on.
2. Type a pattern, for example `{date:yyyy-MM-dd}_{camera}_{counter:000}`, or build it with
   **Insert**, which appends at the end. Insert groups the tokens: File (name, extensions, folder, preset),
   Date taken (in several formats), File dates (modified, created), Camera, Image (size, megapixels,
   orientation, what the image shows) and Counter and unique (padded counters, random text, UUID).
3. The line under the pattern shows an example from the first image in the batch (or a sample
   photo when the batch is empty), such as `Example: 2026-11-13_iPhone 15 Pro_001.jpg`. An
   unknown token like `{foo}` is flagged with a warning and kept as written (`:` still becomes `-`).
   A token with no value for an image (no camera, no lens) is left out with one separator next to it:
   `{date}_{camera}{lens}_{counter:00}` gives `2026-11-13_07`, `{camera}_{name}` gives `IMG_0001` and
   `IMG{camera}_{counter}` gives `IMG_7`.
4. Set **Counter starts at** if numbering should not begin at 1, and **Step** to count in steps other than 1
   (10, 20, 30 … with start 10 and step 10). The counter follows input order; images a condition skips take no
   number. A negative step counts down and stops at 0.
5. In *Same folder* mode the pattern replaces the suffix (the summary says "Same folder,
   renamed"). Names that come out identical get `_2`, `_3`, …
6. **Insert** also holds three quick patterns that replace the whole pattern: *Date + counter*
   (`{date:yyyy-MM-dd}_{counter:000}`), *Camera + date* (`{camera}_{datetime}`) and *Name + size*
   (`{name}_{width}x{height}`).
7. Optionally fill **Find** and **Replace** to change text in the resulting name; tick the regular
   expression option for patterns.
   With *Overwrite original files* the renamed result is saved in the original's folder and the original goes to
   the Trash once it is saved (an unchanged name and format replaces the file in place). A name that is already
   taken, also by another image of the batch, gets `_2`, `_3`, …
8. Use **Prefix**, **Suffix**, **Remove spaces**, **Special characters** and **Case** to tidy the result.
   Order: pattern, find and replace, prefix and suffix, spaces, special characters, case. The example line
   shows the effect of every option.

Rename tokens:

| Token | Meaning | Example |
|-------|---------|---------|
| `{name}` | Original file name without extension | `IMG_0001` |
| `{ext}` | Output file extension | `jpg` |
| `{date}` / `{date:<format>}` | Capture date (EXIF, else file creation date); default `yyyy-MM-dd` | `2026-11-13`, `{date:yyyyMMdd}` gives `20261113` |
| `{time}` / `{time:<format>}` | Capture time; default `HHmmss` | `140509`, `{time:HH-mm}` gives `14-05` |
| `{camera}` | Camera model | `iPhone 15 Pro` |
| `{make}` | Camera maker | `Apple` |
| `{lens}` | Lens model | `iPhone 15 Pro back camera 6.765mm f/1.78` |
| `{iso}` | ISO speed | `80` |
| `{width}` / `{height}` | Pixel size of the output, after the image steps | `1600` / `1200` |
| `{format}` | Output format | `JPEG` |
| `{folder}` | Name of the source folder | `Holiday` |
| `{counter}` / `{counter:000}` | Running number; the zeros set the padding | `1`, `{counter:000}` gives `001` |
| `{seq}` | Same as `{counter}` (a sequence number) | `1` |
| `{focal}` | Focal length | `24mm` |
| `{aperture}` | Aperture | `f1.8` |
| `{shutter}` | Shutter speed | `1-250s` |
| `{datetime}` | Capture date and time | `2026-11-13_140509` |
| `{modified}` / `{modified:<format>}` | The source file's modification date, as the Mac's clock showed it; default `yyyy-MM-dd` | `2026-11-14`, `{modified:yyyy-MM-dd_HHmmss}` |
| `{created}` / `{created:<format>}` | The source file's creation date (not the capture date); default `yyyy-MM-dd` | `2026-11-13` |
| `{srcext}` | The source file's own extension, lower case | `heic` |
| `{preset}` | Name of the preset the run uses (the selected one, a job's preset or the command line's `--preset`); empty for an unsaved pipeline | `Web export` |
| `{megapixels}` | Megapixels of the output, one decimal | `12.2MP` |
| `{orientation}` | Of the output: `landscape`, `portrait` or `square` | `landscape` |
| `{labels}` / `{labels:<separator>}` | What the image shows (analysed on this Mac, like the Shows condition): up to 10 labels, most confident first; the separator is up to 3 of space `-` `_` `.` `,` `+`, default `, ` | `{labels:-}` gives `dog-grass` |
| `{random}` / `{random:<1–32>}` | Letters and digits derived from the source file's path: random-looking, but the same file always gets the same value, so the preview shows the name the batch writes; default 8 characters | `k3x9q0ab` |
| `{uuid}` | A UUID derived the same way (the same file gives the same UUID) | `9F1C…-…` |

All tokens except `{labels}` read only the file's header and file-system dates; `{labels}` analyses a small copy
of each image, once per file version, like the content conditions.

Metadata is untrusted, so names are sanitised: `/` and `:` become `-`; control, bidi and invisible
(zero-width) characters are removed; an empty token drops one neighbouring separator (`_`, `-` or
space); leading dots and separators at the ends are trimmed; names are capped at 200 characters
and 240 bytes; and an empty result falls back to the original name (or `image`).

### Adjust tone and colour

1. Press **+ Add step** and pick **Adjust**, then open the step.
2. Move the sliders in **Light**, **Colour** and **Detail**; the preview updates as you go.
3. Double-click a slider's label to set it back to 0, or press a group's **Reset** to clear the whole group.
4. **Soft ↔ Sharp** starts in the middle: drag right to sharpen, left to soften (a gentle blur, for skin or noisy
   photos). The coloured part of its track runs from the middle to the knob.
5. To start from a look, open **Presets** and pick one (Vivid, Noir, Golden Hour, …; see the table under
   Configuration). It replaces all the sliders; adjust from there. **Save current as…** keeps your own settings
   as a preset, **Duplicate** copies a built-in look so you can rename and tweak it.
6. Put the step after resizing if you want sharpening to suit the final size. The step keeps each
   image's RGB colour space (sRGB, Display P3, …), bit depth and transparency. Gray, CMYK and indexed
   images come out of the step in sRGB (Core Image works in RGB); add a Color step with the profile set to Gray
   after it to get a gray file back.

### Re-color and reduce colours

1. Press **+ Add step** and pick **Color**, then open the step. It has three parts that run in this order:
   **Profile**, **Re-color**, **Reduce colours**. Set **Profile** to **Keep original** to re-color without
   converting the profile.
2. **Re-color**:
   - **Tint** tones the whole image in one colour (black → the colour → white, by lightness); **Strength** mixes it
     with the original.
   - **Duotone** maps the darkest tones to **Shadows** and the lightest to **Highlights**.
   - **Sepia** is a tint in a warm brown.
   - **Replace colour**: pick the colour to replace with the first colour well and the new colour with **With**.
     **Tolerance** (0–100 %, default 25 %) is how far a hue may be from it and still change (100 % is the whole
     colour wheel); matching is by hue only. **Softness** (default 50 %) is how much of that range fades out instead
     of ending sharply. **Shading**: **Keep** (default) keeps each pixel's lightness and saturation relative to the
     picked colour, so the shading on a blue product stays when it turns red (a lighter blue becomes a lighter red);
     **Exact colour** makes matched areas exactly the new colour. Results are kept inside the sRGB gamut by lowering
     saturation, so the hue stays right. Greys and near-greys are never changed unless the picked colour is itself
     grey (then only greys of a similar lightness change).
   - **Hue shift** turns every colour around the colour wheel by −180° to 180°.
   The colours are worked out in OKLab, a perceptual colour space, on a floating-point copy; the result keeps the
   image's colour space, bit depth and transparency. Colours are saved as sRGB hex (`"#1E5AC8"`).
3. **Reduce colours**: switch on **Reduce to a palette** and set **Colours** (2–256, default 16) and **Dithering**
   (on by default; Floyd–Steinberg, alternating direction per row). The palette is found on a copy at most 512 px
   long (median cut, refined by k-means) and mapped onto the full image; the same image and settings always give
   the same result (a sparse image, such as a few dots on a wide transparent canvas, learns its palette from the
   full image). An image that already has that few colours is left as it is. Fully transparent pixels stay
   transparent and don't count toward the palette (with transparency, 256 becomes 255 so the palette PNG has room
   for its transparent entry); partly transparent pixels keep their alpha. The result is 8-bit; a gray image stays
   gray (and is written as a normal gray PNG, already one byte per pixel).
4. **Palette files**: with PNG output the file is written as a palette (indexed) PNG when the image ends up with at
   most 256 colours, is sRGB and has only fully opaque or fully transparent pixels (transparency is kept). Otherwise
   it's written as a normal PNG and the report says why ("Not written as an indexed PNG: it has semi-transparent
   pixels"). Only the Color step's own result is written with a palette: a later step that changes the pixels
   (Adjust, Watermark, Rotate) gives "a step after Reduce colours changed the pixels", so put the Color step last
   for a palette file; an extra output with its own size gives "this output's size change added colours". GIF is
   always written with a palette by ImageIO.

### Straighten a document and keep its size

1. Add a **Perspective** step and open it. Switch on **Auto** to square up a photographed document, whiteboard or
   screen, or drag **Vertical** / **Horizontal** to correct converging lines by hand (the preview follows).
2. **Output size**: **Keep original size** writes exactly the source's width and height (handy when every page of
   a scan must stay the same size); **Fit the corrected image** (default) lets the size follow the correction.
3. **Empty areas** decides what fills the corners the correction leaves empty: **Crop to the image** (default; no
   empty corners, the image is cut a little), **Fill with colour** (pick the colour; white suits paper),
   **Transparent** or **Extend edges** (the edge pixels repeated outwards, good for photos with plain borders).
4. With **Transparent**, PNG (and HEIC/TIFF) outputs keep the empty corners see-through; a JPEG or BMP output,
   main or extra, gets the fill colour instead and its report row says "No transparency in JPEG; filled with
   #FFFFFF". For a JPEG, choose **Fill with colour** to pick that colour yourself.

Large images: Perspective needs several working copies of the image (about 4–6 times its decoded size), so a batch
of 100 MP scans is converted one image at a time.

### Crop around the subject or faces

1. Add a **Crop** step (or a **Resize** step with *Exact size* and **Fill, crop edges**, for example the
   Instagram presets) and open it.
2. Set **Focus** to **Subject** to keep what stands out most, or **Faces** to keep every face in the frame.
   **Position** is the fixed anchor grid, as before.
3. The preview shows the crop each image will get. The crop is centred on the found region and moved back inside
   the image where it would stick out; a region larger than the crop keeps the crop on its centre.
4. When nothing is found, the image is cropped at the centre and the report has a note for that file: "No faces
   found; cropped around the subject", "No faces or subject found; cropped at the center" or "No subject found;
   cropped at the center". If Vision itself fails, the note says so instead, with the reason, for example "Subject
   detection unavailable: …; cropped at the center" or "Face detection unavailable: …; cropped around the subject".
   Detection never fails a run.

Detection runs on this Mac with Apple's Vision framework, on a copy at most 1024 px on the long side, on the image
as it arrives at the step (after any Rotate or Resize before it). Nothing is sent anywhere. It is best effort:
check the results for images where the subject matters. Steps saved by older versions keep their anchor; older
versions read a Subject or Faces crop as a centred one.

| Option | Where | Choices | Default |
|--------|-------|---------|---------|
| Focus | Crop; Resize › Exact size › Fill, crop edges | Position · Subject · Faces | Position |
| Anchor | With Focus set to Position | 9 positions (corners, edges, centre) | centre |

### Hide faces and text

1. Add a **Redact** step (it goes after your last Crop, Rotate or Perspective step but always before the first
   Watermark; drag it elsewhere if you like) and open it. Or switch on **Also look for faces and text (on this Mac)** in the privacy panel and press
   **Add a Redact step** next to "2 images show faces" or "1 image contains text".
2. Choose **Hide**: **Faces**, **Text** or **Faces and text**.
3. Choose a **Style**: **Blur** hides the box with a strong Gaussian blur, **Pixelate** with large blocks (both
   scale with the box, so a small face is hidden as well as a large one), **Solid colour** covers it with the
   **Fill colour** (always fully opaque). A new step blurs faces; as soon as **Hide** includes text it switches to
   Solid colour (unless you chose another style). For text, use Solid colour: blur and pixelation can sometimes be
   reversed (by rendering guesses in the same font and comparing), especially for short text such as number plates.
   With Pixelate, **Blocks across** sets how many blocks span each area's shorter side: **Coarse** (2) to **Fine**
   (5); with Blur, **Strength** sets the blur radius as a share of each area's shorter side: **Light** (1/5) to
   **Strong** (1/2). Both are relative to each area, so every slider position changes the result, on a 12 MP and a
   48 MP photo alike. **Auto** (the default: 3 blocks across, or a blur radius of 1/3 of the shorter side) is the
   second stop from Coarse and Strong; double-click the slider to go back to it. The finest setting (5) is the safety floor: blocks or a radius smaller than a fifth of
   an area's shorter side (or 8 px) left 40 px text readable to Vision, so nothing goes below it. Steps saved before
   1.5 with a size in pixels keep drawing that size (raised to the same floor where needed; the report and the
   preview header say so: "Block size raised to keep 3 areas unreadable"); the editor shows "Saved as 16 px; move
   the slider to switch", and the first move switches the step to the relative setting.
4. **Padding** grows each box on every side by that percentage of its own width and height, so hair, chins and the
   edges of letters are covered too. Even at 0 % every box keeps a small safety margin (12 % of its shorter side, at
   least 2 px), because Vision's boxes can be tighter than the letters, especially on macOS 15.
5. The preview shows the result for the selected image. While it looks for faces or text the preview header says
   "Finding faces and text…" ("Finding faces…" / "Finding text…" when only one is on); the preview, the size
   estimate and the quality comparison share that one detection per image, and editing the style, size or padding
   afterwards doesn't detect again. After the run, each file's report row says what was
   hidden ("Redacted 2 faces, 1 text area") or "Redact: nothing found".

The step looks at the image as it arrives at the step, so boxes land on the right pixels after any Crop, Rotate or
Resize before it. Faces are found on a copy at most 2048 px on the long side. Text is read with Vision's accurate
recognition on that copy (recognised lines plus Vision's text rectangles, which also catch stylised or handwritten
text) and, for images larger than 2048 px, also in full-resolution tiles of 896 px that overlap by 192 px, so small
text in a large photo isn't lost when the image is shrunk (measured on this Apple silicon Mac: about 1.3 s for a
24 MP image and 5 s for 100 MP; at most two images are read this way at once, which is faster than more). The tile size was chosen by measurement: on grids of 20 lines of 20 and 24 px text
on a busy 8000 × 6000 image, 2048 px tiles found 7 of 20 lines, 896 px tiles all 20 at every placement tried.
Transparent images are checked on light and dark backgrounds: Vision reads transparent pixels as black, so an image
with transparent pixels is read twice for text (the copy and every tile), flattened onto white and onto black, and
the boxes of both are joined (a line found twice is still counted once); faces are looked for on a copy flattened
onto mid grey. Images whose pixels are all opaque (also PNG screenshots with an unused alpha channel) are read once,
as they are; transparency is checked on the 2048 px copy, where even one transparent pixel still shows. Each box covers the whole of a line, also when it is turned; the boxes are then mapped back to the
image, padded and clamped. Pixels outside the boxes are copied unchanged. **If Vision can't run for an image, that
image isn't written**: it fails with "Not written: couldn't check for faces (…)" and the rest of the run goes on
(jobs try it again later, like any failure). An **If … then … else** that would **copy the original unchanged**
converts the image with the Redact step instead ("Converted to redact: …"), so a copy never skips it; only the Redact
steps run on it, and image steps a branch's preset would have added are named in the report ("Not applied to the
converted copy: the preset's Resize, Watermark steps"). With a Redact
step that hides faces, face and person regions are left out of the output's metadata (MWG and Microsoft regions,
Apple face info, IPTC *Person in image* and image regions, found by their namespace and name whatever prefix the
file uses; "Removed face regions from metadata"). **Best effort:**
Vision can miss a face (turned away, small, covered) or some text (heavily stylised, very small, curved), so check
the results before you share them. The tests check a set of generated images (small and huge text, light on dark,
low contrast, turned 10° to 180°, italic, condensed and decorative fonts, a single digit, a number plate, a
paragraph, text on gradients and busy backgrounds, at the edges, and small text in 6000 and 8000 px images). Nothing is sent anywhere.

| Option | Choices | Default |
|--------|---------|---------|
| Hide | Faces · Text · Faces and text | Faces |
| Style | Blur · Pixelate · Solid colour | Blur for faces; Solid colour when text is included |
| Blocks across | Coarse 2 · 3 · 4 · Fine 5 blocks across each area's shorter side, with Pixelate | Auto (3) |
| Strength | Light 1/5 · 1/4 · 1/3 · Strong 1/2 of each area's shorter side as blur radius, with Blur | Auto (1/3) |
| Fill colour | any colour (opaque), with Solid colour | black |
| Padding | 0…100 % of each box's size, per side (never less than a 12 %-of-the-shorter-side, 2 px minimum margin) | 15 % |

### Enlarge with machine learning

Needs **macOS 26 or later** on a Mac that can run Apple's model. On older systems, and on Macs whose hardware
can't run it, the mode isn't offered; a preset that uses it fails those images with "Not enlarged:
machine-learning enlargement needs macOS 26 or later." or "Not enlarged: this Mac can't run Apple's enlargement
model." A copy of imageconverter built without the macOS 26 SDK says "Not enlarged: this build of imageconverter
can't enlarge with machine learning." on macOS 26 and later.

1. Add a **Resize** step and choose **Mode ▸ Enlarge with machine learning**, then **2×**, **3×** or **4×**.
2. The first time, the editor may say **"Apple's enlargement model isn't on this Mac yet."** Press **Download…**.
   The app asks once: *"macOS will download Apple's enlargement model from Apple. imageconverter itself sends
   nothing. Download now?"* Press **Download**: macOS fetches the model from Apple and the editor shows the
   progress. Your answer is remembered (`mlEnlargeDownloadConsent`), but a download still only ever starts from
   this button.
3. Run the batch. Each image is cut into tiles of at most 1920 × 1920 px that overlap by at least 64 px, each tile
   is enlarged 4× by Apple's model on this Mac, the tiles are blended with a linear feather across the overlaps (no
   visible seams), and for 2× and 3× the result is brought down with Lanczos. Transparency is enlarged separately
   with Lanczos, never by the model. The model works in 8 bits per channel in the image's own RGB colour space
   (other colour models become sRGB); a 16-bit image gets the note "ML enlarge works in 8 bits per channel". HDR,
   extended-range (floating-point) and linear images are enlarged in the standard-range version of their space
   (extended Display P3 → Display P3, others → sRGB) with the note "ML enlarge works in 8 bits per channel and
   standard range".

Until the model is downloaded, images with this step **aren't enlarged**: in the app's own runs and the preview
they fail with "Not enlarged: Apple's enlargement model isn't downloaded. Download it in the Resize step.";
jobs, the command line, Finder services, AppleScript and `imageconverter://` links say "… Open imageconverter and
download it in the Resize step." **None of them ever downloads the model.** A job doesn't count these as failed
attempts (its usual limit is three), so it converts the files once the model is there. If the model doesn't answer
for one tile within 60 seconds, that image fails with "Not enlarged: the enlargement model didn't respond" and
nothing is written for it. A result over the decode limits (250 MP, 65,535 px on a side, or more working memory than
the decode memory limit) is refused before any work, for example "Not enlarged: the result would be 384 MP
(limit 250 MP)": a 4000 × 3000 photo at 4× (192 MP) fits, 6000 × 4000 at 4× (384 MP) doesn't.
The memory scheduler counts the 4× tile, its model buffers, the whole output and 256 MB for the model itself.
The preview, the size estimate and the quality comparison enlarge one image at a time between them and keep the
last two results (up to 200 MP in all, until a batch starts or ends), so editing a later step or the output quality
doesn't run the model again; Smart crop and Redact detections are kept the same way. "Don't enlarge" and Resampling
don't apply to this mode. The model adds detail that wasn't in the photo, so check the results (faces and text
especially). Nothing about your images leaves the Mac.

| Option | Choices | Default |
|--------|---------|---------|
| Enlarge | 2× · 3× · 4× | 2× |

### Add a watermark

1. Press **+ Add step** and pick **Watermark**. A new step is text and starts with `© ` and your full name.
2. Choose **Text** (edit the text, font and colour) or **Image** (**Choose image…**, for example a
   logo with a transparent background or an SVG; **Remove** clears it). Switching back and forth keeps what you
   entered. For text, **Insert** adds tokens such as `{filename}` or `{year}`; the line under the field shows the
   text as it will be drawn on the selected image. Turn on **Shadow** or **Outline** to keep light text readable
   on light photos.
3. Pick a **Position** in the 3 x 3 grid, or choose **Layout › Tiled** to repeat the mark over the whole image
   (set **Spacing** and **Stagger rows**; position and margin are then not used). **Rotation** turns the mark,
   for example −30° for a diagonal tiled watermark.
4. Set **Size**: it is a percentage of the photo's *shorter* side, so the mark looks the same on
   landscape and portrait photos. For an image it is the watermark's width; for text it is the height of a line of text.
   Defaults are 4 % for text and 20 % for an image (switching content switches the size too, unless you changed it).
5. Set **Opacity** and **Margin** (distance from the edges, also a percentage of the shorter side).
   The mark is always scaled down to fit inside the photo with twice the margin removed, so it is never cut off.
6. Put the step after resizing and cropping if the mark should be sized to the final image. If an
   image watermark can't be read when the batch runs, those files are skipped and listed.
7. To reuse a watermark, choose **Templates › Save as template…** and give it a name; **Templates › Apply** puts
   it (or a built-in) into the step, and **Templates › Delete** removes a saved one.

### Process images differently by size, format or orientation

1. Press **+ Add step** and pick **If … then … else** (at the bottom of the menu). The step tests each image's *source
   file* (not the image part-way through the pipeline) and runs the **Then** actions when it matches, the **Else**
   actions when it doesn't. Its actions take the step's place in the pipeline.
2. Under **Match all of these / Match any of these**, set up to 10 conditions. The kind menu is grouped:
   - **Name & location**: **File name** (contains, starts with, ends with, is, or matches a regular expression;
     case is ignored unless **Match case** is on; an invalid expression is shown in orange and never matches; the
     name is without its extension), **Extension** (a list such as `jpg, png`; `jpg`/`jpeg` and `tif`/`tiff` count as
     the same) and **Folder path** (the image's folder contains a text).
   - **Dates**: **Date taken** (EXIF DateTimeOriginal, else the XMP date created; files without one never match a
     date, use **is present** with **Not** for "has no date taken"), **File created** and **File modified**: is before,
     is after, is between two days (both included), is within the last N days (calendar days: "the last 1 day"
     is today and yesterday), is in the year, is in the month, or is known. Days are compared in the Mac's time zone.
   - **Metadata**: **Metadata field** (camera make, camera model, lens, ISO, focal length, aperture, shutter speed,
     artist, copyright, title, description, keywords, software, or any allowlisted EXIF, IPTC or XMP field) is, contains,
     is present or is missing; the numeric fields (ISO, focal length in mm, aperture as an f-number, shutter speed in
     seconds, `1/250` works) also is more than, is less than, is at least, is at most. Also **Camera** (make or model
     contains a text) and **Location** (has location / has no location).
   - **Image**: **Longest edge**, **Width**, **Height** (is more than, is less than, is at least or is at most a number of
     pixels), **Megapixels**, **Aspect ratio** (is wider than or taller than a ratio such as 1.5 to 1, or is about square,
     within 1 %), **Orientation** (is portrait, is landscape, is square), **File size** (in KB or MB, 1 KB = 1000 bytes),
     **Format** (the writable formats, plus RAW from any camera, WebP and any HEIF), **Transparency** (has
     transparency / is opaque), **Bit depth** (8-bit, 16-bit, 32-bit float), **Color space** (sRGB, Display P3, Adobe RGB,
     Gray, CMYK or another; RGB without a profile counts as sRGB), **Color profile** (has an embedded one), **DPI** (a file
     without one counts as 72), **Rotated (EXIF)** (its EXIF orientation turns or mirrors it) and **Animated / pages**
     (more than one frame or page).
   - **Content (analysed on this Mac)**: what the picture shows, found by Apple's Vision framework on this Mac (nothing
     is sent anywhere), on a copy at most 1024 px on the long side. Best effort: check the results on a few images first.
     - **Shows**: **any of** / **all of** the labels you pick with **Choose Labels…** (a searchable list of the about
       1,300 things Vision's classifier knows, such as dog, beach, food, document; saved by their identifiers), with
       **Confidence at least** 0.05 … 1 (default **0.3**; higher finds fewer images, with fewer mistakes). Until at
       least one label is chosen the editor says so in red and **Run** stays off; a saved preset with an empty Shows
       check keeps it (jobs and the command line run it as a check that never matches, with **Not** either).
     - **Face count**: is more than, is less than, is at least or is at most a number of faces (0 when none are found).
     - **Contains text**: contains text / contains no text (fast text recognition; only whether there is any).
     - **Aesthetics score** (macOS 15 or later): Vision's overall rating from −1 (poor) to 1 (excellent), compared with
       a number.
     - **Screenshot or document** (macOS 15 or later): Vision rates the image a screenshot, document, receipt or
       similar rather than a photo.

     The analysis runs only when a condition (or `{labels}`) needs it, once per file version: the preview, the size
     estimate and the batch share it (two reads of one file at the same time share one analysis). It reads a
     thumbnail-sized decode (ImageIO's thumbnail API, upright, at most 1024 px), and at most two images are analysed
     at once across the app. On macOS 14 the last two can't be picked (the kind menu marks them "(needs macOS 15 or
     later)"); a preset that already has one keeps it, it never matches (with **Not** either), and the report says
     once per run "Aesthetics and screenshot checks need macOS 15 or later; they don't match on this Mac" (only when the
     pipeline has such a check). If Vision can't analyse an image, its content checks don't match and the
     report says "Image analysis unavailable: …" for that file; the file is still processed.

   Tick **Not** to turn a check around: "name does not start with “IMG”", "has no date taken", "is not 16-bit". A
   check on a value the file doesn't have (no date taken, no ISO, no camera) is false either way, so "date taken is not
   before 2020" doesn't match undated files; use the presence checks (**is present** / **is missing**, "has no …") for
   those. A regular expression that runs longer than 50 ms (for example `(a+)+$`) counts as no match and the report
   says "Pattern took too long"; the same limit applies to the Rename step's find and replace.
   **+ Add condition** adds one; the trash button removes one (a step always keeps at least one). Everything is read
   from the file's header (the XMP packet and the frame count only when a check needs them), so checks stay quick on
   large batches.
3. Fill **Then** and **Else** with **+ Add** (up to 20 actions each; conditions can't be nested: a file with a
   condition inside a branch loads without it and says so). The menu is grouped:
   - **Steps**: any image step (Resize, Crop, Watermark, …), or **Apply a saved preset…**: pick a preset; its switched-on
     image steps run at this point, its output settings (and its Metadata and Rename settings when they are on) apply
     to this image, its own conditions are not used. If the preset is deleted later, nothing is applied and the report
     says "Preset “…” wasn't found".
   - **Output & files**: **Set output…** (format and compression for these images), **Set rename…**, **Save into
     subfolder…** (a folder name such as `Portraits`, or nested folders with rename tokens such as `{date:yyyy}/{date:MM}`
     or `{camera}`; inside the output folder, or inside the image's own folder when saving next to the originals; each
     folder name is made safe like a file name, `..` and empty names are dropped, at most 5 levels; ignored with a note
     when overwriting originals; name clashes are numbered per folder), **Add Finder tags…** (comma-separated; added to the
     written file's own tags on this Mac; `{labels}` adds one tag per label; never to an original that overwrite mode leaves untouched, which the report
     notes) and **Copy original unchanged** (the file is copied as it is, nothing is decoded; added keywords and a
     preset's image steps are then ignored, with the note "Ignored for a copied original: …").
   - **Metadata**: **Set metadata…** and **Add keywords…** (comma-separated; added to the file's keywords, or to the ones
     the Metadata step sets; turns that step on with nothing removed when it was off, unless nothing is added, such as
     only `{labels}` on an image with no labels; `{labels}` adds one keyword per label, and `ai-{labels}` gives
     `ai-dog`, `ai-grass`, …).

   **`{labels}`**: in a subfolder, a note, Finder tags and keywords, `{labels}` is what the image shows: the labels
   Vision gives with a confidence of 0.3 or more, as words (`musical instrument`), most confident first, at most 10. In
   a subfolder or note they are joined with commas (`dog, grass`) and made safe like any other token (a subfolder name
   can never gain a `/`); in tags and keywords each label is its own entry, cleaned like other tags and keywords. An
   image with no labels gets none (the entry is left out). File names offer it too (Rename, with an optional
   separator such as `{labels:-}`).
   - **Flow**: **Skip file** (nothing is written; the file counts as *skipped by a condition*, not failed, and takes no
     counter number), **Stop checking later conditions** (later If … then … else steps are not checked for this image;
     the other actions in the branch still apply) and **Add a note to the report…** (a line in the report for this file;
     tokens such as `{name}` or `{camera}` are filled in).

   **Set metadata…** can add removals and set fields but never brings back
   what the pipeline's Metadata step removes (or `--strip-gps`/`--strip-all` on the command line): a branch that sets
   a new location then also drops the original's place names, and a fixed date wins over a branch's shift. When that step
   removes or replaces anything, **Copy original unchanged** converts the image instead, in its own format at the best
   quality (lossless for PNG and TIFF), and the report says "Converted instead of copied to remove metadata". Open an action to edit it with the usual editor; reorder actions by
   dragging the handle or with **Move Up** / **Move Down** in the right-click menu. The preview's file name, the command
   line's `--dry-run` and the job reports show the subfolder (`Portraits/IMG_0042.jpg`).
4. Select an image in the filmstrip: the preview header shows which branch it takes (**Then branch** / **Else branch**,
   or "1 then · 2 else" with several conditions) and whether it is **Copied unchanged** or **Skipped by a condition**.
   The Result name and the Rename example use the branch's rename and the number the batch would give it (the
   example adds "(a condition's rename)" when a branch renames differently).
5. After a run the notice says, for example, "Converted 20 · 3 skipped by conditions · 1 failed"; the Report lists the
   skipped files separately from failures.

Examples (one step each):

| If | Then | Else |
| --- | --- | --- |
| Longest edge is more than 4000 px | Resize › Longest edge 2048 | (nothing) |
| Format is PNG **and** has transparency | Set output… › PNG | Set output… › JPEG |
| Format is JPEG | Set output… › HEIC (WebP can't be written by macOS) | (nothing) |
| Location: has location | Set metadata… › Remove location (GPS) | (nothing) |
| File size is less than 500 KB | Copy original unchanged | (nothing) |
| Orientation: is portrait | Resize › Longest edge 1080 | Resize › Longest edge 2048 |
| Orientation: is landscape | Set output… › HEIC at 70 % | Set output… › JPEG at 85 % |
| Date taken is present | Save into subfolder › `{date:yyyy}/{date:MM}` | Save into subfolder › `Undated` |
| File name starts with `Screenshot` | Apply a saved preset › Web export | (nothing) |
| Metadata field: ISO is more than 3200 | Add keywords › `high ISO`, Add Finder tags › `Check` | (nothing) |
| **Not** Metadata field: copyright is present | Set metadata… › Copyright, Add a note › `No copyright: {name}` | (nothing) |
| Animated / pages | Copy original unchanged, Stop checking later conditions | (nothing) |
| Shows any of dog, cat | Save into subfolder › `Pets`, Add keywords › `{labels}` | (nothing) |
| Face count is at least 1 | Set metadata… › Remove location (GPS) | (nothing) |
| Contains text | Add Finder tags › `Has text` | (nothing) |
| Screenshot or document (macOS 15) | Set output… › PNG | (nothing) |

(More how-tos once the features exist: build and save a preset.)

### Process a folder automatically

Example: every photo dropped into **Incoming Images** is resized to 2048 px, saved as AVIF (or JPEG on a Mac
without AVIF) at 85 % without its GPS location in **Processed Images**, with a CSV report of each run.

1. In the main window, build the pipeline: **+ Add step › Resize** (Longest edge 2048 px), **+ Add step › Metadata**
   (Remove location), and in the Output row choose **AVIF** (or JPEG) at **85 %**. Or select a preset that does this.
2. Open **Window ▸ Jobs** (⌘J) and press **New Job from Current Pipeline**. The job gets a copy of the pipeline (or,
   when an unmodified preset is selected, a link to the preset, so later changes to the preset reach the job).
3. In the editor: name it, press **Add folder…** and pick *Incoming Images* (add more folders if you like; switch on
   **Include subfolders** to watch inside them), set **Save to** to *New folder* and choose *Processed Images*,
   set **Start** to *When files arrive (watch)*, **Report** to *CSV*, and press **Create Job**.
4. The job first processes what is already in the folder (a catch-up run), then every new or changed image once it
   has finished copying (unchanged for 2 s). Each file is processed once unless it changes; files the job wrote are
   never taken as input, even when the output folder is inside the watched folder.
5. The list shows each job's trigger, folders, last run ("2 min ago · 12 converted, 1 failed") and status
   (*Watching*, *Scheduled*, *Running 3/12*, *Paused*, *Off*). Select a job for **Run Now**, **Open Last Report**
   (the newest `imageconverter-report-<date>.csv` next to the outputs; it names files relative to its own folder, so
   no user name ends up in a shared folder) or **Reveal Output**; double-click (or
   **Edit…**) to change it; right-click for **Switch Off/On**, **Process All Files Again…** (asks first, naming the
   job and its folders) and **Delete…** (the folders and images are never touched).

Good to know:

- Jobs run while the app is open (watching and schedules stop when it quits and catch up when it starts again).
  Switch on **Keep running in the menu bar when the window is closed** at the bottom of the Jobs window to keep the
  app in the menu bar (job status, Pause All Jobs, Open imageconverter, Jobs…, Quit) after its windows close.
- One run per job at a time: files that arrive during a run are collected into one follow-up run. Only one job
  batch runs at a time across all jobs (the others show *Waiting*), at low priority with half the processor cores
  and half the memory budget, so jobs never block (or wait for) a run in the main window and leave it its share.
  The app and the command line (`imageconverter jobs run`) never run the same job at once: the second one reports
  "This job is already running."
- Quitting while a batch or a job runs asks **Stop and quit?** (Cancel is the default). Stopping keeps the files
  already written, records them so they aren't processed again, and leaves no temporary files behind.
- Runs inside the app never work on the same file at once: a file that a job (or a run in the window, a Finder
  service or a script) is converting right now is left out of the other run, listed as *Busy in another run*; a job
  isn't marked as having processed it, so its next run picks it up. The command-line tool is a separate program and
  isn't coordinated with the app this way: don't run `imageconverter convert` over a folder an active job watches
  (the job lock only keeps one job from running twice).
- **On a schedule** looks for new and changed images every N minutes or hours (at least every 5 minutes).
  **Manually** runs only on **Run Now** (or an `imageconverter://jobs/run` link).
- The first time a watched or scheduled job is switched on, macOS asks whether imageconverter may show
  notifications; jobs then report when a watched or scheduled run converted files or failed (at most one
  notification per job per minute, adding up the runs in between). Saying no changes nothing else. Runs you start
  yourself (Run Now, a link) show their result in the main window instead.
- Folders are remembered as security-scoped bookmarks, so a job keeps working after the folder is moved or renamed
  (also while it is being watched; the files it already processed move with it and aren't converted again) and,
  in the sandboxed 1.0 app, after a relaunch. A folder that can't be found any more (deleted, or its disk
  unplugged) switches the job off with a message ("The input folder "Incoming Images" can't be found."); edit the job,
  choose the folder again and switch it on.
- **Pause all jobs** stops every watcher and schedule and drops runs that were waiting, until you switch it off (a
  run in progress finishes). Switching one job off does the same for that job.
- Every run that processed files is kept in the run history; failures also go to the error log
  (`~/Library/Application Support/imageconverter/logs/errors.log`).
- A failed image is tried again on later runs (up to 3 times), but a failed **extra output** isn't: its image counts
  as done, because trying again would write the main output a second time (as `name_2`). The report, the error log
  and the history name each failed extra output; to make it, fix the cause and use **Process All Files Again…**, or
  convert those images in the main window.

## Reports and history

After a run the sidebar's **Report** section shows summary cards (processed, succeeded, failed, skipped,
original → output, saved, average ratio, average time) above one row per file. **Export** saves the report
as CSV, JSON, HTML or text through a save panel (you pick the file; nothing else is written), and
**Show error log** lists the newest failures (reveal or clear the log from there). A written file whose note needs
attention (a condition's image analysis couldn't run, or the original couldn't be moved to the Trash) shows
**warning** in amber in the report table and the HTML export, and **Check** in the batch list. Its status stays
succeeded; exports flag it separately: JSON `"warning": true`, a CSV `warning` column (`true`/`false`) and
"succeeded (warning)" in text. Older reports read as no warning.

**Window ▸ History** (⌥⌘H) lists past runs, newest first: date, preset or job, counts and what was saved. The
right side shows the selected run as the same cards plus a sortable table with a row per file, with
**Export**, **Reveal Outputs** (the written files that still exist), **Delete** (one entry; the images are
never touched) and **Clear History…**. The picker above the list filters by job; **History…** in the Jobs
window opens it for the selected job. Manual runs and job runs are each stored once; job runs that found
nothing to do are not. The last 100 runs are kept, each with at most 5,000 files. Files are kept in
`~/Library/Application Support/imageconverter/history` and `logs/errors.log` (inside the app's container
when sandboxed).

## Performance

<table>
  <tr>
    <td><img src="docs/performance-running.png" alt="Progress area and Performance panel during a run" width="400"><br>A run in progress: progress line with rate and time left, Pause and Cancel, and the Performance panel</td>
    <td><img src="docs/performance-rings.png" alt="Grid of thumbnails with stage rings" width="400"><br>Each thumbnail's ring shows its stage: queued, working, done or failed</td>
  </tr>
  <tr>
    <td><img src="docs/performance-low-memory.png" alt="Low-memory mode during a run" width="400"><br>Low-memory mode: two workers, the list shows each image's stage, the preview pauses</td>
    <td><img src="docs/performance-resume.png" alt="The interrupted-batch sheet" width="400"><br>After a crash or a forced quit: resume or discard the interrupted batch</td>
  </tr>
</table>

While a batch runs, the progress area (above the image list, or under Run in the sidebar when the preview is
hidden) shows a bar and a line such as **12 / 124 · 3.4 img/s · about 2 min left**. The rate and the time left
are averaged over the last few seconds and weighted by image size, and appear once three images are done.

- **Pause** (or **File ▸ Pause Run**, ⌥⌘.) lets the images already being converted finish and starts no new ones;
  **Resume** carries on. **Cancel** (⌘.) stops the run; finished files stay, and nothing half-written is left.
- **Each image's stage**: the List view's Status column shows Queued, Decoding, Processing, Encoding, Writing,
  then Written, Skipped, Failed or Not run; Filmstrip and Grid thumbnails get a small ring (outline: queued,
  part ring: working, check: done, cross: failed). The stages stay after the run until the next run or Clear.
- **Process Next**: right-click an image (or select it and choose **File ▸ Process Selected Next**) to move it to
  the front of the queue if it hasn't started yet.
- **Performance** (the disclosure in the progress area, also after a run): CPU (share of all cores), memory,
  workers in use, images and megapixels per second and the elapsed time, sampled once a second only while a
  batch runs; after the run, the averages, the peak memory and the number of images done.
- **Low-memory mode** (the switch next to Performance, or **View ▸ Low-Memory Mode**; remembered): at most two
  images at a time and a quarter of the memory budget, from the next image of a running batch on. Use it for
  very large images or when other apps need the memory. Without it, the preview and the size estimate keep
  working during a run at a higher priority than the batch, so you can look through the images while they convert,
  except in *Overwrite original files* runs, where they pause until the run ends (the originals are being replaced).
- **Interrupted batches**: while a batch runs, a small journal records which images are done (each one as soon as it
  is written). If the app stops before the end (a crash or a forced quit), the next launch asks
  "The last batch was interrupted (18 of 30 images were done)": **Resume** adds the images still to do and runs
  them with the batch's own pipeline and output, for that run only (your current pipeline and Save to setting don't
  change; files that are gone are listed, and in the sandboxed app a folder that no longer opens is asked for first:
  see [Folder access](#folder-access)). A batch that overwrote its originals shows the overwrite warning and
  resumes only after you tick **Replace the original files**. **Discard** forgets it; **Not Now** keeps it and asks
  again at the next launch, and pressing Run (or a Finder Quick Action) first asks "Discard the interrupted batch?"
  (Cancel keeps it; a Quick Action asks this after "Replace originals?", and the batch is only discarded once every
  question was answered yes); an AppleScript `convert` or `run batch` is refused with "An interrupted batch is waiting; resume
  or discard it first." Stopping a run yourself (Stop, or Stop and Quit) ends it for good: nothing is offered
  afterwards. When an overwrite batch resumes, an original that changed since the batch started (it was most likely
  replaced just before the crash) is left alone and listed, so no image is processed twice. One exception: with a
  Rename step or a new format, a crash after the renamed file was saved but before its original went to the Trash
  leaves the original unchanged, so the resumed batch converts it again; you then have `name` and `name_2`, and
  the original is in the Trash. Nothing is lost; delete the duplicate. A resumed batch numbers
  `{counter}` from the start value again for the images still to do, so names may differ from an uninterrupted run
  (an existing name gets `_2`). The rate, time left and elapsed time leave out the time a run was paused.
- The batch runs at a lower priority than the window, so the app stays responsive; the number of workers also
  drops by itself when the Mac gets hot or short of memory.

## Automate with Shortcuts, AppleScript and the command line

Four ways to run imageconverter without clicking through the window. All of them use the same engine as the
app, never change originals unless you ask for overwrite mode (and only the window, scripts, services and the
command line can), and never replace an existing file (`_2`, `_3`, … instead).

| Way | Best for | Needs |
| --- | --- | --- |
| **Shortcuts actions** | Shortcuts, Spotlight, Siri, the menu bar, automations | The packaged app, opened once |
| **AppleScript** | Script Editor, Automator, other apps' scripts | The packaged app; Automation permission for the app that runs the script |
| **Command line** | Terminal, shell scripts, cron | The tool from `Contents/Helpers/imageconverter` (`scripts/install-cli.sh`) |
| **Finder Quick Actions and links** | Right-click in Finder, `imageconverter://` links | The packaged app |

### Shortcuts actions

Open the Shortcuts app and search for **imageconverter** (or look under Apps ▸ imageconverter). The actions run
inside the app without bringing its window forward (if the app isn't running, macOS starts it first, and its
window opens as at any launch), and return the files they wrote, so the next action can use them (**Save File**, **Quick Look**,
**Share**, **Get Image Metadata**, …).

| Action | Parameters | Returns |
| --- | --- | --- |
| **Convert Images** | Images; **Preset** (the built-in and your saved presets are suggested); Format (optional: overrides the preset's); Output Folder (optional) | The converted files |
| **Apply Preset to Folder** | Folder (its images and subfolders); Preset; Output Folder (optional) | The converted files |
| **Run Job** | **Job** (your saved jobs are suggested) | A summary, e.g. "Job Web export: Converted 12 · 1 skipped by a condition" or "Job Photos: Converted 3 images, 2 unchanged" (waits until the run has finished) |
| **Strip Metadata** | Images; Output Folder (optional) | Copies without any metadata, each in its own format (JPEG and HEIC image data copied untouched) |
| **Resize Images** | Images; Long Edge in pixels (default 2048, 1–100 000); Output Folder (optional) | Copies with that longest edge, each in its own format. Smaller images are never enlarged (they keep their size) |
| **Convert Format** | Images; Format (default JPEG); Quality 1–100 (optional, default 82; for JPEG, HEIC, AVIF and JPEG 2000); Output Folder (optional) | Copies in the new format |
| **Get Image Metadata** | Image | The metadata as text: the file name, then each group ("File", "Camera (EXIF)", "Location (GPS)", …) with `  Label: value` lines, read from the header only |

- **Load and History.** Actions run like jobs, with half the processor cores and half the memory budget, so a
  Shortcut started during a batch doesn't double the load. Each converting action is listed in **History** as
  "Shortcuts" (or "Shortcuts: *preset*"). Quitting while an action converts asks first and waits for it like for a
  batch. Copies of images Shortcuts hands over as data (not as files) are deleted when the action ends; files over
  2 GB are refused. A preset whose extra output saves *Same folder as original* (or a subfolder there) needs that
  folder allowed in Folder Access, like an Output Folder; otherwise the action stops with the Folder Access message.
- **Animated and multi-page files.** Like the batch, every action writes the first frame (or page) of a GIF,
  animated PNG, HEIC sequence or multi-page TIFF only.
- **Where files go.** Without an Output Folder the files are written to a temporary folder inside the app's
  container and only returned: add **Save File** (or **Move File**) to put them somewhere; folders there older
  than a day are removed. With an Output Folder they are written there and returned too.
- **Folders and the sandbox.** Files you pass from Shortcuts can always be read. A folder (Apply Preset to
  Folder's input, any Output Folder) must be one imageconverter may use: allow it once in **Help ▸ Folder Access…
  ▸ Add Folder…**. Otherwise the action stops with *"imageconverter isn't allowed to use the folder … Open
  imageconverter, choose Help ▸ Folder Access… ▸ Add Folder…, allow the folder, then run the shortcut again."*
- **Errors** show in Shortcuts in plain words: *There is no preset named "…"*, *No files were given to the
  action.*, *None of the given files is an image imageconverter can read.*, *This Mac can't write AVIF files.*,
  *No image was converted. a.jpg: Couldn't read this file as an image*. When only some images fail, the action
  returns the ones that were written.
- **Presets and jobs by name.** A shortcut remembers the preset's or job's name, like scripts, links and the
  command line: after renaming one, pick it again in the shortcut.
- **Phrases.** Spotlight and Siri know "Convert images with imageconverter", "Strip metadata with
  imageconverter", "Resize images with imageconverter", "Run a job in imageconverter" and more.
- **Not seeing the actions?** Shortcuts indexes an app after it has been opened once from where it is installed.
  Keep a single copy (an older copy in Downloads or a build folder may be the one Shortcuts finds), open it, and
  restart Shortcuts. Builds made with `swift run` have no bundle and no actions.

Example: a Quick Action that makes web copies of the images selected in Finder. New shortcut ▸ Shortcut details:
**Use as Quick Action**, Receive **Images** from **Quick Actions** ▸ add **Convert Images** (Images: *Shortcut
Input*, Preset: *Web export*) ▸ **Save File** (Ask Where to Save: off, a folder of your choice).

### Quick examples

```applescript
tell application "imageconverter"
    presets
    convert {POSIX file "/Users/me/Pictures/a.jpg"} using preset "Web export" to folder POSIX file "/Users/me/Web"
end tell
```

```sh
imageconverter convert ~/Pictures/Trip --preset "Web export" --out ~/Desktop/web
imageconverter convert a.jpg b.heic --format heic --quality 60 --resize-long 2048 --strip-all --out ~/Desktop/small
imageconverter convert ~/Pictures/Trip --preset "Web export" --variant "name=thumb,format=png,long=400" --out ~/Web --dry-run
imageconverter jobs run "Web export"
```

The full AppleScript dictionary is in [Finder Quick Actions, AppleScript and links](#finder-quick-actions-applescript-and-links)
below, every command-line option in [Command line](#command-line).

### Finder Quick Actions, AppleScript and links

These three entry points are built into the app but **become active only in the packaged app** (milestone 6):
macOS learns about services, the AppleScript dictionary and the `imageconverter://` scheme from the app
bundle's Info.plist, and `swift run` has no bundle. The keys are ready in
[`Resources/Info-fragments.plist`](Resources/Info-fragments.plist) and the dictionary in
[`Resources/imageconverter.sdef`](Resources/imageconverter.sdef); the release script merges them in.

**Finder Quick Actions (Services).** Select images or folders in Finder, then right-click ▸ Quick Actions
(or Services ▸ imageconverter):

| Service | What it does |
| --- | --- |
| Convert with imageconverter | Adds the selection to the batch and shows the window. Nothing runs until you press Run. |
| Convert with Preset 1 … 5 | Converts the selection right away with a pinned preset and your **Save to** setting. In overwrite mode it always asks first. |

To pin a preset, select one of your own presets and choose **More ▸ Show in Finder Quick Actions** (at most 5;
built-in presets can't be pinned, save a copy first). Service names are fixed by macOS, so a pinned preset takes
the lowest free slot and keeps it until you unpin it (renaming it or pinning others never moves it); the menu item
shows the slot, e.g. "Show in Finder Quick Actions (Preset 2)". A slot without a preset shows a hint in the app.

**AppleScript.**

```applescript
tell application "imageconverter"
    set written to convert {alias "Macintosh HD:Users:me:Pictures:a.jpg"} using preset "Web export" ¬
        to folder alias "Macintosh HD:Users:me:Desktop:web:"
    add files {alias "Macintosh HD:Users:me:Pictures:Trip:"}
    set alsoWritten to run batch
    presets -- {"Web export", "Instagram 4:5", "Archive TIFF", …}
end tell
```

| Command | What it does |
| --- | --- |
| `convert {files} using preset "Name" [to folder f]` (files and folder as aliases, `POSIX file` values or full POSIX paths) | Converts with a built-in or saved preset (name case doesn't matter). Without `to folder` the files go where **Save to** says. Returns the written files. |
| `add files {files}` | Adds files and folders to the batch and shows the window. |
| `run batch` | Runs the current batch with the current pipeline (`run` alone is AppleScript's own launch command). Returns the written files. |
| `presets` | The preset names. |

Files must exist and be readable, the folder must be writable, and only one run happens at a time. The first
script that talks to imageconverter makes macOS ask whether the app running it (Script Editor, Terminal, …) may
control imageconverter (System Settings ▸ Privacy & Security ▸ Automation). In the sandboxed app a script can only
use files and folders the app was given: ones you added, dropped or opened with it, or ones inside a folder you
allowed (**Help ▸ Folder Access… ▸ Add Folder…**). Anything else is refused with "… doesn't exist or can't be
read." or "… isn't a folder you can write to.", followed by that explanation. In overwrite
mode `convert` and `run batch` ask in the app first, naming the preset, where the files go and the files
themselves. Long runs may need `with timeout of 3600 seconds`.

**Links.** Any web page or app can open an `imageconverter://` link, so the app treats them as untrusted: unknown
actions, unknown or repeated parameters, overlong links (16 KB, names over 80 characters, more than 50 paths) and
paths that don't exist or can't be read are rejected, and everything except `open` asks in the app first, saying
exactly what will happen (the files, the preset and where the results go). Only one link question is shown at a
time: links that arrive meanwhile are ignored and counted in one message. Escape or Cancel declines. Links never convert, write or delete anything without that confirmation. In the sandboxed app `add` only accepts files inside folders you allowed (as for scripts, above); other paths make the link "ignored" with that explanation.

| Link | What it does (after you confirm) |
| --- | --- |
| `imageconverter://open` | Shows the window (no confirmation). |
| `imageconverter://preset?name=Web%20export` | Selects the preset. |
| `imageconverter://add?path=/Users/me/a.jpg&path=/Users/me/Trip` | Adds the files and folders (absolute paths). |
| `imageconverter://jobs/run?name=Nightly` | Runs the saved job once (or once more after the run in progress). |

### Command line

The package also builds a command-line tool, so batches can run from Terminal, scripts, cron or a Shortcuts "Run Shell Script" action. It uses the same engine as the app. The metadata panel's per-image changes are app-only (session-only): the command line and jobs use the Metadata step's settings.

```sh
scripts/install-cli.sh             # links /Applications/imageconverter.app/Contents/Helpers/imageconverter as ~/.local/bin/imageconverter
```

Or build it alone from source:

```sh
swift build -c release --product imageconverter-cli
cp .build/release/imageconverter-cli ~/.local/bin/imageconverter   # named imageconverter once installed
```

(The built file is called `imageconverter-cli` because `imageconverter` would clash with the app's `Imageconverter` on a case-insensitive disk; the app bundle carries it as `imageconverter`.)

| Command | What it does |
| --- | --- |
| `imageconverter convert <files or folders...> [options]` | Convert images |
| `imageconverter presets list [--json]` | List the built-in presets and your own |
| `imageconverter jobs list [--json]` | List saved jobs |
| `imageconverter jobs run [--quiet\|--json] [--] NAME` | Run a saved job once (`--` before a name that starts with `-`) |
| `imageconverter --version`, `--help` | Version (same number as the app) and usage |

Convert options (options override the preset or pipeline file):

| Option | Meaning |
| --- | --- |
| `--preset NAME` or `--pipeline FILE.json` | Start from a saved preset or from a pipeline/preset JSON file (at most 1 MB, validated like presets) |
| `--out DIR`, `--same-folder [--suffix S]`, `--overwrite --yes` | Where results go; choose exactly one. `--overwrite` replaces originals and is refused without `--yes` (with a preset's or pipeline's rename, or a new format, the result is saved next to the original, which goes to the Trash) |
| `--format jpeg\|png\|heic\|avif\|tiff\|gif\|bmp\|jpeg2000` | Output format |
| `--quality 0-100` | Quality for lossy formats |
| `--max-size 500KB` | Largest file size (KB and MB are decimal) |
| `--resize-long PX` | Scale so the longest edge is PX pixels |
| `--variant "name=thumb,format=jpeg,quality=70,long=400,suffix=_thumb"` | An extra output per image (repeatable, up to 8; replaces the preset's or file's extra outputs). Keys: `name`, `format`, `quality` (0–100), `max-size` (500KB), one of `long`, `width`, `height` (pixels, shrink only) or `percent` (1–1000), `suffix` (default `_` + name; must differ between outputs) and `folder` (an absolute path such as `folder=/Users/me/Web` or `folder=~/Web`: the output's own folder; a relative one such as `folder=thumbs`: a subfolder of the main output's folder; every extra output's folder is printed on stderr before the run). A comma inside a value is written `\,` or the value is put in double quotes (`--variant 'name=web,folder="/Photos/a, b"'`); inside a value `\\` is a backslash and `\"` a quote. A format this Mac can't write is a usage error. `--dry-run` lists every output |
| `--strip-gps`, `--strip-all` | Remove the location (GPS and place names), or all metadata (the preset's "keep when removing all" list is ignored) |
| `--report csv\|json\|text` | Print a full report on stdout |
| `--dry-run` | Show what would happen (conditions, rename templates and collision names evaluated like a real run; skipped and copied files marked; with `--overwrite`, each destination is marked "replace" or, when the name or format changes, "replace (original to Trash)"); writes nothing; honours `--report`/`--json` |
| `--quiet`, `--json` | No progress; `--json` prints the JSON report |

Progress goes to stderr and results to stdout. Missing input paths are reported on stderr and count as failed files; options that the chosen format ignores (`--quality`, `--max-size` with PNG, TIFF, ...) print a warning. Only long options exist; file names (and, for `jobs run`, job names) starting with `-` go after `--`. Ctrl-C, `kill` (SIGTERM) and a closed terminal (SIGHUP) stop cleanly (no temp files left), print the partial report and exit 130; a second signal exits at once (also 130) after removing the temp files it is writing. `--strip-gps` and `--strip-all` also hold for images a preset's condition sends to its own metadata settings or to "Copy original unchanged" (those are converted instead). The tool isn't coordinated with the app: don't run it over a folder an active job watches. Exit codes: 0 all done, 1 some files failed or missing, 2 usage error, 3 nothing to do, 130 interrupted. The tool reads presets and jobs from the sandboxed app's container (`~/Library/Containers/io.github.jozeta.imageconverter/Data/Library/Application Support/imageconverter/`) when it exists, else from `~/Library/Application Support/imageconverter/` (where an unsandboxed `swift run` keeps them); `--data-dir DIR` (anywhere before `--`) reads them from DIR instead. macOS may ask once whether Terminal may access another app's data the first time the tool reads the container.

Shortcuts has its own imageconverter actions (see [Shortcuts actions](#shortcuts-actions)); a shell script is still
useful for options they don't have. Example: add **Run Shell Script** (Shell: zsh, Input: as arguments) with

```sh
~/.local/bin/imageconverter convert "$@" --preset "Web export" --out ~/Desktop/web --json
```

and pass the files from a Finder action; a following **Get Dictionary from Input** reads the JSON (`summary.succeeded`, `summary.failed`, `entries`).

## Folder access

The packaged app runs in the App Sandbox: it can only open and write files and folders you gave it. Images you drop, add, open with the app (Dock icon, Open With, `open -a`) or send with a Finder Quick Action can always be read, and a dropped or opened folder can be written into for the rest of the session. Anything else is asked for once, when it is needed:

- **Same folder as original** and **Overwrite original files** write into the folder each image is in. When the app doesn't have that folder yet, Run (and Finder Quick Actions, AppleScript, links and Resume) first shows an open panel already showing the folder, with the message *"imageconverter needs access to “Photos” to save next to the originals. Choose this folder (or one that contains it) to allow it."* Click **Allow**. Choosing a folder that contains several of the needed folders (your Pictures folder, say) answers all of them at once; choosing an unrelated folder asks again. **Cancel** stops the run before anything is written ("Not run: no access to …").
- **New folder** needs only the output folder (chosen in the Output row; also asked for after a relaunch if its bookmark no longer opens it), plus the images' own folders when an image can't be read.
- **Extra outputs with their own Save to** need their folders too: a chosen folder (allowed when you choose it, kept with a bookmark in the pipeline, preset or job), or the images' folders for *Same folder as original* and *Subfolder next to original*. A chosen folder that moved is followed. A folder imageconverter can't confirm as one you chose in it on this Mac (a preset from someone else, a folder that is gone) shows **Choose the folder again** on its panel, and Run asks for it before anything is written there. Jobs run in the background and can't ask: such an output isn't written (a note says so) and the image itself still is.
- Shared presets carry the full path (and a bookmark) of an extra output's chosen folder; remove or change that output before sharing a preset if the path is private.
- Allowed folders are remembered (up to 200, least recently used dropped first) and opened again at every launch. **Help ▸ Folder Access…** lists them, marks the ones that can't be found ("Not found") or that no longer open and must be allowed again ("Allow again"), and has **Add Folder…** (allow a folder ahead of time, for example the folders your scripts, links or jobs use), **Remove** and **Remove All**; a removed folder is asked for again next time. Remove and Remove All are unavailable while a batch or a job runs (it would lose access to the folders it is writing into). A folder you choose that doesn't contain the one asked for isn't remembered; the question comes back saying so.
- The output folder and watermark images are stored with a bookmark next to the path, so presets, watermark templates and the saved pipeline keep working after a relaunch and follow a file or folder that was moved. When a watermark image can't be opened any more, the editor and the report say *"Couldn't open the watermark image — choose it again"*.
- An interrupted batch's journal keeps bookmarks of the images' folders, of images added on their own (up to 2 000, when their folder couldn't be bookmarked) and of the output folder, so **Resume** opens them again. Before the resumed run is planned, the folder of every image that still can't be read is asked for (*"… to read the images"*). Images in a folder you don't allow (**Cancel**) are listed as *"N files of the interrupted batch couldn't be opened"*; add them again to convert them. Images whose folder the app can read but which are gone are listed as missing.
- Jobs keep their own folder bookmarks (see [Process a folder automatically](#process-a-folder-automatically)).

Outside the sandbox (`swift run`) nothing is asked; bookmarks are still made, so the same settings work in the packaged app. For screenshots, DEBUG builds accept `-debugSimulateSandbox` (ask as if sandboxed) and `-debugShowFolderAccess` (open the Folder Access window).

## Updates

imageconverter can update itself from its GitHub releases. Nothing goes online until you allow it.

- **First launch:** a sheet asks *"Check for updates automatically?"* **Yes** checks now and at every launch; **No** never checks on its own. You are asked once; the answer is the checkbox below.
- **App menu ▸ About imageconverter** has **Check Now**, the checkbox **Check for updates when the app starts** and a status line: *Checking…*, *You're up to date (1.1.0)*, *Version 1.2.0 is available* or what went wrong. Check Now always works. A check at launch stays silent when you're up to date or the check fails.
- **When a newer version is found**, a sheet shows its release notes (as plain text) with **Install and Relaunch** and **Later**. Install first makes sure it can replace the app (see below), then downloads the release's zip and checksum and checks the checksum. A small installer service inside the app (`Contents/XPCServices/io.github.jozeta.imageconverter.installer.xpc`, not sandboxed, so the new app isn't marked as "created by a sandboxed app" and blocked) checks everything again, puts the new app in place of the old one (the old one goes to the Trash), and the app reopens itself.

What is accepted, and when installing is refused:

- Only GitHub's latest release of `jozeta/imageconverter`, tagged `v` + `x.y.z`, newer than the running version (never a downgrade or reinstall), not a draft or prerelease, with the assets `imageconverter-<x.y.z>.zip` and `imageconverter-<x.y.z>.zip.sha256`. The API answer may be at most 1 MB.
- Downloads only over HTTPS from `github.com`, `objects.githubusercontent.com` or `release-assets.githubusercontent.com`, also after redirects; the zip at most 200 MB, the checksum file at most 1 KB. No cookies, cache or stored credentials are used.
- The zip must match its SHA-256, list at most 20,000 entries and 1 GB unpacked (checked before unpacking, and watched while it unpacks: the installer stops once more than that space is actually used or less than 2 GB of disk stays free; what is unpacked must be what the zip lists), and hold exactly one `imageconverter.app` with no link pointing outside it. The app must be signed with the developer's Developer ID (team `6W6TD6P8G3`, identifier `io.github.jozeta.imageconverter`), notarized, not revoked, and have the release's version. Anything else is refused, the download deleted, and the installed app left alone. If Apple's revocation check can't be reached, it says *"Couldn't confirm the update's signature right now. Try again when you're online."*
- Before anything is downloaded: installing is refused while a batch or a job runs (*"Finish the running batch or job first."*, checked again right before the swap), in a build that isn't the packaged app (`swift run`: *"Updates install only in the released app."*; Check Now still works there), and when the app runs from a read-only place (a disk image, or macOS's translocated copy of an app opened where it was downloaded): move it to Applications first. No folder access is asked for: the installer service writes the app's folder (usually Applications) with your own permissions. If you can't write to that folder, the installer says so and you can get the update from the release page instead.
- The installer service accepts requests only from imageconverter itself (signed with the same Developer ID), replaces only the app it is inside, never with an older or the same version, and takes the download only from the app's own temporary folder. The swap never leaves the app's folder: the new app is copied next to the old one under a hidden name and checked again there, the old one is renamed aside, the new one renamed into place, and only then is the old one moved to the Trash. If the new one can't be put in place, the old one is renamed back. Leftovers of an interrupted update are removed the next time.

## Tests

```sh
swift test
swiftlint           # if installed (brew install swiftlint)
```

## License

MIT. See [LICENSE](LICENSE).
