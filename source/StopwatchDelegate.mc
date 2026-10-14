import Toybox.Lang;
import Toybox.WatchUi;

//! Input handling for the stopwatch.
//!
//! Button mapping on the Instinct 3 Solar:
//!   - GPS / SELECT (the main centre-right button) -> start / stop
//!   - DOWN                                        -> reset (when stopped)
//!   - UP                                          -> (reserved, currently a no-op)
//!   - BACK / ESC                                  -> leave the app
//!
//! The delegate owns no state itself; every action is applied to the shared
//! `StopwatchModel` and then the view is asked to refresh.
class StopwatchDelegate extends WatchUi.BehaviorDelegate {

    private var _model as StopwatchModel;
    private var _view as StopwatchView;

    function initialize(model as StopwatchModel, view as StopwatchView) {
        BehaviorDelegate.initialize();
        _model = model;
        _view = view;
    }

    //! The GPS button: start or stop timing.
    function onSelect() as Boolean {
        _model.toggle();
        _view.updateTimer();
        return true;
    }

    //! DOWN: reset the stopwatch. Only meaningful when stopped, so a stray press
    //! mid-run cannot wipe a time the user is watching.
    function onNextPage() as Boolean {
        if (!_model.isRunning()) {
            _model.reset();
            _view.updateTimer();
        }
        return true;
    }

    //! BACK / ESC: fall through to the system so the app exits normally.
    function onBack() as Boolean {
        return false;
    }
}
