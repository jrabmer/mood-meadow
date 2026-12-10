import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Picture + time + date + steps / heart rate / battery.
//
// Memory rules (PLAN.md 1.6):
//  * Only the selected picture is loaded, and only when the selection changes.
//  * Settings, date, steps, battery and the 12/24h flag are refreshed once a
//    minute (or after waking up), not on every per-second update.
class PictureFaceView extends WatchUi.WatchFace {

    // Fonts
    const TIME_FONT = Graphics.FONT_NUMBER_MILD;
    const DATE_FONT = Graphics.FONT_TINY;
    const STAT_FONT = Graphics.FONT_XTINY;
    const AOD_FONT = Graphics.FONT_NUMBER_MILD;

    // Colors
    const COLOR_TIME = Graphics.COLOR_WHITE;
    const COLOR_DATE = Graphics.COLOR_LT_GRAY;
    const COLOR_STAT = Graphics.COLOR_WHITE;
    const COLOR_HEART = 0xFF4060;
    const COLOR_STEPS = 0x60C0FF;
    const COLOR_BATTERY = 0x80E080;
    const COLOR_BATTERY_LOW = 0xFF5030;
    const COLOR_AOD = 0x888888;

    const CENTER = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

    // Always-on mode: the time moves to a different spot every minute so no
    // pixel stays lit for long (AMOLED burn-in protection).
    const AOD_OFFSETS = [
        [0, 0], [14, -10], [-12, 12], [10, 14],
        [-14, -12], [12, 4], [-6, -14], [-4, 10]
    ];

    // Time-of-day slots (indexes into PictureList.SLOTS)
    const SLOT_MORNING = 0;
    const SLOT_DAY = 1;
    const SLOT_EVENING = 2;
    const SLOT_NIGHT = 3;

    // Layout, computed in onLayout()
    private var _cx as Number = 0;
    private var _cy as Number = 0;
    private var _dateY as Number = 0;
    private var _picX as Number = 0;
    private var _picY as Number = 0;
    private var _timeY as Number = 0;
    private var _iconY as Number = 0;
    private var _statY as Number = 0;
    private var _colSteps as Number = 0;
    private var _colHeart as Number = 0;
    private var _colBattery as Number = 0;
    private var _heartTip as Array<Graphics.Point2D> = [];

    // Settings
    private var _imageMode as Number = 0;
    private var _imageIndex as Number = 0;

    // Picture: only one is ever held in memory.
    private var _bitmap as Graphics.BitmapType? = null;
    private var _loadedIndex as Number = -1;

    // State
    private var _lowPower as Boolean = false;
    private var _burnInProtection as Boolean = false;

    // Values refreshed once a minute
    private var _lastMinute as Number = -1;
    private var _is24Hour as Boolean = true;
    private var _timeStr as String = "";
    private var _dateDay as Number = -1;
    private var _dateStr as String = "";
    private var _stepsStr as String = "--";
    private var _battery as Number = 0;
    private var _batteryStr as String = "";
    private var _historyHr as Number? = null;

    function initialize() {
        WatchFace.initialize();
        var ds = System.getDeviceSettings();
        _burnInProtection = (ds has :requiresBurnInProtection) && ds.requiresBurnInProtection;
        loadSettings();
    }

    // Read the settings. Called at start and from App.onSettingsChanged().
    function loadSettings() as Void {
        _imageMode = readNumber("ImageMode", 0);
        _imageIndex = readNumber("ImageIndex", 0);
    }

    private function readNumber(key as String, fallback as Number) as Number {
        var value = Application.Properties.getValue(key);
        if (value instanceof Number) {
            return value;
        }
        return fallback;
    }

    function onLayout(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        _cx = w / 2;
        _cy = h / 2;

        var statH = dc.getFontHeight(STAT_FONT);

        // Font boxes have a lot of empty space above and below the digits,
        // so the layout works with the visible glyph extents instead.
        // Digits fill roughly the lower 3/4 of the ascent.
        var timeAsc = Graphics.getFontAscent(TIME_FONT);
        var timeDesc = Graphics.getFontDescent(TIME_FONT);
        var timeCap = (timeAsc * 0.74).toNumber();
        var dateAsc = Graphics.getFontAscent(DATE_FONT);
        var dateDesc = Graphics.getFontDescent(DATE_FONT);
        var dateCap = (dateAsc * 0.74).toNumber();

        // Bottom: a row of three stats with a small icon above each value.
        _statY = (h * 0.88).toNumber();
        _iconY = _statY - statH / 2 - 6;
        var spacing = (w * 0.2).toNumber();
        _colSteps = _cx - spacing;
        _colHeart = _cx;
        _colBattery = _cx + spacing;

        // Time: digit bottom (baseline) a little above the stat icons.
        // With VCENTER the baseline is at y + (asc - desc) / 2.
        var timeBaseline = _iconY - 14;
        _timeY = timeBaseline - (timeAsc - timeDesc) / 2;
        var timeTop = timeBaseline - timeCap;

        // Picture: as large as it was generated, right above the time.
        _picX = _cx - PictureList.SIZE / 2;
        _picY = timeTop - 8 - PictureList.SIZE;

        // Date: right above the picture.
        var dateBaseline = _picY - 6;
        _dateY = dateBaseline - (dateAsc - dateDesc) / 2;
        if (dateBaseline - dateCap < (h * 0.06).toNumber()) {
            // Not enough room above the picture: put the date over its top edge.
            _dateY += (h * 0.06).toNumber() - (dateBaseline - dateCap);
        }

        // Heart icon: two circles plus this triangle.
        var x = _colHeart;
        var y = _iconY;
        _heartTip = [[x - 8, y], [x + 8, y], [x, y + 9]];
    }

    function onShow() as Void {
        _lastMinute = -1;
    }

    function onUpdate(dc as Dc) as Void {
        var clock = System.getClockTime();
        if (clock.min != _lastMinute) {
            refreshMinute(clock);
        }

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        if (_lowPower && _burnInProtection) {
            drawAlwaysOn(dc, clock);
            return;
        }

        ensurePicture(clock.hour);
        var bitmap = _bitmap;
        if (bitmap != null) {
            dc.drawBitmap(_picX, _picY, bitmap);
        }

        dc.setColor(COLOR_DATE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _dateY, DATE_FONT, _dateStr, CENTER);

        dc.setColor(COLOR_TIME, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _timeY, TIME_FONT, _timeStr, CENTER);

        drawStats(dc);
    }

    // ---- Once-a-minute refresh ------------------------------------------

    private function refreshMinute(clock as System.ClockTime) as Void {
        _lastMinute = clock.min;
        _is24Hour = System.getDeviceSettings().is24Hour;
        _timeStr = formatTime(clock.hour, clock.min);

        var now = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        if (now.day != _dateDay) {
            _dateDay = now.day as Number;
            _dateStr = Lang.format("$1$ $2$ $3$", [now.day_of_week, now.day, now.month]);
        }

        var activity = ActivityMonitor.getInfo();
        var steps = activity.steps;
        _stepsStr = (steps != null) ? steps.toString() : "--";

        _battery = System.getSystemStats().battery.toNumber();
        _batteryStr = _battery.toString() + "%";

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

    private function wantedIndex(hour as Number) as Number {
        var index = (_imageMode == 1) ? PictureList.SLOTS[slotForHour(hour)] : _imageIndex;
        if (index < 0 || index >= PictureList.IDS.size()) {
            index = 0;
        }
        return index;
    }

    // Loads a picture only when the wanted one differs from the loaded one.
    private function ensurePicture(hour as Number) as Void {
        var index = wantedIndex(hour);
        if (index == _loadedIndex && _bitmap != null) {
            return;
        }
        _bitmap = null; // release the old picture before loading the new one
        _bitmap = WatchUi.loadResource(PictureList.IDS[index]) as Graphics.BitmapType;
        _loadedIndex = index;
    }

    // ---- Stats -----------------------------------------------------------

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

    private function drawStats(dc as Dc) as Void {
        // Steps: two small footprints
        dc.setColor(COLOR_STEPS, Graphics.COLOR_TRANSPARENT);
        dc.fillEllipse(_colSteps - 4, _iconY - 1, 3, 5);
        dc.fillEllipse(_colSteps + 4, _iconY + 2, 3, 5);

        // Heart rate: a heart
        dc.setColor(COLOR_HEART, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(_colHeart - 4, _iconY - 2, 4);
        dc.fillCircle(_colHeart + 4, _iconY - 2, 4);
        dc.fillPolygon(_heartTip);

        // Battery: outline, tip and fill level
        var low = _battery <= 15;
        dc.setColor(low ? COLOR_BATTERY_LOW : COLOR_BATTERY, Graphics.COLOR_TRANSPARENT);
        var bx = _colBattery - 10;
        var by = _iconY - 5;
        dc.drawRectangle(bx, by, 18, 11);
        dc.fillRectangle(bx + 18, by + 3, 2, 5);
        var fill = (14 * _battery) / 100;
        if (fill < 1) {
            fill = 1;
        }
        dc.fillRectangle(bx + 2, by + 2, fill, 7);

        // Values
        var hr = heartRate();
        dc.setColor(COLOR_STAT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_colSteps, _statY, STAT_FONT, _stepsStr, CENTER);
        dc.drawText(_colHeart, _statY, STAT_FONT, (hr != null) ? hr.toString() : "--", CENTER);
        dc.drawText(_colBattery, _statY, STAT_FONT, _batteryStr, CENTER);
    }

    // ---- Always-on (low power) mode ---------------------------------------

    // Only a small, dim time that moves every minute. No picture: AMOLED
    // always-on mode allows at most 10% lit pixels and penalizes static ones.
    private function drawAlwaysOn(dc as Dc, clock as System.ClockTime) as Void {
        var offset = AOD_OFFSETS[clock.min % AOD_OFFSETS.size()];
        dc.setColor(COLOR_AOD, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx + offset[0], _cy + offset[1], AOD_FONT, _timeStr, CENTER);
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
