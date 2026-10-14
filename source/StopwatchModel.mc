import Toybox.Lang;
import Toybox.System;

//! Stopwatch state and timing.
//!
//! Timing never accumulates on a per-tick basis: it stores an anchor and derives
//! elapsed time from the difference between two `System.getTimer()` readings.
//! That makes the displayed value independent of how often the UI happens to
//! refresh, so a dropped frame or a slow repaint cannot make the clock drift.
//!
//! `System.getTimer()` is a monotonic millisecond counter, which is exactly the
//! right source here: unlike wall-clock time it is unaffected by the user
//! changing the timezone or the clock being corrected.
class StopwatchModel {

    //! Elapsed milliseconds banked from all previous run segments.
    private var _accumulatedMs as Number = 0;

    //! Timer reading when the current run segment started, or null when stopped.
    private var _startedAtMs as Number? = null;

    //! True while the stopwatch is running.
    private var _running as Boolean = false;

    function initialize() {
    }

    //! Start timing, resuming from the current elapsed value.
    //! No-op if already running.
    function start() as Void {
        if (_running) {
            return;
        }
        _startedAtMs = System.getTimer();
        _running = true;
    }

    //! Stop timing, banking the elapsed portion of the current run.
    //! No-op if already stopped.
    function stop() as Void {
        if (!_running) {
            return;
        }
        _accumulatedMs += System.getTimer() - (_startedAtMs as Number);
        _startedAtMs = null;
        _running = false;
    }

    //! Toggle between running and stopped. Returns true if now running.
    function toggle() as Boolean {
        if (_running) {
            stop();
        } else {
            start();
        }
        return _running;
    }

    //! Reset to zero and stop. Also clears lap bookkeeping.
    function reset() as Void {
        _accumulatedMs = 0;
        _startedAtMs = null;
        _running = false;
    }

    //! True while the stopwatch is running.
    function isRunning() as Boolean {
        return _running;
    }

    //! True before anything has been timed (used to show a blank/idle face).
    function isAtZero() as Boolean {
        return !_running && _accumulatedMs == 0;
    }

    //! Elapsed time in whole milliseconds.
    function elapsedMs() as Number {
        if (_running) {
            return _accumulatedMs + (System.getTimer() - (_startedAtMs as Number));
        }
        return _accumulatedMs;
    }

    //! Elapsed time as whole seconds (floor).
    function elapsedSeconds() as Number {
        return elapsedMs() / 1000;
    }

    //! Elapsed time's sub-second remainder in centiseconds (0-99).
    function centiseconds() as Number {
        return (elapsedMs() % 1000) / 10;
    }

    //! Elapsed time broken into display fields.
    //! Returns [hours, minutes, seconds] where hours is 0-99, minutes and seconds
    //! are 0-59. Returned as an array so the caller can index it without
    //! allocating an object per frame.
    function hms() as [Number, Number, Number] {
        var totalSeconds = elapsedSeconds();
        var seconds = totalSeconds % 60;
        var totalMinutes = totalSeconds / 60;
        var minutes = totalMinutes % 60;
        var hours = (totalMinutes / 60) % 100;
        return [hours, minutes, seconds];
    }
}
