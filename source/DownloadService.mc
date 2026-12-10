import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;

// Phase 2 proof of concept: runs in the background process (64 KB limit) on
// a temporal event, fetches the picture JSON from the ServerUrl setting via
// the phone, and hands it to the foreground with Background.exit().
//
// Expected JSON (see tools/poc_server.py):
//   { "version": 1, "w": 64, "h": 64, "palette": [0xRRGGBB, ...16],
//     "data": "<base64 of 4-bit palette indexes, 2 pixels per byte>" }
(:background)
class DownloadService extends System.ServiceDelegate {

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        var url = Application.Properties.getValue("ServerUrl");
        if (!(url instanceof String) || url.length() == 0) {
            Background.exit({ "error" => -1 });
            return;
        }
        Communications.makeWebRequest(
            url,
            null,
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onReceive)
        );
    }

    function onReceive(code as Number, data as Dictionary or String or Null) as Void {
        if (code == 200 && data instanceof Dictionary) {
            Background.exit(data as Dictionary<String, Application.PropertyValueType>);
        } else {
            Background.exit({ "error" => code });
        }
    }
}
