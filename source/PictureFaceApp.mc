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
    // Last sleep event of the watch: its time (seconds) when the sleep time
    // began, or minus its time when it ended.
    static const KEY_SLEEP = "slp";
    const RETRY_SECONDS = 30 * 60;
    const RETRY_404_SECONDS = 6 * 60 * 60;

    private var _view as PictureFaceView?;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
    }

    function onStop(state as Dictionary?) as Void {
    }

    // Phone keyboards like to add a space after the last word.
    static function trimmed(value as Application.PropertyValueType?) as String {
        if (!(value instanceof String)) {
            return "";
        }
        var text = value as String;
        while (text.length() > 0 && text.substring(0, 1).equals(" ")) {
            text = text.substring(1, text.length()) as String;
        }
        while (text.length() > 0 && text.substring(text.length() - 1, text.length()).equals(" ")) {
            text = text.substring(0, text.length() - 1) as String;
        }
        return text;
    }

    // <ServerUrl>/sets/<SetId>, or "" when either is missing: then nothing
    // is ever requested.
    static function setUrl() as String {
        var url = trimmed(Application.Properties.getValue("ServerUrl"));
        var id = trimmed(Application.Properties.getValue("SetId"));
        if (url.length() == 0 || id.length() == 0) {
            return "";
        }
        if (url.substring(url.length() - 1, url.length()).equals("/")) {
            url = url.substring(0, url.length() - 1) as String;
        }
        if (url.find("://") == null) {
            url = "https://" + url; // typed without it
        }
        return url + "/sets/" + id;
    }

    (:typecheck(disableBackgroundCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        registerSleepEvents();
        scheduleDownload();
        var view = new PictureFaceView();
        _view = view;
        return [ view ];
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [ new DownloadService() ];
    }

    // The watch reports when the sleep time set on it begins and ends.
    (:typecheck(disableBackgroundCheck))
    function registerSleepEvents() as Void {
        if (!(Toybox has :Background)) {
            return;
        }
        try {
            if (!Background.getSleepEventRegistered()) {
                Background.registerForSleepEvent();
            }
            if (!Background.getWakeEventRegistered()) {
                Background.registerForWakeEvent();
            }
        } catch (e) {
            // Then the night is from 21:00 to 5:00.
        }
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
        if (data instanceof Dictionary && data.hasKey("sleep")) {
            // Not a download: the sleep time began or ended.
            var face = _view;
            if (face != null) {
                face.onSleepChange();
            }
            WatchUi.requestUpdate();
            return;
        }
        var retry = RETRY_SECONDS; // phone offline, server down, ...
        if (data instanceof Dictionary) {
            var done = data.get("done");
            if (done != null) {
                Storage.setValue(KEY_SET, done as String);
                Storage.setValue(KEY_STATUS, 200);
                retry = 0;
            } else {
                var error = data.get("error");
                Storage.setValue(KEY_STATUS, error as Number);
                // 404: most likely there is no such set, so ask rarely. Not
                // never: an unreachable server can be reported as 404 too.
                // A settings change or a restart of the face asks right away.
                if (error == 404) {
                    retry = RETRY_404_SECONDS;
                }
            }
        }
        if (retry == 0) {
            Background.deleteTemporalEvent();
        } else {
            try {
                Background.registerForTemporalEvent(Time.now().add(new Time.Duration(retry)));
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
