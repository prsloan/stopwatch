import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;
import Toybox.Math;
import Toybox.System;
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
    //Are we in a watch with a subview. 
    var hasSubscreen = WatchUi has :getSubscreen;
    //! Repaint cadence while running. 50 ms gives a smooth centisecond readout
    //! without burning the battery.
    const REFRESH_MS = 50;

    // --- Proportional layout constants (fractions of the safe square) ---------

    //! Inscribed-square factors: the largest centred square that stays clear of
    //! the bezel, as a fraction of the shorter canvas edge.
    const SAFE_FACTOR_ROUND = 0.70;        // round AMOLED
    const SAFE_FACTOR_SEMI_ROUND = 0.80;
    const SAFE_FACTOR_SEMI_OCTAGON = 0.88; // Instinct MIP
    const SAFE_FACTOR_RECTANGLE = 0.94;    // fully rectangular panels

    //! Small inward inset applied to the content band top, as a fraction of the
    //! shorter edge, so content never kisses the bezel or the cutout.
    const BAND_INSET_F = 0.02;

    //! Clearance between the sub-screen window's height and the top of the
    //! digits, as a fraction of the screen width (15 px on a 176 px display).
    const SUBSCREEN_GAP_F = 0.085;

    //! Width of a large digit relative to its height (classic seven-segment
    //! proportions are a little taller than wide).
    const BIG_ASPECT = 0.50;
    //! Stroke thickness of a large digit, relative to its height.
    const BIG_STROKE_F = 0.13;
    //! Gap between the two digits of a pair, relative to a big digit's height.
    const BIG_GAP_F = 0.16;
    //! Extra space allowed around the colon, relative to a big digit's height.
    const COLON_GAP_F = 0.1;

    //! Segment length as a percentage of the safe width of the screen
    const MAX_SEG_LENGTH = 0.15;

    //! Height of a small (centisecond) digit, as a fraction of a big digit.
    const SMALL_HEIGHT_RATIO = 0.6;
    //! Stroke thickness of a small digit, relative to its height.
    const SMALL_STROKE_F = 0.16;
    //! Gap between the two small digits, relative to a small digit's height.
    const SMALL_GAP_F = 0.20;

    //! Vertical gap between the big row and the small row, as a fraction of the
    //! safe square.
    const ROW_GAP_F = 0.06;


    //! Private Class variables
    private var _model as StopwatchModel;
    private var _renderer as SevenSegmentRenderer;
    private var _timer as Timer.Timer? = null;

    //! Prebuilt segment polygons per digit slot, built once in onLayout so
    //! repainting never recomputes geometry. Big: [M1 M2 S1 S2]; small: [C1 C2].
    private var _bigShapes as Array? = null;
    private var _smallShapes as Array? = null;

    //! Geometry resolved at layout time, reused on every repaint.
    private var _deviceWidth as Number = 0;
    private var _deviceHeight as Number = 0;
    private var _segGap as Number = 1; //gap between segments defaulted to one.
    private var topRightBoundingBox = hasSubscreen? WatchUi.getSubscreen(): null;

    function initialize(model as StopwatchModel) {
        View.initialize();
        _model = model;
        _renderer = new SevenSegmentRenderer();

    }

    //! Called once when the view is created. All proportional sizing is resolved
    //! to pixels here so that onUpdate stays free of layout arithmetic.
    function onLayout(dc as Graphics.Dc) as Void {
        try {
            doLayout(dc);
        } catch (ex) {
            reportError("onLayout", ex);
        }
    }

    private function doLayout(dc as Graphics.Dc) as Void {
        _deviceHeight = dc.getHeight();
        _deviceWidth = dc.getWidth();
        if (hasSubscreen){
            topRightBoundingBox = WatchUi.getSubscreen();
        }

        // --- Safe width: how wide the whole readout may be on this screen shape.
        var safeFactor = SAFE_FACTOR_RECTANGLE;
        var shape = System.getDeviceSettings().screenShape;
        if (shape == System.SCREEN_SHAPE_ROUND) {
            safeFactor = SAFE_FACTOR_ROUND;
        } else if (shape == System.SCREEN_SHAPE_SEMI_ROUND) {
            safeFactor = SAFE_FACTOR_SEMI_ROUND;
        } else if (shape == System.SCREEN_SHAPE_SEMI_OCTAGON) {
            safeFactor = SAFE_FACTOR_SEMI_OCTAGON;
        }
        var safeWidth = _deviceWidth * safeFactor;

        // --- Everything below is a multiple of the segment length.
        // Readout width in segment lengths: 4 big digits + 2 small digits
        // + 3 pair gaps + colon gap + gap before the small pair + trailing gap.
        var gapF = BIG_GAP_F;
        var contentUnits = 4 + 2*SMALL_HEIGHT_RATIO + gapF*8;
        var segmentLength = (safeWidth / contentUnits).toNumber();
        var digitGap = (segmentLength * gapF).toNumber();
        var digitHeight = segmentLength*2 + _segGap;
        var contentWidth = 4*segmentLength + 2*(segmentLength*SMALL_HEIGHT_RATIO).toNumber() + digitGap*8;

        // --- Placement: horizontally centred; vertically below the sub-screen
        // window when there is one, otherwise centred on the screen.
        var bandLeft = ((_deviceWidth - contentWidth) / 2).toNumber();
        var bandTop = (_deviceHeight - digitHeight) / 2;
        if (topRightBoundingBox != null) {
            bandTop = topRightBoundingBox.height + (_deviceWidth * SUBSCREEN_GAP_F).toNumber();
        }

        // Big digits: [M1 M2 S1 S2], extra gap between M2 and S1 for the colon.
        var bigDigitBoundingBoxes = new Array<BoundingBox>[4];
        for(var i=0; i<bigDigitBoundingBoxes.size(); i++){
            var offset = i>=2? digitGap*2:0;
            bigDigitBoundingBoxes[i] = new BoundingBox();
            bigDigitBoundingBoxes[i].width = segmentLength;
            bigDigitBoundingBoxes[i].height = digitHeight;
            bigDigitBoundingBoxes[i].x = bandLeft + (i*(segmentLength+digitGap))+offset;
            bigDigitBoundingBoxes[i].y = bandTop;
        }

        // Small centisecond pair, to the right of the big digits.
        var endBigX = bigDigitBoundingBoxes[3].x + bigDigitBoundingBoxes[3].width;
        var littleStart = endBigX + digitGap*2;
        var smallWidth = (segmentLength*SMALL_HEIGHT_RATIO).toNumber();
        var smallHeight = (digitHeight*SMALL_HEIGHT_RATIO).toNumber();
        var smallTop = (bandTop + .4*digitHeight).toNumber();
        var lilDigitBoundingBoxes = new Array<BoundingBox>[2];
        for(var i=0; i<lilDigitBoundingBoxes.size(); i++){
            lilDigitBoundingBoxes[i] = new BoundingBox();
            lilDigitBoundingBoxes[i].width = smallWidth;
            lilDigitBoundingBoxes[i].height = smallHeight;
            lilDigitBoundingBoxes[i].x = littleStart + i*(smallWidth+digitGap);
            lilDigitBoundingBoxes[i].y = smallTop;
        }

        // Build every digit's polygons once; onUpdate only indexes into them.
        var bigShapes = new [4];
        for (var i = 0; i < 4; i++) {
            bigShapes[i] = _renderer.buildShape(bigDigitBoundingBoxes[i]);
        }
        var smallShapes = new [2];
        for (var i = 0; i < 2; i++) {
            smallShapes[i] = _renderer.buildShape(lilDigitBoundingBoxes[i]);
        }
        _bigShapes = bigShapes;
        _smallShapes = smallShapes;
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
        try{     
            var bigShapes = _bigShapes;
            var smallShapes = _smallShapes;
            if (bigShapes == null || smallShapes == null) {
                return;
            }

            // Repaint the background. On a 1-bit MIP display this is BLACK/WHITE.
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
            dc.clear();

            // One clock read per frame, so seconds and centiseconds always agree.
            var ms = _model.elapsedMs();
            var totalSeconds = ms / 1000;
            var seconds = totalSeconds % 60;
            var minutes = (totalSeconds / 60) % 60;
            var cs = (ms % 1000) / 10;

            // Big MM:SS, then small centiseconds.
            _renderer.drawDigit(dc, bigShapes[0], minutes / 10);
            _renderer.drawDigit(dc, bigShapes[1], minutes % 10);
            _renderer.drawDigit(dc, bigShapes[2], seconds / 10);
            _renderer.drawDigit(dc, bigShapes[3], seconds % 10);
            _renderer.drawDigit(dc, smallShapes[0], cs / 10);
            _renderer.drawDigit(dc, smallShapes[1], cs % 10);

            // Colon between minutes and seconds. (Might refactor, only needs to be drawn once)
            //_renderer.drawColon(dc, _colonX, _bigY, _bigHeight, _colonDot, on);

            // Small centiseconds.
        
            if(topRightBoundingBox){
                drawSmallHand(topRightBoundingBox, cs as Float, dc);
            }
            
        }//end try
        catch (ex) {
            reportError("onUpdate", ex);
        }
    }

    //! Print the failure (and stack trace) to the simulator console.
    private function reportError(where as String, ex as Lang.Exception) as Void {
        System.println("ERROR in " + where + ": " + ex.getErrorMessage());
        ex.printStackTrace();
    }

     private function getComponentEndpoint(centerX as Number, centerY as Number, radius as Float, centiseconds as Float) as Array<Number> {
        // 1. Progress around the circle (0.0 to 1.0)
        var progress = centiseconds / 100.0;

        // 2. Convert to radians
        var theta = progress * (2 * Math.PI);

        // 3. Coordinate translation
        var targetX = centerX + (radius * Math.sin(theta));
        var targetY = centerY - (radius * Math.cos(theta));

        return [targetX.toNumber(), targetY.toNumber()] as Array<Number>;
    }

    private function drawSmallHand(bb as BoundingBox, cs as Float, dc as Graphics.Dc){
        var centerX = bb.width/2 + bb.x;
        var centerY = bb.height/2 + bb.y;
        var radius = bb.width/2.0;
        var endpoint = getComponentEndpoint(centerX,centerY,radius, cs);
        var centerOne = getComponentEndpoint(centerX,centerY,1.0, cs + 25);
        var centerTwo = getComponentEndpoint(centerX,centerY,1.0, cs + 75);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        var points = [endpoint,centerOne,centerTwo] as Array<Graphics.Point2D>;
        dc.fillPolygon(points);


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
