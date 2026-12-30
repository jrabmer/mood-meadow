import Toybox.Activity;
import Toybox.Complications;
import Toybox.Application.Storage;
import Toybox.StringUtil;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Layout:
//   * date and a large time at the top,
//   * a big round picture in the lower left,
//   * an energy arc hugging the left edge (Body Battery, or watch battery
//     when Body Battery isn't available),
//   * a column of stat "pills" down the right edge: battery, heart rate,
//     steps, and a sun/moon badge for the part of the day.
// The background (a pixel art sky, tools/make_sky.py) and the palette follow
// the time of day.
// Always-on (low power) mode leaves the screen dark.
//
// Memory rules (PLAN.md 1.6):
//  * Only the selected picture is loaded, and only when the selection changes.
//  * Settings, date, steps, battery and the 12/24h flag are refreshed once a
//    minute (or after waking up), not on every per-second update.
class PictureFaceView extends WatchUi.WatchFace {

    // Fonts
    const TIME_FONT = Graphics.FONT_NUMBER_MEDIUM;
    const DATE_FONT = Graphics.FONT_XTINY;
    const PILL_FONT = Graphics.FONT_XTINY;

    const COLOR_HEART = 0xE8475F;
    const COLOR_BATTERY_LOW = 0xE8472E;

    const CENTER = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
    const LEFT = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;

    // Palettes per part of the day:
    // [background, gauge track, gauge fill / accent, main text, pill fill, pill text]
    const THEMES = [
        [0xF8D3B4, 0xFCE9DA, 0xE0703A, 0x5E2F18, 0xFFF6EE, 0x5E2F18], // morning: peach
        [0xBEE3A1, 0xE4F3D6, 0x2E8B4E, 0x1D5A31, 0xF6FCEF, 0x1D5A31], // day: meadow
        [0x6A4C8E, 0x8A70AC, 0xFFB46A, 0xFFF1E2, 0x523873, 0xFFF1E2], // evening: dusk
        [0x15224F, 0x2C3D77, 0x8DB6FF, 0xE6EEFF, 0x24356D, 0xE6EEFF]  // night: navy
    ];
    const T_BG = 0;
    const T_TRACK = 1;
    const T_ACCENT = 2;
    const T_TEXT = 3;
    const T_PILL = 4;
    const T_PILL_TEXT = 5;

    // Sky backgrounds, same order as THEMES. They cover the whole screen.
    const SKIES = [
        Rez.Drawables.Sky0,
        Rez.Drawables.Sky1,
        Rez.Drawables.Sky2,
        Rez.Drawables.Sky3
    ];

    // Time-of-day slots (indexes into THEMES and SKIES)
    const SLOT_MORNING = 0;
    const SLOT_DAY = 1;
    const SLOT_EVENING = 2;
    const SLOT_NIGHT = 3;

    // Picture by Body Battery: >= HIGH energetic, >= LOW okay, else tired.
    const MOOD_HIGH = 70;
    const MOOD_LOW = 35;

    // Energy arc: from 10 o'clock counter-clockwise to 5 o'clock.
    const ARC_START = 150;
    const ARC_SPAN = 150;
    const ARC_WIDTH = 12;

    // Pills
    const PILL_H = 34;
    const PILL_GAP = 9;

    // Vertical gaps (pixels): date to time, time to the first pill (battery).
    const GAP_DATE_TIME = 14;
    const GAP_TIME_PILLS = 12;

    // Layout, computed in onLayout()
    private var _w as Number = 0;
    private var _h as Number = 0;
    private var _cx as Number = 0;
    private var _cy as Number = 0;
    private var _dateY as Number = 0;
    private var _timeY as Number = 0;
    private var _picX as Number = 0;
    private var _picY as Number = 0;
    private var _picCx as Number = 0;
    private var _picR as Number = 0;
    private var _arcR as Number = 0;
    private var _pillY as Array<Number> = [];
    private var _pillRight as Array<Number> = [];

    // Sky background: only the one for the current part of the day is held.
    private var _sky as Graphics.BitmapType? = null;
    private var _skySlot as Number = -1;

    // Settings
    private var _imageSet as Number = 0;   // 0 = standard (built in), 1 = custom (downloaded)

    // Picture: only one is ever held in memory.
    private var _bitmap as Graphics.BitmapType? = null;
    private var _loadedIndex as Number = -1;

    // Custom (downloaded) picture: the one on screen is decoded once into
    // this bitmap, again only when the wanted picture, a download or the
    // background color changes.
    private var _dlBitmap as Graphics.BufferedBitmapReference? = null;
    private var _dlDirty as Boolean = true;
    private var _dlSlot as Number = -1;
    private var _dlWant as Number = -1;    // custom picture last asked for
    // Decoding in progress: spread over several updates, because decoding a
    // large picture in one go trips the watchdog ("code executed too long").
    private var _dlWork as Graphics.BufferedBitmapReference? = null;
    private var _dlBytes as ByteArray? = null;
    private var _dlPalette as Array<Number> = [];
    private var _dlW as Number = 0;
    private var _dlH as Number = 0;
    private var _dlRow as Number = 0;
    const DECODE_ROWS = 16;
    private var _dlRebuildMinute as Number = -1; // minute of the last rebuild, see dropRecycledPhotos()

    // State
    private var _lowPower as Boolean = false;
    private var _burnInProtection as Boolean = false;

    // Values refreshed once a minute
    private var _lastMinute as Number = -1;
    private var _slot as Number = SLOT_DAY;
    private var _is24Hour as Boolean = true;
    private var _timeStr as String = "";
    private var _dateDay as Number = -1;
    private var _dateStr as String = "";
    private var _stepsStr as String = "--";
    private var _battery as Number = 0;
    private var _batteryStr as String = "";
    private var _energy as Number = 0;
    private var _hasBodyBattery as Boolean = false; // a Body Battery value was ever read
    private var _historyHr as Number? = null;

    function initialize() {
        WatchFace.initialize();
        var ds = System.getDeviceSettings();
        _burnInProtection = (ds has :requiresBurnInProtection) && ds.requiresBurnInProtection;
        // Start from the last known Body Battery, so the first frame after a
        // restart doesn't show a different level for a moment.
        var saved = Storage.getValue(KEY_ENERGY);
        if (saved instanceof Number) {
            _energy = saved;
            _hasBodyBattery = true;
        }
        loadSettings();
    }

    const KEY_ENERGY = "bb";

    // Read the settings. Called at start and from App.onSettingsChanged().
    function loadSettings() as Void {
        _imageSet = readNumber("ImageSet", 0);
        _dlDirty = true;
    }

    // Called by the app when a new picture has been downloaded.
    function onDownload() as Void {
        _dlDirty = true;
    }

    private function readNumber(key as String, fallback as Number) as Number {
        var value = Application.Properties.getValue(key);
        if (value instanceof Number) {
            return value;
        }
        return fallback;
    }

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth();
        _h = dc.getHeight();
        _cx = _w / 2;
        _cy = _h / 2;
        var r = _cx;

        // Top: small date, then the big time. Both are placed by their
        // visible glyphs, not the (padded) font boxes.
        var dateAsc = Graphics.getFontAscent(DATE_FONT);
        var dateDesc = Graphics.getFontDescent(DATE_FONT);
        var dateBaseline = (_h * 0.15).toNumber();
        _dateY = dateBaseline - (dateAsc - dateDesc) / 2;

        var timeAsc = Graphics.getFontAscent(TIME_FONT);
        var timeDesc = Graphics.getFontDescent(TIME_FONT);
        var timeCap = (timeAsc * 0.74).toNumber();
        var timeBaseline = dateBaseline + GAP_DATE_TIME + timeCap;
        _timeY = timeBaseline - (timeAsc - timeDesc) / 2;

        // Picture: lower left, its top just under the time.
        var size = PictureList.SIZE;
        _picCx = _cx - (_w * 0.075).toNumber();
        _picY = timeBaseline + 8;
        _picX = _picCx - size / 2;
        _picR = size / 2;

        // Energy arc just outside the picture, inside the screen edge.
        _arcR = r - ARC_WIDTH / 2 - 8;

        // Pills: stacked down the right side, each pushed as far right as the
        // round screen allows at its height.
        var first = timeBaseline + GAP_TIME_PILLS + PILL_H / 2;
        _pillY = [0, 0, 0, 0, 0];
        _pillRight = [0, 0, 0, 0, 0];
        for (var i = 0; i < 5; i++) {
            var y = first + i * (PILL_H + PILL_GAP);
            var dy = (y - _cy).abs() + PILL_H / 2;
            var half = (dy < r) ? Math.sqrt(r * r - dy * dy).toNumber() : 0;
            _pillY[i] = y;
            _pillRight[i] = _cx + half - 18;
        }
    }

    function onShow() as Void {
        _lastMinute = -1;
    }

    function onUpdate(dc as Dc) as Void {
        var clock = System.getClockTime();
        if (clock.min != _lastMinute) {
            refreshMinute(clock);
        }

        if (_lowPower && _burnInProtection) {
            // Always-on: dark screen. The full face can't be shown here,
            // AMOLED always-on mode allows at most 10% lit pixels.
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            return;
        }

        var theme = THEMES[_slot] as Array<Number>;
        dc.setColor(theme[T_BG], theme[T_BG]);
        dc.clear();
        drawSky(dc);
        dc.setAntiAlias(true);

        var bitmap = null;
        var key = moodIndex(clock.hour);
        if (_imageSet == 1) {
            dropRecycledPhotos(clock.min);
            if (_dlDirty || _dlSlot != _slot || key != _dlWant) {
                startDecode(key, theme[T_BG]);
            }
            if (_dlWork != null) {
                decodeRows();
                WatchUi.requestUpdate();
            }
            // While a new photo is being decoded the previous one stays up;
            // right after a start there is none, so the photo is shown as it
            // fills in. The standard picture is only for a missing photo.
            bitmap = (_dlBitmap != null) ? _dlBitmap : _dlWork;
        }
        if (bitmap == null) {
            ensurePicture(key);
            bitmap = _bitmap;
        }
        if (bitmap != null) {
            dc.drawBitmap(_picX, _picY, bitmap);
            // Soft ring around the round picture
            dc.setPenWidth(4);
            dc.setColor(theme[T_PILL], Graphics.COLOR_TRANSPARENT);
            dc.drawCircle(_picCx, _picY + _picR, _picR + 1);
            dc.setPenWidth(1);
        }

        // After the picture: the two overlap a little at the lower left, and
        // the arc must stay fully visible.
        drawEnergyArc(dc, theme);

        dc.setColor(theme[T_ACCENT], Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _dateY, DATE_FONT, _dateStr, CENTER);
        dc.setColor(theme[T_TEXT], Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _timeY, TIME_FONT, _timeStr, CENTER);

        drawPills(dc, theme);
    }

    // ---- Once-a-minute refresh ------------------------------------------

    private function refreshMinute(clock as System.ClockTime) as Void {
        _lastMinute = clock.min;
        _slot = slotForHour(clock.hour);
        _is24Hour = System.getDeviceSettings().is24Hour;
        _timeStr = formatTime(clock.hour, clock.min);

        var now = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        if (now.day != _dateDay) {
            _dateDay = now.day as Number;
            _dateStr = Lang.format("$1$ $2$ $3$", [now.day_of_week, now.day, now.month]).toUpper();
        }

        var activity = ActivityMonitor.getInfo();
        var steps = activity.steps;
        _stepsStr = (steps != null) ? steps.toString() : "--";

        _battery = System.getSystemStats().battery.toNumber();
        _batteryStr = _battery.toString() + "%";

        // Body Battery; if the watch has no value right now, keep the last
        // one. The watch battery is only used when Body Battery never worked.
        var bb = bodyBattery();
        if (bb != null) {
            if (bb != _energy || !_hasBodyBattery) {
                Storage.setValue(KEY_ENERGY, bb);
            }
            _energy = bb;
            _hasBodyBattery = true;
        } else if (!_hasBodyBattery) {
            _energy = _battery;
        }

        _historyHr = lastHeartRateFromHistory();
    }

    private function formatTime(hour as Number, min as Number) as String {
        if (_is24Hour) {
            return hour.format("%02d") + ":" + min.format("%02d");
        }
        var h = hour % 12;
        if (h == 0) {
            h = 12;
        }
        return h.toString() + ":" + min.format("%02d");
    }

    // ---- Background ------------------------------------------------------

    // Loads a sky only when the part of the day changes.
    private function drawSky(dc as Dc) as Void {
        if (_sky == null || _skySlot != _slot) {
            _sky = null; // release the old sky before loading the new one
            _sky = WatchUi.loadResource(SKIES[_slot]) as Graphics.BitmapType;
            _skySlot = _slot;
        }
        var sky = _sky;
        if (sky != null) {
            dc.drawBitmap(0, 0, sky);
        }
    }

    // ---- Picture ---------------------------------------------------------

    private function slotForHour(hour as Number) as Number {
        if (hour >= 5 && hour < 10) {
            return SLOT_MORNING;
        } else if (hour >= 10 && hour < 17) {
            return SLOT_DAY;
        } else if (hour >= 17 && hour < 21) {
            return SLOT_EVENING;
        }
        return SLOT_NIGHT;
    }

    // Picture 0 energetic, 1 okay, 2 tired, 3 night: the night picture from
    // 21:00 to 5:00, otherwise by Body Battery. Same order for the built-in
    // pictures (PictureList.IDS) and the downloaded ones ("c0".."c3").
    private function moodIndex(hour as Number) as Number {
        if (slotForHour(hour) == SLOT_NIGHT) {
            return 3;
        }
        if (_energy >= MOOD_HIGH) {
            return 0;
        } else if (_energy >= MOOD_LOW) {
            return 1;
        }
        return 2;
    }

    // Loads a picture only when the wanted one differs from the loaded one.
    private function ensurePicture(index as Number) as Void {
        if (index >= PictureList.IDS.size()) {
            index = 0;
        }
        if (index == _loadedIndex && _bitmap != null) {
            return;
        }
        _bitmap = null; // release the old picture before loading the new one
        _bitmap = WatchUi.loadResource(PictureList.IDS[index]) as Graphics.BitmapType;
        _loadedIndex = index;
    }

    // ---- Downloaded picture (Phase 2 proof of concept) --------------------

    // Turns the stored JSON (w, h, 16-color palette, base64 4-bit pixels)
    // into a round bitmap of PictureList.SIZE pixels. Each source pixel
    // becomes a small block; runs of equal color are drawn as one rectangle.
    // startDecode() prepares, decodeRows() draws DECODE_ROWS rows per update.
    private function startDecode(key as Number, bg as Number) as Void {
        _dlDirty = false;
        _dlSlot = _slot;
        _dlWork = null;
        _dlBytes = null;
        _dlWant = key;
        var stored = Storage.getValue("c" + key);
        if (!(stored instanceof Dictionary)) {
            _dlBitmap = null;
            return;
        }
        var w = stored.get("w");
        var h = stored.get("h");
        var palette = stored.get("palette");
        var data = stored.get("data");
        if (!(w instanceof Number) || !(h instanceof Number) || !(palette instanceof Array)
                || !(data instanceof String) || w <= 0 || h <= 0) {
            _dlBitmap = null;
            return;
        }
        var bytes = StringUtil.convertEncodedString(data, {
            :fromRepresentation => StringUtil.REPRESENTATION_STRING_BASE64,
            :toRepresentation => StringUtil.REPRESENTATION_BYTE_ARRAY
        }) as ByteArray;
        if (bytes.size() * 2 < w * h) {
            _dlBitmap = null;
            return;
        }

        var size = PictureList.SIZE;
        var colors = [Graphics.COLOR_TRANSPARENT] as Array<Number>;
        _dlPalette = [] as Array<Number>;
        for (var i = 0; i < palette.size(); i++) {
            colors.add(palette[i] as Number);
            _dlPalette.add(palette[i] as Number);
        }
        var ref = Graphics.createBufferedBitmap({ :width => size, :height => size, :palette => colors });
        // Not cleared: a new bitmap starts as palette entry 0, transparent,
        // so the corners show the face background exactly.
        _dlWork = ref;
        _dlBytes = bytes;
        _dlW = w;
        _dlH = h;
        _dlRow = 0;
    }

    // The system can recycle the memory of a decoded photo; it would then be
    // drawn empty. Forget such a photo and decode it again. At most once a
    // minute, so a watch short of graphics memory doesn't decode all the time.
    private function dropRecycledPhotos(minute as Number) as Void {
        if (minute == _dlRebuildMinute) {
            return;
        }
        var shownLost = isRecycled(_dlBitmap);
        var workLost = isRecycled(_dlWork);
        if (shownLost) {
            _dlBitmap = null;
        }
        if (workLost || (shownLost && _dlWork == null)) {
            _dlDirty = true;
        }
        if (shownLost || workLost) {
            System.println("photo memory recycled");
            _dlRebuildMinute = minute;
        }
    }

    private function isRecycled(ref as Graphics.BufferedBitmapReference?) as Boolean {
        if (ref == null) {
            return false;
        }
        var buffer = ref.get() as Graphics.BufferedBitmap?;
        return buffer == null || !buffer.isCached();
    }

    private function decodeRows() as Void {
        var ref = _dlWork;
        var bytes = _dlBytes;
        if (ref == null || bytes == null) {
            return;
        }
        var w = _dlW;
        var h = _dlH;
        var size = PictureList.SIZE;
        var palette = _dlPalette;
        var buffer = ref.get() as Graphics.BufferedBitmap?;
        if (buffer == null) {
            // Recycled while half drawn: start over on the next update.
            _dlWork = null;
            _dlBytes = null;
            _dlDirty = true;
            return;
        }
        var bdc = buffer.getDc();
        var r2 = (w * w) / 4.0;
        var last = _dlRow + DECODE_ROWS;
        if (last > h) {
            last = h;
        }
        for (var y = _dlRow; y < last; y++) {
            // Columns of this row whose block center lies inside the circle
            var dy = y + 0.5 - h / 2.0;
            var span = r2 - dy * dy;
            if (span <= 0) {
                continue;
            }
            var half = Math.sqrt(span);
            var x0 = (w / 2.0 - half + 0.5).toNumber();
            var x1 = (w / 2.0 + half - 0.5).toNumber();
            if (x0 < 0) { x0 = 0; }
            if (x1 > w - 1) { x1 = w - 1; }
            var top = (y * size) / h;
            var bottom = ((y + 1) * size) / h;
            var runStart = x0;
            var runColor = pixel(bytes, y * w + x0);
            for (var x = x0 + 1; x <= x1 + 1; x++) {
                var c = (x <= x1) ? pixel(bytes, y * w + x) : -1;
                if (c != runColor) {
                    if (runColor < palette.size()) {
                        bdc.setColor(palette[runColor], Graphics.COLOR_TRANSPARENT);
                        var left = (runStart * size) / w;
                        var right = (x * size) / w;
                        bdc.fillRectangle(left, top, right - left, bottom - top);
                    }
                    runStart = x;
                    runColor = c;
                }
            }
        }
        _dlRow = last;
        if (_dlRow >= h) {
            _dlBitmap = ref;
            _dlWork = null;
            _dlBytes = null;
            // The standard picture isn't needed any more: free its memory.
            _bitmap = null;
            _loadedIndex = -1;
        }
    }

    // 4-bit palette index of pixel i (two pixels per byte, high nibble first).
    private function pixel(bytes as ByteArray, i as Number) as Number {
        var b = bytes[i / 2] as Number;
        return (i % 2 == 0) ? (b >> 4) & 0x0F : b & 0x0F;
    }

    // ---- Data ------------------------------------------------------------

    // Current Body Battery: the same value the watch's own widget shows
    // (complication), else the newest sample in the history that has a value.
    private function bodyBattery() as Number? {
        if (Toybox has :Complications) {
            try {
                var c = Complications.getComplication(
                    new Complications.Id(Complications.COMPLICATION_TYPE_BODY_BATTERY));
                var v = c.value;
                if (v instanceof Number) {
                    return v;
                } else if (v instanceof Float) {
                    return v.toNumber();
                }
            } catch (e) {
                // Not available on this watch: use the history.
            }
        }
        if ((Toybox has :SensorHistory) && (SensorHistory has :getBodyBatteryHistory)) {
            var it = SensorHistory.getBodyBatteryHistory({ :period => 10 });
            var sample = it.next();
            while (sample != null) {
                if (sample.data != null) {
                    return (sample.data as Numeric).toNumber();
                }
                sample = it.next();
            }
        }
        return null;
    }

    private function lastHeartRateFromHistory() as Number? {
        if (ActivityMonitor has :getHeartRateHistory) {
            var sample = ActivityMonitor.getHeartRateHistory(1, true).next();
            if (sample != null && sample.heartRate != ActivityMonitor.INVALID_HR_SAMPLE) {
                return sample.heartRate;
            }
        }
        return null;
    }

    private function heartRate() as Number? {
        var info = Activity.getActivityInfo();
        if (info != null) {
            var hr = info.currentHeartRate;
            if (hr != null) {
                return hr;
            }
        }
        return _historyHr;
    }

    // ---- Drawing -----------------------------------------------------------

    private function drawEnergyArc(dc as Dc, theme as Array<Number>) as Void {
        dc.setPenWidth(ARC_WIDTH);
        var start = ARC_START;
        var end = ARC_START + ARC_SPAN;
        dc.setColor(theme[T_TRACK], Graphics.COLOR_TRANSPARENT);
        dc.drawArc(_cx, _cy, _arcR, Graphics.ARC_COUNTER_CLOCKWISE, start, end);
        arcCap(dc, start);
        arcCap(dc, end);

        // Fill grows from the bottom end upwards.
        var level = _energy;
        if (level < 0) {
            level = 0;
        } else if (level > 100) {
            level = 100;
        }
        dc.setColor(theme[T_ACCENT], Graphics.COLOR_TRANSPARENT);
        if (level > 0) {
            var fillStart = end - (ARC_SPAN * level) / 100;
            if (fillStart < end) {
                dc.drawArc(_cx, _cy, _arcR, Graphics.ARC_COUNTER_CLOCKWISE, fillStart, end);
            }
            arcCap(dc, fillStart);
            arcCap(dc, end);
        }
        dc.setPenWidth(1);
    }

    // Round end of the arc at the given angle (degrees, 0 = 3 o'clock, CCW).
    private function arcCap(dc as Dc, deg as Number) as Void {
        var rad = Math.toRadians(deg);
        var x = _cx + (_arcR * Math.cos(rad)).toNumber();
        var y = _cy - (_arcR * Math.sin(rad)).toNumber();
        dc.fillCircle(x, y, ARC_WIDTH / 2);
    }

    private function drawPills(dc as Dc, theme as Array<Number>) as Void {
        var hr = heartRate();
        var low = _battery <= 15;
        pill(dc, theme, 0, _batteryStr, :battery, low ? COLOR_BATTERY_LOW : theme[T_ACCENT]);
        pill(dc, theme, 1, (hr != null) ? hr.toString() : "--", :heart, COLOR_HEART);
        pill(dc, theme, 2, _stepsStr, :steps, theme[T_ACCENT]);
        badge(dc, theme, 3);
    }

    // A rounded pill, right-aligned to the screen edge: [icon] value
    private function pill(dc as Dc, theme as Array<Number>, row as Number, text as String,
                          icon as Symbol, iconColor as Number) as Void {
        var textW = dc.getTextWidthInPixels(text, PILL_FONT);
        var w = 14 + 22 + 6 + textW + 14;
        var right = _pillRight[row];
        var x = right - w;
        var y = _pillY[row];
        dc.setColor(theme[T_PILL], Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, y - PILL_H / 2, w, PILL_H, PILL_H / 2);

        var ix = x + 14 + 11;
        dc.setColor(iconColor, Graphics.COLOR_TRANSPARENT);
        if (icon == :battery) {
            drawBatteryIcon(dc, ix, y);
        } else if (icon == :heart) {
            drawHeartIcon(dc, ix, y);
        } else {
            drawStepsIcon(dc, ix, y);
        }

        dc.setColor(theme[T_PILL_TEXT], Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + 14 + 22 + 6, y, PILL_FONT, text, LEFT);
    }

    // Round badge with a sun (day) or moon (night).
    private function badge(dc as Dc, theme as Array<Number>, row as Number) as Void {
        var rad = PILL_H / 2 + 2;
        var x = _pillRight[row] - rad;
        var y = _pillY[row];
        dc.setColor(theme[T_PILL], Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, rad);
        dc.setColor(theme[T_ACCENT], Graphics.COLOR_TRANSPARENT);
        if (_slot == SLOT_NIGHT || _slot == SLOT_EVENING) {
            dc.fillCircle(x, y, 9);
            dc.setColor(theme[T_PILL], Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + 5, y - 4, 8);
        } else {
            dc.fillCircle(x, y, 6);
            dc.setPenWidth(2);
            for (var i = 0; i < 8; i++) {
                var a = Math.toRadians(i * 45);
                var c = Math.cos(a);
                var s = Math.sin(a);
                dc.drawLine(x + (9 * c).toNumber(), y + (9 * s).toNumber(),
                            x + (13 * c).toNumber(), y + (13 * s).toNumber());
            }
            dc.setPenWidth(1);
        }
    }

    private function drawBatteryIcon(dc as Dc, x as Number, y as Number) as Void {
        var bx = x - 11;
        var by = y - 6;
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(bx, by, 19, 12, 3);
        dc.setPenWidth(1);
        dc.fillRectangle(bx + 19, by + 4, 3, 4);
        var fill = (15 * _battery) / 100;
        if (fill < 2) {
            fill = 2;
        }
        dc.fillRectangle(bx + 2, by + 2, fill, 8);
    }

    private function drawHeartIcon(dc as Dc, x as Number, y as Number) as Void {
        dc.fillCircle(x - 5, y - 3, 5);
        dc.fillCircle(x + 5, y - 3, 5);
        dc.fillPolygon([[x - 10, y - 1], [x + 10, y - 1], [x, y + 9]]);
    }

    private function drawStepsIcon(dc as Dc, x as Number, y as Number) as Void {
        dc.fillEllipse(x - 5, y - 2, 4, 6);
        dc.fillCircle(x - 5, y + 6, 2);
        dc.fillEllipse(x + 5, y - 5, 4, 6);
        dc.fillCircle(x + 5, y + 3, 2);
    }

    // ---- Sleep / wake --------------------------------------------------------

    function onHide() as Void {
    }

    // The user looked at the watch: full face, refresh the stats now.
    function onExitSleep() as Void {
        _lowPower = false;
        _lastMinute = -1;
        WatchUi.requestUpdate();
    }

    // Going to low power (always-on display on AMOLED).
    function onEnterSleep() as Void {
        _lowPower = true;
        WatchUi.requestUpdate();
    }

}
