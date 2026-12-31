# Plan: Custom Picture Watch Face for Garmin Forerunner 165

## Instructions for Claude Code

- Work through the phases in order. Do not start Phase 2 until Phase 1 works on the real watch.
- After each step: build, run in the Connect IQ simulator, fix errors, then commit with a short message.
- Some platform limits below are marked **(verify)**. Check them in the Connect IQ API docs or the SDK device files (`~/.Garmin/ConnectIQ/Devices/fr165/compiler.json`) before relying on them, and update this plan if they differ.
- Ask me before adding device targets other than `fr165`, or before choosing a server framework/hosting for Phase 2.

## Goal

A watch face that shows a custom picture plus time and basic stats, using my own images.

- **Phase 1:** Pictures are bundled into the watch face. Each user picks one in the Connect IQ phone app settings. Optional: rotate pictures by time of day.
- **Phase 2:** Users can supply their own picture through a URL. A small server converts it into compact pixel data, and the watch face downloads it in the background via the phone.

## Target device facts (Forerunner 165)

- Round AMOLED, 390 × 390 px, 65,536 colors, touch
- Watch face memory limit: 131,072 bytes (128 KB)
- Background service memory limit: 65,536 bytes (64 KB)
- No Wi-Fi: all network traffic goes through the Garmin Connect app on the phone via Bluetooth

---

## Phase 0 — Setup

1. Check that the Connect IQ SDK is installed (SDK Manager), the `fr165` device is downloaded, and the VS Code Monkey C extension is present. If any is missing, tell me what to install. Don't try to install GUI tools yourself.
2. Generate a developer key if none exists (`openssl genrsa -out developer_key.pem 4096` then `openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem -out developer_key.der -nocrypt`). Store it **outside** the repo and add `*.der`/`*.pem` to `.gitignore`.
3. Create a new Watch Face project (`manifest.xml` type `watchface`, product `fr165`), set the minimum API level to what fr165 supports **(verify)**.
4. Set up a build script (`build.sh`) that runs:
   `monkeyc -d fr165 -f monkey.jungle -o bin/PictureFace.prg -y <path-to-key>`
5. Confirm the empty template builds and runs in the simulator.

## Phase 1 — Built-in pictures

### 1.1 Basic layout
- In `onUpdate(dc)`: clear the screen to black, draw the picture centered in the upper/middle area, then time (large), date, steps, heart rate, and battery.
- Data sources: `System.getClockTime()`, `Time.Gregorian.info()`, `ActivityMonitor.getInfo().steps`, `Activity.getActivityInfo().currentHeartRate` (fall back to the last value from `ActivityMonitor.getHeartRateHistory`), `System.getSystemStats().battery`.
- Respect 12/24h from `System.getDeviceSettings().is24Hour`.
- Keep the text readable on a round screen (nothing important in the outer corners).

### 1.2 Image assets
- Create a `assets/source/` folder for original images and `resources/drawables/` for the processed ones.
- Write a script `tools/prepare_images.py` (Pillow) that:
  - crops/resizes each source image to a fixed size (start with ~180 × 180 px; adjust after testing memory),
  - optionally reduces colors (quantize to e.g. 64 colors) to keep size down,
  - saves PNGs into `resources/drawables/`.
- Register each image in `drawables.xml` as a `<bitmap>`. Try `packingFormat` and `dithering` options and compare memory use **(verify the options available for fr165)**.
- Add 3–4 placeholder images I can later replace with my own.

### 1.3 Picture selection setting
- `resources/settings/properties.xml`: number property `ImageIndex` (default 0) and a number property `ImageMode` (0 = fixed picture, 1 = rotate by time of day).
- `resources/settings/settings.xml`: a list setting for each, with entries from `strings.xml`.
- Load **only the selected bitmap** with `WatchUi.loadResource()`, hold a single reference, and release it when switching.
- Implement `onSettingsChanged()` in the App class: reload the picture and call `WatchUi.requestUpdate()`.

### 1.4 Time-of-day mode (optional)
- If `ImageMode == 1`, choose the image by hour (e.g. morning / day / evening / night) and reload only when the slot changes, not every update.

### 1.5 AMOLED always-on / low-power mode
- Implement `onEnterSleep()` / `onExitSleep()`.
- In low-power mode, **do not draw the picture**. Draw only a thin, dim time display. AMOLED watch faces must keep lit pixels very low and avoid static pixels to prevent burn-in **(verify current rule: ~10% lit pixels, shift position periodically)**. Move the time a few pixels every minute.
- Test with the simulator's low-power mode and its burn-in checker.

### 1.6 Memory and performance check
- Use the simulator's memory viewer (File → View Memory) with the largest image selected. Stay well below the 128 KB limit (aim for < 80%).
- If too high: smaller images, fewer colors, or a different packing format.
- Make sure `onUpdate` doesn't allocate new objects or reload resources on every call.

### 1.7 Test on the real watch
- Build the `.prg`, copy to `GARMIN/APPS` over USB.
- I'll check: picture looks right, settings change the picture from the phone, AOD looks fine, battery drain over a day is reasonable.

### 1.8 Prepare for sharing
- Add friends' watch models to the manifest only after I confirm which ones (ask me).
- Export with `monkeyc -e` to produce an `.iq` file for the Connect IQ Store.
- Write store description text and take simulator screenshots.
- **Only my own images may be included**, no copyrighted art of others.

---

## Phase 2 — Downloaded pictures (experimental)

Watch faces can't use `makeImageRequest`. The plan is: background service → `makeWebRequest` (JSON) → custom server sends pre-converted pixel data → watch face decodes and draws it. Treat this as a spike first.

### 2.0 Proof of concept (do this before anything else in Phase 2)
- Add `Background` and `Communications` permissions to the manifest.
- Create a `(:background)` `ServiceDelegate` that, on a temporal event, calls `Communications.makeWebRequest` on a test JSON URL and passes the result back with `Background.exit()`.
- Register with `Background.registerForTemporalEvent()` (minimum interval 5 minutes).
- Receive the data in `onBackgroundData()` in the App class and store it in `Application.Storage`.
- Confirm it works in the simulator **and** on the real watch with the phone connected.
- Find out the real limits: max `Background.exit()` payload size, max `Application.Storage` value size, max web response size, and whether the background process can write to `Application.Storage` directly **(verify all four)**. Write the findings into this file.
- **Stop and report to me** if it turns out to be infeasible.

### 2.1 Image format
Design a compact format based on the limits found in 2.0. Starting proposal:
- Image size ~100 × 100 px (adjust to the limits).
- 16-color palette per image → 4 bits per pixel → ~5 KB raw for 100 × 100.
- Optional simple run-length encoding.
- Transport as base64 strings in JSON, split into chunks if needed:
  `{ "version": 3, "w": 100, "h": 100, "palette": [0xRRGGBB, ...], "chunk": 0, "chunks": 4, "data": "<base64>" }`

### 2.2 Server
- Ask me which framework and hosting I want before building. Default proposal: Python + FastAPI + Pillow in a Docker container behind my existing HTTPS reverse proxy.
- Endpoints:
  - `GET /image/{id}/meta` → `{ version, w, h, chunks }`
  - `GET /image/{id}/chunk/{n}` → one chunk as above
  - A simple upload page or a source-URL field per `id`, so friends can set their picture
- Conversion: crop to square, resize, quantize to 16 colors, encode, cache the result.
- HTTPS is required (the phone app may refuse plain HTTP).
- Keep it simple: per-user random `id` acting as a token, no accounts.

### 2.3 Watch side
- New settings: string property `ServerUrl` and string property `ImageId`, plus `ImageMode` option 2 = "downloaded picture".
- Background flow: fetch `meta`; if `version` changed, fetch chunks one per background run (or several, if limits allow) and store them.
- Foreground: once all chunks are present, decode once into a `BufferedBitmap` (`Graphics.createBufferedBitmap`, API 4+ **(verify)**), then draw that bitmap in `onUpdate`. Never decode inside `onUpdate`.
- Fallback: until the download is complete, or if it fails, show the selected built-in picture.
- Keep within the 64 KB background memory limit: parse JSON and decode the base64 data in small pieces.

### 2.4 Testing
- Simulator: use its background-event trigger and settings editor.
- Real watch: full flow with the phone connected, then with the phone disconnected (must fall back gracefully), then change the picture on the server and confirm it updates.
- Check battery impact over a day with background events enabled.

---

## Done criteria

- **Phase 1:** On my Forerunner 165 the face shows my chosen built-in picture, time, and stats; the picture can be changed in the phone app; AOD mode is burn-in safe; memory stays comfortably under the limit.
- **Phase 2:** A friend can set an image on my server, enter the server URL and ID in the settings, and within a reasonable time see their own picture on the watch, with built-in pictures as a fallback.

---

## Status and findings

### Phase 0 (done)
- Project scaffolded from the SDK 9.3.0 `watchface/simple` template: `manifest.xml` (type `watchface`, product `fr165`), `monkey.jungle`, `source/`, `resources/`.
- `tools/gen_key.sh` creates the developer key in `~/.garmin-keys/` (outside the repo). `.gitignore` excludes `*.der`, `*.pem` and build output.
- `build.sh` runs `monkeyc -d fr165 -f monkey.jungle -o bin/PictureFace.prg -y <key>`. Key path is set with `CIQ_KEY`, compiler path with `MONKEYC`.
- Verified 2026-12-10 on the Windows PC with SDK 9.3.1 and the `fr165` device files: builds with `./build.sh` in Git Bash (SDK `bin/` on `PATH`) and runs in the simulator.
- `minApiLevel` is set to `5.0.0` provisionally. **(verify)** against `~/.Garmin/ConnectIQ/Devices/fr165/compiler.json`.

### Phase 1 (builds and runs in the simulator; real-watch test pending)
Written in one go without a compiler; it compiled cleanly on the first build with SDK 9.3.1.
- **1.1 Layout** (`source/PictureFaceView.mc`): date at the top, picture in the middle, time (`FONT_NUMBER_MILD`) below it, then steps / heart rate / battery with small drawn icons. Positions are computed in `onLayout` from screen size and the visible glyph extents (font ascent/descent), since the font boxes have a lot of empty padding. Heart rate uses `Activity.getActivityInfo().currentHeartRate`, falling back to the newest valid `ActivityMonitor.getHeartRateHistory` sample. 12/24h follows `is24Hour`; there is no AM/PM marker in 12h mode.
- **1.2 Images**: originals in `assets/source/`. `tools/prepare_images.py` center-crops, resizes, masks the corners to black (`--shape rounded|circle|square`, no alpha needed on a black face) and quantizes (`--colors 64`). It also generates `resources/drawables/pictures.xml`, `resources/strings/picture_strings.xml`, `resources/settings/settings.xml` and `source/PictureList.mc`. **Size is 200 px** (160 looked too small in the simulator; 220 collided with the date). Re-run with `--size` to tune.
  - Bitmap options (checked against SDK 9.3.0 `resources.xsd`): `dithering` = `floyd_steinberg|none`, `packingFormat` = `default|png|jpg|yuv` (API 4.0+), plus `automaticPalette` (default true on 16-bit devices, max 256 colors) and `compress`. The script uses `dithering="none"` (it already dithers) and `packingFormat="default"`. `--packing png|jpg|yuv` mostly shrinks the PRG size; compare memory in the simulator.
  - `tools/make_placeholders.py` draws the 4 original placeholder scenes (morning/day/evening/night).
- **1.3 Settings**: `ImageIndex` and `ImageMode` properties with list settings. Only the selected bitmap is loaded; the old reference is cleared before the new one is loaded. `App.onSettingsChanged()` → `view.loadSettings()` + `requestUpdate()`.
- **1.4 Time of day**: `ImageMode == 1` picks a slot by hour (morning 5–10, day 10–17, evening 17–21, night 21–5). Source files named with `morning`/`day`/`evening`/`night` map to their slot. The picture reloads only when the slot changes.
- **1.5 Always-on**: when `onEnterSleep` has been called and `DeviceSettings.requiresBurnInProtection` is true, only a gray `FONT_NUMBER_MILD` time is drawn, moved to one of 8 offsets (up to ±14 px) each minute. Rules from the SDK docs (verified): at most 10% of pixels lit; on "always active v1" devices no pixel may stay lit longer than ~3–4 minutes.
- **1.6 Memory**: settings, time/date strings, steps, battery and history heart rate are refreshed once a minute (or on wake). Each update only re-reads the live heart rate. A 200×200 image at 8 bpp is about 40 KB, held in the graphics pool rather than the app heap.
- **1.5 changed (Dec 11):** always-on now leaves the screen dark (dark or full face; the full face isn't allowed under the 10% lit-pixel rule).
- **1.5 checked in the simulator (earlier dim-time version):** always-on mode shows only the dim moving time, about 2.4% of pixels lit (limit 10%).
- **1.6 measured in the simulator:** 10.5 KB of 123.9 KB app memory in use, 12.0 KB peak, 0 new allocations per `onUpdate`. All pictures share size and palette, so each costs the same.
- **Redesign (2026-12-10):** picture-style layout, with original colors and drawing: date and large time (`FONT_NUMBER_MEDIUM`) at the top, a 220 px round picture (transparent corners) in the lower left, an energy arc along the left edge (Body Battery via `SensorHistory`, falling back to watch battery), and right-aligned pills for battery, heart rate, steps plus a sun/moon badge. Background and palette change with the time-of-day slot (peach, meadow, dusk, navy). Memory 12.4 KB in the simulator.
- **Body Battery mode (`ImageMode == 2`, now the default):** during the day the picture follows Body Battery: `energetic` (≥ 70), `okay` (35–69) or `tired` (< 35), matched by file name like the time-of-day pictures; from 21:00 to 5:00 the `night` picture shows. Thresholds are `MOOD_HIGH` / `MOOD_LOW` in the view. Three new placeholders (`5_energetic`, `6_okay`, `7_tired`) come from `tools/make_placeholders.py`.
- Launcher icon is now a 54×54 SVG (the fr165 launcher size), so the scaling warning is gone.
- Not done yet: 1.7 real-watch test, 1.8 (needs your answers on extra devices).

### Phase 2: custom picture set (works in the simulator, 2026-12-10, branch `claude/phase2-poc`)
- Design: no periodic downloads. A **Pictures** setting chooses **Standard** (built in) or **Custom (from server)**. Custom downloads a second set of four pictures (energetic, okay, tired, night) once and keeps it on the watch. It downloads again only when the **Picture server URL** or **Picture set name** setting changes. If a download fails (phone offline, server down), it retries every 30 minutes until it works.
- The Picture mode setting (fixed, time of day, Body Battery) works the same for both sets. With the custom set, time of day uses energetic/okay/tired/night for morning/day/evening/night.
- Until the custom pictures have arrived, the standard ones are shown.
- Server: `server/` (FastAPI + Pillow, Dockerfile, README). Pictures live in `/images/<set>/<mood>.<ext>`; `GET /sets/<set>/<mood>.json` returns `{version, w, h, palette[16], data: base64 of 4-bit indexes}`, 96 × 96, about 6.3 KB, cached until the file changes. It runs behind an HTTPS reverse proxy.
- Watch side: `source/DownloadService.mc` (background) fetches the four pictures one after another and writes each to `Application.Storage` ("c0".."c3") itself, so `Background.exit()` only carries a small result. The face decodes the picture it needs 16 rows per update into a 220 px round `BufferedBitmap`.
- **Findings:**
  - The background process can write `Application.Storage` directly (verified in the simulator), so the ~8 KB `Background.exit()` limit only applies per picture response in memory, not to the whole set.
  - `Background.registerForTemporalEvent` throws if the time is less than 5 minutes after the last background run, so the first download can be up to 5 minutes after the setting changes.
  - Decoding 96 × 96 in one `onUpdate` trips the watchdog ("Code Executed Too Long"); 16 rows per update is fine.
  - A buffered bitmap palette whose first entry is `Graphics.COLOR_TRANSPARENT` starts out transparent if it is not cleared; that gives clean round corners (a background-colored corner showed a faint square).
  - App memory with a custom picture shown: about 17.4 KB of 124 KB.
  - The simulator needs Settings → "Use Device HTTPS Requirements" turned off for a local `http://` server. A real watch needs HTTPS.
  - Still to verify on the real watch: the whole flow through the phone, and Storage limits on fr165.

- **Settings simplified (2026-12-11):** the Picture mode and Picture settings are gone. The picture always follows Body Battery (night picture 21:00–5:00); settings are only Pictures (Standard/Custom), server URL and set name. Built-in pictures are four files named energetic/okay/tired/night (same order as the custom set); the morning/day/evening placeholders were removed.

- **Sky background (2026-12-30, picked from four drafts):** a full-screen pixel art sky per part of the day (`resources/drawables/sky_0..3.png`, drawn by `tools/make_sky.py`, original art, at most 9 colors) replaces the plain color. Only the current one is loaded. The date and time area has no stars or clouds.

- **Forerunner 745 (2026-12-30):** added as a third product (`fr745`), `minApiLevel` lowered to 3.3.0. The picture server is unchanged.
  - Facts from `compiler.json`: Connect IQ 3.3.1, 240 x 240 MIP screen, 64 colors, no alpha blending, 96 KB for a watch face, 64 KB for the background process.
  - No graphics pool before Connect IQ 4: the sky, the picture and buffered bitmaps all count towards the 96 KB. Naming the colors in the `<bitmap>` makes the compiler store 2 or 4 bits per pixel, without that the sky alone needs 57 KB.
  - Downloaded photos are mixed from the 64 colors with a 2 x 2 dither (`source-mip/Device.mc`; 4 x 4 matched colors better but looked grainy). Copying runs from prebuilt dither strips keeps this to about 2 updates per photo; pixel by pixel it took 9.
  - No complications before 4.2, so Body Battery comes from `SensorHistory`.
  - No burn-in protection, so the full face stays on in low power mode, updated once a minute. The previous picture stays until a new photo is complete.
  - Look: skies have at most 4 colors, the default pictures have their own flat drawings (`assets/source-fr745/`), and the ring around the picture has its own dark (at night light) color per part of the day. The picture is 130 px and steps from 10000 are shown as `12.3k`, so the pills stay clear of it (3 px at 99999 steps).
  - Measured in the simulator's memory view (limit 91.9 KB): 42.7 KB in use; peak 46.9 KB with standard pictures and 63.0 KB when custom photos change, both including about 3 KB of test code. The version before peaked at about 82 KB in the evening and at night.

### Next steps (updated 2026-12-11)
- Done: the picture server runs, with pictures mounted at `/images`. The image has curl and a Docker health check.
- Watch: upload the new beta `.iq` (Pictures setting), then in the Connect IQ phone app set Pictures = Custom, the server URL and the private set name; confirm the download within ~5 minutes.
- Wear it for a day: pictures switch with Body Battery and at night.
- Later: friends' watch models.
- Standard (built-in) pictures are now always the default pictures from `assets/source/`; private photos come from the server (Custom). `PICTURES=private ./build.sh` still builds photos in from `assets/private/` (not in git) if ever wanted.

- **Store release (2026-12-30):** the public app is "Mood Meadow" with its own app id, because a beta listing can't become public. Same code; `variants/` holds what differs (name, settings) and `store.jungle` / `manifest-store.xml` select it. Settings of the beta are unchanged, since removing a setting can reset the others on an update.
  - No picture server is built into the store app: people enter their own address and code. It contacts a server only with "Custom" selected and both filled in. `server/openapi.json` describes what a server must answer. An unknown code (404) is retried every 6 hours instead of every 30 minutes. It isn't given up for good, because an unreachable server can also be reported as 404 (seen in the simulator).
  - License: MIT (`LICENSE`), mentioned in the privacy policy (`PRIVACY.md`).
  - The release build has no test code (checked in the function list of `PictureFace-745-v2.iq`).
  - Server: `/privacy` serves the privacy page of the server, client IP addresses are no longer logged.
- **Night by sleep time (2026-12-31):** the night picture and night sky follow the sleep time set on the watch. The background process gets its start and end (`registerForSleepEvent` / `registerForWakeEvent`), which needs no new permission. `UserProfile.sleepTime` isn't used: on watches with a sleep schedule it can hold an old value. Without a recent report the night is 21:00 to 5:00.
