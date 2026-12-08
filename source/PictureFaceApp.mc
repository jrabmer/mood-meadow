import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class PictureFaceApp extends Application.AppBase {

    private var _view as PictureFaceView?;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
    }

    function onStop(state as Dictionary?) as Void {
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new PictureFaceView();
        _view = view;
        return [ view ];
    }

    // Settings were changed in the Connect IQ phone app: re-read them.
    // The view swaps the picture on its next update.
    function onSettingsChanged() as Void {
        var view = _view;
        if (view != null) {
            view.loadSettings();
        }
        WatchUi.requestUpdate();
    }

}

function getApp() as PictureFaceApp {
    return Application.getApp() as PictureFaceApp;
}
