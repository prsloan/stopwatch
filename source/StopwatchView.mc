import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

//! The stopwatch display.
//!
//! Layout is entirely proportional: every dimension is a fraction of the
//! available drawing area, resolved to pixels once in `onLayout` via
//! `ScreenMetrics`. There are no absolute pixel constants in this class.
//!
//! On the primary target (Instinct 3 Solar) the drawing area is 176x176 with a
//! circular sub-screen window overlaid on the top-right corner. The elapsed time
//! is therefore laid out inside the inscribed safe square, and the optional hour
//! badge is placed by measured font metrics in the lower-left, clear of the
//! window. `ScreenMetrics.overlapsSubscreen` is used to assert that in one place.
//!
//! Only four large digits are drawn (MM:SS) so each stroke stays generous; the
//! centiseconds sit beneath as a smaller pair, and hours appear as a small badge
//! only after the first hour.
//!
//! The digit shapes come from a single shared `SevenSegmentRenderer` driven by
//! the `SevenSegmentGlyph` flyweight; this class owns only layout and cadence.
//!
//! Refresh strategy: while running, a repeating timer asks for a repaint every
//! `REFRESH_MS`. The rendered value is derived from the monotonic clock, so the
//! cadence controls only smoothness, never accuracy.
class StopwatchView extends WatchUi.View {

    //! Repaint cadence while running. 50 ms gives a smooth centisecond readout
    //! without burning the battery.
    const REFRESH_MS = 50;

    // --- Proportional layout constants (fractions of the safe square) ---------

    //! Width of a large digit relative to its height (classic seven-segment
    //! proportions are a little taller than wide).
    const BIG_ASPECT = 0.52;
    //! Stroke thickness of a large digit, relative to its height.
    const BIG_STROKE_F = 0.13;
    //! Gap between the two digits of a pair, relative to a big digit's height.
    const BIG_GAP_F = 0.10;
    //! Extra space allowed around the colon, relative to a big digit's height.
    const COLON_GAP_F = 0.30;

    //! Height of a small (centisecond) digit, as a fraction of a big digit.
    const SMALL_HEIGHT_RATIO = 0.36;
    //! Stroke thickness of a small digit, relative to its height.
    const SMALL_STROKE_F = 0.16;
    //! Gap between the two small digits, relative to a small digit's height.
    const SMALL_GAP_F = 0.20;

    //! Vertical gap between the big row and the small row, as a fraction of the
    //! safe square.
    const ROW_GAP_F = 0.06;

    //! Small inward margin applied to the top of the content band, as a fraction
    //! of the safe square, so nothing kisses the sub-screen cutout.
    const BAND_INSET_F = 0.02;

    private var _model as StopwatchModel;
    private var _renderer as SevenSegmentRenderer;
    private var _timer as Timer.Timer? = null;

    //! Cells for the big digit slots: [M1 M2 S1 S2]. Allocated once in onLayout.
    private var _bigCells as Array<SevenSegmentCell>? = null;

    //! Cells for the centisecond pair: [C1 C2].
    private var _smallCells as Array<SevenSegmentCell>? = null;

    //! Geometry resolved at layout time, reused on every repaint.
    private var _bigHeight as Number = 0;
    private var _bigY as Number = 0;
    private var _colonX as Number = 0;
    private var _colonDot as Number = 0;
    private var _hourBadgeX as Number = 0;
    private var _hourBadgeY as Number = 0;

    function initialize(model as StopwatchModel) {
        View.initialize();
        _model = model;
        _renderer = new SevenSegmentRenderer();
    }

    //! Called once when the view is created. All proportional sizing is resolved
    //! to pixels here so that onUpdate stays free of layout arithmetic.
    function onLayout(dc as Graphics.Dc) as Void {
        var metrics = new ScreenMetrics(dc);
        var safeWidth = metrics.safeWidth();

        // --- Resolve the big digit size from the space actually available -----
        // Width consumed is linear in the digit height, so we solve for the
        // height that exactly fills the safe square's width, then clamp it to
        // whatever vertical band is left once the sub-screen cutout is avoided.
        var widthUnit = (BIG_ASPECT * 4) + (BIG_GAP_F * 2) + (BIG_STROKE_F * 2) + COLON_GAP_F;
        var heightFromWidth = safeWidth / widthUnit;

        var bandTop = metrics.contentBandTop();
        var bandHeight = metrics.safeTop() + safeWidth - bandTop;
        var heightFromBand = (bandHeight - (safeWidth * ROW_GAP_F)) / (1.0 + SMALL_HEIGHT_RATIO);

        var bigHeight = (heightFromWidth < heightFromBand ? heightFromWidth : heightFromBand).toNumber();
        var bigWidth = (bigHeight * BIG_ASPECT).toNumber();
        var bigStroke = (bigHeight * BIG_STROKE_F).toNumber();
        if (bigStroke < 2) {
            bigStroke = 2;
        }
        var bigGap = (bigHeight * BIG_GAP_F).toNumber();
        var colonGap = (bigHeight * COLON_GAP_F).toNumber();

        var smallHeight = (bigHeight * SMALL_HEIGHT_RATIO).toNumber();
        var smallWidth = (smallHeight * BIG_ASPECT).toNumber();
        var smallStroke = (smallHeight * SMALL_STROKE_F).toNumber();
        if (smallStroke < 1) {
            smallStroke = 1;
        }
        var smallGap = (smallHeight * SMALL_GAP_F).toNumber();

        // --- Total block dimensions -------------------------------------------
        var bigTotal = (bigWidth * 4) + (bigGap * 2) + (bigStroke * 2) + colonGap;
        var smallTotal = (smallWidth * 2) + smallGap + (smallStroke * 2);
        var rowGap = (safeWidth * ROW_GAP_F).toNumber();
        var blockHeight = bigHeight + rowGap + smallHeight;

        // --- Vertical placement: centre the block in the usable band ----------
        var bigY = bandTop + (bandHeight - blockHeight) / 2;
        var smallY = bigY + bigHeight + rowGap;

        // Defensive check: if the resolved block would ever stray into the
        // sub-screen quiet zone (e.g. after tweaking the fractions above), pull
        // the whole block below it rather than drawing under the cutout.
        if (metrics.overlapsSubscreen(metrics.centeredX(safeWidth), bigY, safeWidth, blockHeight)) {
            bigY = metrics.subscreenZoneBottom() + metrics.pctMin(BAND_INSET_F);
            smallY = bigY + bigHeight + rowGap;
        }

        // --- Big MM:SS row ----------------------------------------------------
        var bigStartX = metrics.centeredX(bigTotal);
        var bigCells = new Array<SevenSegmentCell>[4];
        var x = bigStartX;
        for (var i = 0; i < 4; i++) {
            bigCells[i] = new SevenSegmentCell(x, bigY, bigWidth, bigHeight, bigStroke);
            x += bigWidth + bigStroke;
            if (i == 1) {
                x += colonGap;
            } else {
                x += bigGap;
            }
        }

        // --- Small centisecond row --------------------------------------------
        var smallStartX = metrics.centeredX(smallTotal);
        var smallCells = new Array<SevenSegmentCell>[2];
        x = smallStartX;
        for (var j = 0; j < 2; j++) {
            smallCells[j] = new SevenSegmentCell(x, smallY, smallWidth, smallHeight, smallStroke);
            x += smallWidth + smallStroke + smallGap;
        }

        // --- Hour badge anchor ------------------------------------------------
        // Placed in the lower-left, below the reserved top-right quiet zone, so
        // it can never be occluded by the sub-screen window.
        _hourBadgeX = metrics.safeLeft();
        _hourBadgeY = metrics.safeTop() + safeWidth - metrics.fontHeight(dc, Graphics.FONT_TINY);

        _bigCells = bigCells;
        _smallCells = smallCells;
        _bigHeight = bigHeight;
        _bigY = bigY;
        _colonX = bigCells[1].x + bigCells[1].width + bigStroke + colonGap / 2;
        _colonDot = bigStroke - 2;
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
        _renderer.drawColon(dc, _colonX, _bigY, _bigHeight, _colonDot, on);

        // Small centiseconds.
        var cs = _model.centiseconds();
        drawSmallPair(dc, smallCells, cs, on, off);

        // Hour badge: only once the stopwatch has passed an hour.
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

    //! Draw the small hour badge, positioned from its measured text metrics so
    //! it aligns flush with the safe square regardless of font.
    private function drawHourBadge(dc as Graphics.Dc, hours as Number) as Void {
        var text = "H" + hours.toString();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(_hourBadgeX, _hourBadgeY, Graphics.FONT_TINY, text, Graphics.TEXT_JUSTIFY_LEFT);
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
