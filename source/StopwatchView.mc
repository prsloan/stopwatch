import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

//! The stopwatch display.
//!
//! Layout (176x176 Instinct 3 Solar):
//!
//!         1 2 : 3 4        <- four large seven-segment digits (MM:SS)
//!             . 5 6         <- centiseconds, small
//!      [ optional hour badge ]
//!
//! Only four large digits are drawn, which keeps each stroke generous and
//! legible on a 176px screen. Hours are shown as a small badge so the common
//! case (a stopwatch under an hour) uses the whole panel for MM:SS.
//!
//! The digit shapes come from a single shared `SevenSegmentRenderer` driven by
//! the `SevenSegmentGlyph` flyweight; this class only owns layout and the
//! refresh cadence.
//!
//! Refresh strategy: while running, a repeating timer asks for a repaint every
//! `REFRESH_MS`. The rendered value is derived from the monotonic clock, so the
//! cadence controls only smoothness, never accuracy.
class StopwatchView extends WatchUi.View {

    //! Repaint cadence while running. 50 ms gives a smooth centisecond readout
    //! without burning the battery.
    const REFRESH_MS = 50;

    //! Geometry of the four large MM:SS digits.
    const BIG_WIDTH = 34;
    const BIG_HEIGHT = 64;
    const BIG_STROKE = 8;
    const BIG_GAP = 6;       // gap between the two digits within a pair
    const COLON_GAP = 10;    // extra space around the colon

    //! Geometry of the small centisecond pair.
    const SMALL_WIDTH = 14;
    const SMALL_HEIGHT = 24;
    const SMALL_STROKE = 4;
    const SMALL_GAP = 3;

    private var _model as StopwatchModel;
    private var _renderer as SevenSegmentRenderer;
    private var _timer as Timer.Timer? = null;

    //! Cells for the big digit slots: [M1 M2 S1 S2]. Allocated once in onLayout.
    private var _bigCells as Array<SevenSegmentCell>? = null;

    //! Cells for the centisecond pair: [C1 C2].
    private var _smallCells as Array<SevenSegmentCell>? = null;

    //! Baseline Y of the big digits, cached from onLayout for the colon.
    private var _bigY as Number = 0;

    function initialize(model as StopwatchModel) {
        View.initialize();
        _model = model;
        _renderer = new SevenSegmentRenderer();
    }

    //! Called once when the view is created. We compute the cell layout here so
    //! that onUpdate stays allocation-free.
    function onLayout(dc as Graphics.Dc) as Void {
        var screenWidth = dc.getWidth();
        var screenHeight = dc.getHeight();

        // --- Big MM:SS row -----------------------------------------------------
        // Width: 4 digits + inner gaps + outer stroke allowance + colon gap.
        var bigTotal = (BIG_WIDTH * 4) + (BIG_GAP * 2) + (BIG_STROKE * 2) + COLON_GAP;
        var bigStartX = (screenWidth - bigTotal) / 2;
        // Stack the big row and the small centisecond row as one block and
        // centre the block vertically, leaving a margin for the hour badge.
        var blockHeight = BIG_HEIGHT + 14 + SMALL_HEIGHT;
        var bigY = (screenHeight - blockHeight) / 2;

        var bigCells = new Array<SevenSegmentCell>[4];
        var x = bigStartX;
        for (var i = 0; i < 4; i++) {
            bigCells[i] = new SevenSegmentCell(x, bigY, BIG_WIDTH, BIG_HEIGHT, BIG_STROKE);
            x += BIG_WIDTH + BIG_STROKE;
            if (i == 1) {
                x += COLON_GAP;   // space for the colon between MM and SS
            } else {
                x += BIG_GAP;
            }
        }

        // --- Small centisecond row --------------------------------------------
        var smallTotal = (SMALL_WIDTH * 2) + SMALL_GAP + (SMALL_STROKE * 2);
        var smallStartX = (screenWidth - smallTotal) / 2;
        var smallY = bigY + BIG_HEIGHT + 14;

        var smallCells = new Array<SevenSegmentCell>[2];
        x = smallStartX;
        for (var j = 0; j < 2; j++) {
            smallCells[j] = new SevenSegmentCell(x, smallY, SMALL_WIDTH, SMALL_HEIGHT, SMALL_STROKE);
            x += SMALL_WIDTH + SMALL_STROKE + SMALL_GAP;
        }

        _bigCells = bigCells;
        _smallCells = smallCells;
        _bigY = bigY;
    }

    //! Called when the view comes to the foreground. Kick off the repaint timer
    //! only if we are actually timing.
    function onShow() as Void {
        updateTimer();
    }

    //! Called when the view leaves the foreground. Always stop the timer so we
    //! do not repaint behind the user's back.
    function onHide() as Void {
        stopTimer();
    }

    //! Repaint the elapsed time.
    function onUpdate(dc as Graphics.Dc) as Void {
        var bigCells = _bigCells;
        var smallCells = _smallCells;
        if (bigCells == null || smallCells == null) {
            return;
        }

        // Repaint the background. On a 1-bit MIP display this is BLACK/WHITE.
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var on = Graphics.COLOR_WHITE;
        var off = Graphics.COLOR_BLACK;

        var hms = _model.hms();
        var hours = hms[0];
        var minutes = hms[1];
        var seconds = hms[2];

        // Big MM:SS.
        drawPair(dc, bigCells, 0, minutes, on, off);
        drawPair(dc, bigCells, 2, seconds, on, off);

        // Colon between minutes and seconds.
        var colonX = bigCells[1].x + bigCells[1].width + BIG_STROKE + COLON_GAP / 2;
        _renderer.drawColon(dc, colonX, _bigY, BIG_HEIGHT, BIG_STROKE - 2, on);

        // Small centiseconds.
        var cs = _model.centiseconds();
        drawSmallPair(dc, smallCells, cs, on, off);

        // Hour badge: only shown once the stopwatch has passed an hour, so the
        // MM:SS display stays the hero of the screen.
        if (hours > 0) {
            drawHourBadge(dc, hours);
        }
    }

    //! Draw a tens/units digit pair at cells[offset] and cells[offset + 1].
    private function drawPair(dc as Graphics.Dc, cells as Array<SevenSegmentCell>, offset as Number, value as Number, on as Graphics.ColorType, off as Graphics.ColorType) as Void {
        _renderer.drawDigit(dc, cells[offset], SevenSegmentGlyph.forDigit((value / 10) % 10), on, off);
        _renderer.drawDigit(dc, cells[offset + 1], SevenSegmentGlyph.forDigit(value % 10), on, off);
    }

    //! Draw the two centisecond digits.
    private function drawSmallPair(dc as Graphics.Dc, cells as Array<SevenSegmentCell>, value as Number, on as Graphics.ColorType, off as Graphics.ColorType) as Void {
        _renderer.drawDigit(dc, cells[0], SevenSegmentGlyph.forDigit((value / 10) % 10), on, off);
        _renderer.drawDigit(dc, cells[1], SevenSegmentGlyph.forDigit(value % 10), on, off);
    }

    //! Draw the small "H{hours}" badge in the top-left corner.
    private function drawHourBadge(dc as Graphics.Dc, hours as Number) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(10, 8, Graphics.FONT_TINY, "H" + hours.toString(), Graphics.TEXT_JUSTIFY_LEFT);
    }

    //! Start, stop, or restart the repaint timer to match the model's run state.
    function updateTimer() as Void {
        if (_model.isRunning()) {
            startTimer();
        } else {
            stopTimer();
        }
        WatchUi.requestUpdate();
    }

    //! Begin periodic repaints. Safe to call when already running.
    private function startTimer() as Void {
        if (_timer != null) {
            return;
        }
        _timer = new Timer.Timer();
        (_timer as Timer.Timer).start(method(:onTick), REFRESH_MS, true);
    }

    //! Stop periodic repaints. Safe to call when not running.
    private function stopTimer() as Void {
        if (_timer == null) {
            return;
        }
        (_timer as Timer.Timer).stop();
        _timer = null;
    }

    //! Timer callback: schedule a repaint and fall back to a stopped state if the
    //! model is no longer running. Public because it is invoked indirectly via
    //! `method(:onTick)`.
    function onTick() as Void {
        if (_model.isRunning()) {
            WatchUi.requestUpdate();
        } else {
            stopTimer();
        }
    }
}
