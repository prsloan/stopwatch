import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

//! Application entry point.
//!
//! Builds the single `StopwatchModel` and hands it to both the view and the
//! delegate, so the two share one source of truth without either reaching for a
//! global.
class StopwatchApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    // onStart() is called on application start up
    function onStart(state as Dictionary?) as Void {
    }

    // onStop() is called when your application is exiting
    function onStop(state as Dictionary?) as Void {
    }

    // Return the initial view of your application here
    function getInitialView() as [Views] or [Views, InputDelegates] {
        var model = new StopwatchModel();
        var view = new StopwatchView(model);
        return [ view, new StopwatchDelegate(model, view) ];
    }
}

function getApp() as StopwatchApp {
    return Application.getApp() as StopwatchApp;
}
