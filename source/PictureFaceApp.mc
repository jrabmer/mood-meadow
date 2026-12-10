import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// The app class also runs in the background process (for the download
// service), so it is marked (:background) and must stay small.
(:background)
class PictureFaceApp extends Application.AppBase {

    // Storage: "c0".."c3" hold the custom pictures (energetic, okay, tired,
    // night); KEY_SET is the set URL they were downloaded from, so they are
    // only downloaded again when the settings point somewhere else.
    static const KEY_SET = "cSet";
    static const KEY_STATUS = "cStatus"; // last result: 200, or the error code
    const RETRY_SECONDS = 30 * 60;

    private var _view as PictureFaceView?;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
    }

    function onStop(state as Dictionary?) as Void {
    }

    // <ServerUrl>/sets/<SetId>, or "" when no server is set.
    static function setUrl() as String {
        var url = Application.Properties.getValue("ServerUrl");
        var id = Application.Properties.getValue("SetId");
        if (!(url instanceof String) || url.length() == 0) {
            return "";
        }
        if (url.substring(url.length() - 1, url.length()).equals("/")) {
            url = url.substring(0, url.length() - 1) as String;
        }
        if (!(id instanceof String) || id.length() == 0) {
            id = "default";
        }
        return url + "/sets/" + id;
    }

    (:typecheck(disableBackgroundCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        scheduleDownload();
        var view = new PictureFaceView();
        _view = view;
        return [ view ];
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [ new DownloadService() ];
    }

    // One download when "Custom" pictures are selected and the set on the
    // watch is missing or came from another URL. Nothing runs periodically.
    (:typecheck(disableBackgroundCheck))
    function scheduleDownload() as Void {
        if (!(Toybox has :Background)) {
            return;
        }
        var set = Application.Properties.getValue("ImageSet");
        var url = setUrl();
        var have = Storage.getValue(KEY_SET);
        if (set == 1 && url.length() > 0 && !url.equals(have)) {
            // As soon as possible, but Connect IQ refuses a time less than
            // 5 minutes after the previous background run.
            var when = Time.now();
            var last = Background.getLastTemporalEventTime();
            if (last != null) {
                var allowed = last.add(new Time.Duration(5 * 60));
                if (allowed.greaterThan(when)) {
                    when = allowed;
                }
            }
            try {
                Background.registerForTemporalEvent(when);
            } catch (e) {
                // Leave it to the next settings change or app start.
            }
        } else {
            Background.deleteTemporalEvent();
        }
    }

    // Result of the background download, delivered to the foreground.
    (:typecheck(disableBackgroundCheck))
    function onBackgroundData(data as Application.PersistableType) as Void {
        var ok = false;
        if (data instanceof Dictionary) {
            var done = data.get("done");
            if (done != null) {
                Storage.setValue(KEY_SET, done as String);
                Storage.setValue(KEY_STATUS, 200);
                ok = true;
            } else {
                Storage.setValue(KEY_STATUS, data.get("error") as Number);
            }
        }
        if (ok) {
            Background.deleteTemporalEvent();
        } else {
            // Phone offline, server down, ...: try again in 30 minutes.
            try {
                Background.registerForTemporalEvent(Time.now().add(new Time.Duration(RETRY_SECONDS)));
            } catch (e) {
            }
        }
        var view = _view;
        if (view != null) {
            view.onDownload();
        }
        WatchUi.requestUpdate();
    }

    // Settings were changed in the Connect IQ phone app: re-read them.
    // The view swaps the picture on its next update.
    (:typecheck(disableBackgroundCheck))
    function onSettingsChanged() as Void {
        var view = _view;
        if (view != null) {
            view.loadSettings();
        }
        scheduleDownload();
        WatchUi.requestUpdate();
    }

}

function getApp() as PictureFaceApp {
    return Application.getApp() as PictureFaceApp;
}
