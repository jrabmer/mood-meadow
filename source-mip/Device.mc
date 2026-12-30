import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Forerunner 745: memory-in-pixel screen with 64 colors (each of red, green
// and blue is 00, 55, AA or FF), Connect IQ 3.3.
module Device {

    // Palettes per part of the day, only colors the screen has:
    // [background, gauge track, gauge fill / accent, main text, pill fill, pill text,
    //  ring around the picture]
    const THEMES = [
        [0xFFAAAA, 0xFFFFFF, 0xAA5500, 0x550000, 0xFFFFFF, 0x550000, 0x550000], // morning: peach
        [0xAAFFAA, 0xFFFFFF, 0x005555, 0x005500, 0xFFFFFF, 0x005500, 0x005500], // day: meadow
        [0x5555AA, 0xAAAAFF, 0xFFAA55, 0xFFFFFF, 0x550055, 0xFFFFFF, 0x000055], // evening: dusk
        [0x000055, 0x5555AA, 0x55AAFF, 0xFFFFFF, 0x0055AA, 0xFFFFFF, 0x55AAFF]  // night: navy
    ];

    const COLOR_HEART = 0xFF0055;
    const COLOR_BATTERY_LOW = 0xFF0000;

    // Ring around the picture. Its color (index into THEMES) stands out from
    // the sky and from the pictures' edges: with these few colors the pill fill
    // or the accent can be nearly the same as one of them. Width, and how far
    // its middle is outside the picture's edge, on the 390 px design.
    const RING = 6;
    const RING_W = 5;
    const RING_OUT = 0;

    // Width and height of the picture in pixels, a little less than on the
    // 390 px design so that the steps fit beside it.
    const PICTURE_SIZE = PictureList.SIZE_745;

    // Pills: distance to the screen edge, space at both ends, icon widths,
    // space between icon and text. On the 390 px design, like in the view.
    const PILL_MARGIN = 6;
    const PILL_PAD = 8;
    const ICON_W = 22;
    const STEPS_ICON_W = 16;
    const PILL_ICON_GAP = 5;

    // Five digits don't fit beside the picture: 12345 is shown as 12.3k.
    function formatSteps(steps as Number) as String {
        if (steps < 10000) {
            return steps.toString();
        }
        if (steps < 100000) {
            return (steps / 1000) + "." + (steps % 1000) / 100 + "k";
        }
        return (steps / 1000) + "k";
    }

    // Connect IQ 3 has no graphics pool: buffered bitmaps are ordinary objects
    // in the app's own memory, and are never recycled.
    typedef Photo as Graphics.BufferedBitmap;

    function createPhoto(size as Number, brushes as Brushes) as Photo {
        return new Graphics.BufferedBitmap({
            :width => size, :height => size, :palette => brushes.getPalette()
        });
    }

    function photoBuffer(photo as Photo) as Graphics.BufferedBitmap? {
        return photo;
    }

    function isRecycled(photo as Photo?) as Boolean {
        return false;
    }

    // How much of a photo is drawn per update, in roughly the steps the
    // watchdog counts. It stops the app at 240000 per update; the rest is
    // left for the other drawing and as a margin. createBrushes() takes
    // WORK_START of them in the first update.
    const WORK_PER_UPDATE = 130000;
    const WORK_START = 60000;

    // Most colors a decoded photo has besides transparent: 4 bits per pixel, so
    // the photo on screen and the next one being decoded fit into memory
    // together with the sky.
    const MAX_COLORS = 15;

    // The screen has few of a photo's colors, so they are mixed from pixels of
    // two or more colors it does have. This bitmap has a strip per palette
    // color with its mix, as wide as the photo. Copying parts of the strips is
    // much faster than drawing the photo pixel by pixel.
    typedef Brushes as Graphics.BufferedBitmap;

    // Height of a strip: the mix repeats every 2 rows, and one more row lets
    // a block of 2 rows start on the second of them.
    const STRIP_H = 3;

    function createBrushes(palette as Array<Number>, size as Number) as Brushes {
        var colors = mixColors(palette);
        var entries = [Graphics.COLOR_TRANSPARENT] as Array<Number>;
        for (var i = 0; i < colors.size(); i++) {
            if (entries.indexOf(colors[i]) < 0) {
                entries.add(colors[i]);
            }
        }
        var height = palette.size() * STRIP_H;
        // The first 2 columns, then copies of them
        var tile = new Graphics.BufferedBitmap({ :width => 2, :height => height, :palette => entries });
        var dc = tile.getDc();
        for (var y = 0; y < height; y++) {
            var from = (y / STRIP_H) * 4 + ((y % STRIP_H) % 2) * 2;
            for (var x = 0; x < 2; x++) {
                dc.setColor(colors[from + x], Graphics.COLOR_TRANSPARENT);
                dc.drawPoint(x, y);
            }
        }
        var strips = new Graphics.BufferedBitmap({ :width => size, :height => height, :palette => entries });
        dc = strips.getDc();
        for (var x = 0; x < size; x += 2) {
            dc.drawBitmap(x, 0, tile);
        }
        return strips;
    }

    // Order in which the pixels of a 2 x 2 block turn to the brighter color.
    // Larger blocks match colors better, but look grainy.
    const DITHER = [0, 2, 3, 1];

    // 4 entries per palette color: what to draw at each place of a 2 x 2 block.
    function mixColors(palette as Array<Number>) as Array<Number> {
        var colors = new Array<Number>[palette.size() * 4];
        var used = {} as Dictionary<Number, Number>; // color => how often
        for (var i = 0; i < colors.size(); i++) {
            var rgb = palette[i / 4];
            var limit = DITHER[i % 4] * 85 + 42; // of 85 * 4
            var color = 0;
            for (var shift = 16; shift >= 0; shift -= 8) {
                var v = (rgb >> shift) & 0xFF;
                var level = v / 85;
                if ((v % 85) * 4 > limit) {
                    level++;
                }
                color |= (level * 85) << shift;
            }
            colors[i] = color;
            var n = used.get(color);
            used.put(color, (n == null) ? 1 : n + 1);
        }
        if (used.size() > MAX_COLORS) {
            keepMostUsed(colors, used);
        }
        return colors;
    }

    // Replaces all but the MAX_COLORS most used colors by the most similar of
    // those.
    function keepMostUsed(colors as Array<Number>, used as Dictionary<Number, Number>) as Void {
        var kept = [] as Array<Number>;
        var replace = {} as Dictionary<Number, Number>;
        for (var n = 0; n < MAX_COLORS; n++) {
            var keys = used.keys() as Array<Number>;
            var best = keys[0];
            var bestCount = 0;
            for (var i = 0; i < keys.size(); i++) {
                var count = used.get(keys[i]) as Number;
                if (count > bestCount) {
                    best = keys[i];
                    bestCount = count;
                }
            }
            kept.add(best);
            replace.put(best, best);
            used.remove(best);
        }
        var rare = used.keys() as Array<Number>;
        for (var i = 0; i < rare.size(); i++) {
            var color = rare[i];
            var best = 0;
            var bestDistance = 0x7FFFFFFF;
            for (var k = 0; k < kept.size(); k++) {
                var other = kept[k];
                var r = (color >> 16) - (other >> 16);
                var g = ((color >> 8) & 0xFF) - ((other >> 8) & 0xFF);
                var b = (color & 0xFF) - (other & 0xFF);
                var distance = r * r + g * g + b * b;
                if (distance < bestDistance) {
                    best = other;
                    bestDistance = distance;
                }
            }
            replace.put(color, best);
        }
        for (var i = 0; i < colors.size(); i++) {
            colors[i] = replace.get(colors[i]) as Number;
        }
    }

    // Draws row y of a w x h photo into a round bitmap of size pixels. Each
    // photo pixel becomes a small block; runs of equal color are one copy.
    // Returns the work done, see WORK_PER_UPDATE.
    function drawPhotoRow(dc as Graphics.Dc, y as Number, size as Number, bytes as ByteArray,
                          w as Number, h as Number, brushes as Brushes) as Number {
        // Columns of this row whose block center lies inside the circle
        var dy = y + 0.5 - h / 2.0;
        var span = (w * w) / 4.0 - dy * dy;
        if (span <= 0) {
            return 1;
        }
        var half = Math.sqrt(span);
        var x = (w / 2.0 - half + 0.5).toNumber();
        var end = (w / 2.0 + half + 0.5).toNumber(); // first one outside
        var top = (y * size) / h;
        var height = ((y + 1) * size) / h - top;
        var stripTop = top - top % 2;
        var row = y * w;
        var work = 100 + (end - x) * 12;

        var left = (x * size) / w;
        var color = -1;
        while (x < end) {
            // Two pixels per byte, high nibble first
            var i = row + x;
            var b = bytes[i >> 1];
            if ((i & 1) == 0) {
                if (b == color * 17) {
                    x += 2; // both pixels continue the run
                    continue;
                }
                b >>= 4;
            } else {
                b &= 0x0F;
            }
            if (b != color) {
                if (color >= 0) {
                    var right = (x * size) / w;
                    dc.setClip(left, top, right - left, height);
                    dc.drawBitmap(0, stripTop - color * STRIP_H, brushes);
                    left = right;
                    work += 60;
                }
                color = b;
            }
            x++;
        }
        dc.setClip(left, top, (end * size) / w - left, height);
        dc.drawBitmap(0, stripTop - color * STRIP_H, brushes);
        return work;
    }

    // No complications before Connect IQ 4.2: the view uses the history.
    function bodyBattery() as Number? {
        return null;
    }
}
