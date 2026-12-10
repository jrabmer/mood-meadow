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

    // Storage key for the last downloaded picture (the server's JSON).
    const KEY_DOWNLOAD = "dl";
    // Storage key for the last download result code (200 = ok), for debugging.
    const KEY_STATUS = "dlStatus";

    private var _view as PictureFaceView?;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
    }

    function onStop(state as Dictionary?) as Void {
    }

    (:typecheck(disableBackgroundCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        registerDownloads();
        var view = new PictureFaceView();
        _view = view;
        return [ view ];
    }

    function getServiceDelegate() as [System.ServiceDelegate] {
        return [ new DownloadService() ];
    }

    // Fetch every 5 minutes (the shortest interval Connect IQ allows) while
    // the "downloaded picture" mode is selected.
    (:typecheck(disableBackgroundCheck))
    function registerDownloads() as Void {
        if (!(Toybox has :Background)) {
            return;
        }
        var mode = Application.Properties.getValue("ImageMode");
        if (mode == 3) {
            Background.registerForTemporalEvent(new Time.Duration(5 * 60));
        } else {
            Background.deleteTemporalEvent();
        }
    }

    // Result of the background download, delivered to the foreground.
    (:typecheck(disableBackgroundCheck))
    function onBackgroundData(data as Application.PersistableType) as Void {
        if (data instanceof Dictionary) {
            var error = data.get("error");
            if (error != null) {
                Storage.setValue(KEY_STATUS, error as Number);
            } else {
                Storage.setValue(KEY_STATUS, 200);
                Storage.setValue(KEY_DOWNLOAD, data as Dictionary<String, Application.PropertyValueType>);
                var view = _view;
                if (view != null) {
                    view.onDownload();
                }
            }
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
        registerDownloads();
        WatchUi.requestUpdate();
    }

}

function getApp() as PictureFaceApp {
    return Application.getApp() as PictureFaceApp;
}
