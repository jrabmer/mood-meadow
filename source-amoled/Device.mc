import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Forerunner 165: AMOLED screen, Connect IQ 5.
module Device {

    // Palettes per part of the day:
    // [background, gauge track, gauge fill / accent, main text, pill fill, pill text]
    const THEMES = [
        [0xF8D3B4, 0xFCE9DA, 0xE0703A, 0x5E2F18, 0xFFF6EE, 0x5E2F18], // morning: peach
        [0xBEE3A1, 0xE4F3D6, 0x2E8B4E, 0x1D5A31, 0xF6FCEF, 0x1D5A31], // day: meadow
        [0x6A4C8E, 0x8A70AC, 0xFFB46A, 0xFFF1E2, 0x523873, 0xFFF1E2], // evening: dusk
        [0x15224F, 0x2C3D77, 0x8DB6FF, 0xE6EEFF, 0x24356D, 0xE6EEFF]  // night: navy
    ];

    const COLOR_HEART = 0xE8475F;
    const COLOR_BATTERY_LOW = 0xE8472E;

    // Ring around the picture: color (the pill fill, index into THEMES), width,
    // and how far its middle is outside the picture's edge, on the 390 px design
    const RING = 4;
    const RING_W = 4;
    const RING_OUT = 1;

    // Width and height of the picture in pixels
    const PICTURE_SIZE = PictureList.SIZE;

    // Pills: distance to the screen edge, space at both ends, icon widths,
    // space between icon and text. On the 390 px design, like in the view.
    const PILL_MARGIN = 18;
    const PILL_PAD = 14;
    const ICON_W = 22;
    const STEPS_ICON_W = 22;
    const PILL_ICON_GAP = 6;

    function formatSteps(steps as Number) as String {
        return steps.toString();
    }

    // Buffered bitmaps live in the graphics pool, behind a reference.
    typedef Photo as Graphics.BufferedBitmapReference;

    function createPhoto(size as Number, colors as Brushes) as Photo {
        var palette = [Graphics.COLOR_TRANSPARENT] as Array<Number>;
        palette.addAll(colors);
        return Graphics.createBufferedBitmap({ :width => size, :height => size, :palette => palette });
    }

    // The bitmap to draw into, or null when the system recycled its memory.
    function photoBuffer(photo as Photo) as Graphics.BufferedBitmap? {
        return photo.get() as Graphics.BufferedBitmap?;
    }

    function isRecycled(photo as Photo?) as Boolean {
        if (photo == null) {
            return false;
        }
        var buffer = photoBuffer(photo);
        return buffer == null || !buffer.isCached();
    }

    // How much of a photo is drawn per update, in rows: more trip the watchdog.
    const WORK_PER_UPDATE = 16;
    const WORK_START = 0;

    // What a downloaded photo is drawn with: the colors of its own palette.
    typedef Brushes as Array<Number>;

    function createBrushes(palette as Array<Number>, size as Number) as Brushes {
        var colors = [] as Array<Number>;
        for (var i = 0; i < palette.size(); i++) {
            colors.add(palette[i]);
        }
        return colors;
    }

    // Draws row y of a w x h photo into a round bitmap of size pixels. Each
    // photo pixel becomes a small block; runs of equal color are one rectangle.
    // Returns the work done.
    function drawPhotoRow(dc as Graphics.Dc, y as Number, size as Number, bytes as ByteArray,
                          w as Number, h as Number, colors as Brushes) as Number {
        // Columns of this row whose block center lies inside the circle
        var dy = y + 0.5 - h / 2.0;
        var span = (w * w) / 4.0 - dy * dy;
        if (span <= 0) {
            return 1;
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
                if (runColor < colors.size()) {
                    dc.setColor(colors[runColor], Graphics.COLOR_TRANSPARENT);
                    var left = (runStart * size) / w;
                    var right = (x * size) / w;
                    dc.fillRectangle(left, top, right - left, bottom - top);
                }
                runStart = x;
                runColor = c;
            }
        }
        return 1;
    }

    // 4-bit palette index of pixel i (two pixels per byte, high nibble first).
    function pixel(bytes as ByteArray, i as Number) as Number {
        var b = bytes[i / 2] as Number;
        return (i % 2 == 0) ? (b >> 4) & 0x0F : b & 0x0F;
    }

    // Current Body Battery as the watch's own widget shows it, or null.
    function bodyBattery() as Number? {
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
        return null;
    }
}
