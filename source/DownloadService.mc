import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// Downloads the custom picture set once (see PictureFaceApp.scheduleDownload).
// It also notes when the sleep time set on the watch begins and ends.
// Runs in the background process (64 KB limit). The four pictures are
// fetched one after another and each is stored right away, so only one
// picture (~6 KB of JSON) is in memory at a time and Background.exit()
// only carries a small result.
//
// URL of picture n: <ServerUrl>/sets/<SetId>/<MOODS[n]>.json
// Each response (see server/app.py):
//   { "version": 1, "w": 96, "h": 96, "palette": [0xRRGGBB, ...16],
//     "data": "<base64 of 4-bit palette indexes, 2 pixels per byte>" }
(:background)
class DownloadService extends System.ServiceDelegate {

    const MOODS = ["energetic", "okay", "tired", "night"];

    private var _base as String = "";
    private var _next as Number = 0;

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        _base = PictureFaceApp.setUrl();
        System.println("download start: " + _base);
        if (_base.length() == 0) {
            Background.exit({ "error" => -1 });
            return;
        }
        _next = 0;
        fetch();
    }

    // The sleep and wake times set on the watch.
    function onSleepTime() as Void {
        saveSleep(1);
    }

    function onWakeTime() as Void {
        saveSleep(-1);
    }

    // Saved here too, not only sent to the face, which may not be running.
    private function saveSleep(sign as Number) as Void {
        Storage.setValue(PictureFaceApp.KEY_SLEEP, sign * Time.now().value());
        Background.exit({ "sleep" => sign });
    }

    private function fetch() as Void {
        Communications.makeWebRequest(
            _base + "/" + MOODS[_next] + ".json",
            null,
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onReceive)
        );
    }

    function onReceive(code as Number, data as Dictionary or String or Null) as Void {
        System.println("picture " + _next + ": " + code);
        if (code != 200 || !(data instanceof Dictionary)) {
            Background.exit({ "error" => code, "picture" => _next });
            return;
        }
        Storage.setValue("c" + _next, data as Dictionary<String, Application.PropertyValueType>);
        _next++;
        if (_next < MOODS.size()) {
            fetch();
        } else {
            Background.exit({ "done" => _base });
        }
    }
}
