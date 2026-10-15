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

    //! Cells for the big digit slots: [M1 M2 S1 S2]. Allocated once in onLayout.
    private var _bigCells as Array<BoundingBox>? = null;

    //! Cells for the centisecond pair: [C1 C2].
    private var _smallCells as Array<BoundingBox>? = null;

    //! Geometry resolved at layout time, reused on every repaint.
    private var _bigHeight as Number = 0;
    private var _bigY as Number = 0;
    private var _colonX as Number = 0;
    private var _colonDot as Number = 0;
    private var _hourBadgeX as Number = 0;
    private var _hourBadgeY as Number = 0;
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
        //set private variables
        _deviceHeight = dc.getHeight();
        _deviceWidth = dc.getWidth();
        var safeWidth = _deviceWidth-4; //2px buffer on each side, doesn't need to be %
        var segmentLength = Math.floor(MAX_SEG_LENGTH*safeWidth) as Number;
        var digitGap = Math.floor(BIG_GAP_F*segmentLength) as Number;
        //set the bounding box for the subscreen if it exists.
        if (hasSubscreen){
            topRightBoundingBox = WatchUi.getSubscreen();
        }
        // --- Resolve the big digit size 
        var digitHeight = (segmentLength*2)+_segGap;
        var centeringFactor = 5; //yeah, need TODO this programattically. 
        //top right corner on insight devices needed to be accounted for, if no subsceen, we want the numbers
        //in the center, so the y value would be center-segment length. 
        // TODO tweek this some
        var bandTop = hasSubscreen? (topRightBoundingBox.height + 15) : (_deviceHeight/2) - MAX_SEG_LENGTH;
        // set the left starting point of the number band
        var bandLeft = Math.round(_deviceWidth*BAND_INSET_F) + centeringFactor as Number; //TODO check this. 
        
        //Create the digit cells -- 4 Bounding Boxes Representing the space 
        // TODO : since i'm designing this with the instinct in mind, the math is all different for non
        //instinct devices. It will probably need something more like a decorator to instantiate per model 
        // i'll think about this.
        var bigDigitBoundingBoxes = new Array<BoundingBox>[4];
        for(var i=0; i<bigDigitBoundingBoxes.size(); i++){
            //there needs to be a bigger gap between two and 3 because of the colon
            // = to the digitgap*2+colonwidth(which should == digitgap??)
            var offset = i>=2? digitGap*2:0;
            //set the points left to right
            bigDigitBoundingBoxes[i] = new BoundingBox();
            bigDigitBoundingBoxes[i].width = segmentLength;
            bigDigitBoundingBoxes[i].height = digitHeight;
            bigDigitBoundingBoxes[i].x = bandLeft + (i*(segmentLength+digitGap))+offset;
            bigDigitBoundingBoxes[i].y = bandTop; //boring, right?
        }//end for  
        //the far right of the big numbers
        var endBigX =bigDigitBoundingBoxes[3].x + bigDigitBoundingBoxes[3].width;
        var littleStart = endBigX + digitGap*2;
        var lilDigitBoundingBoxes = new Array<BoundingBox>[2];
        //Math ops with a Float (ratios, .4) yield Floats; `as Number` is only a cast,
        //it doesn't convert. Use .toNumber() so the cells hold real Numbers.
        var smallWidth = Math.round(segmentLength*SMALL_HEIGHT_RATIO);
        var smallHeight = Math.round(digitHeight*SMALL_HEIGHT_RATIO);
        var smallTop = Math.round(bandTop + .4*digitHeight);
        for(var i=0; i<lilDigitBoundingBoxes.size(); i++){
            //set the points left to right
            lilDigitBoundingBoxes[i] = new BoundingBox();
            lilDigitBoundingBoxes[i].width = smallWidth;
            lilDigitBoundingBoxes[i].height = smallHeight;
            lilDigitBoundingBoxes[i].x = Math.floor(littleStart + i*(smallWidth+digitGap));
            lilDigitBoundingBoxes[i].y = smallTop;
        }//end for

        _bigCells = bigDigitBoundingBoxes;
        _smallCells = lilDigitBoundingBoxes;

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

     
            var bigCells = _bigCells;
            //var smallCells = _smallCells;
            if (bigCells == null) {
                return;
            }

            // Repaint the background. On a 1-bit MIP display this is BLACK/WHITE.
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
            dc.clear();

            var hms = _model.hms();
            var hours = hms[0];
            var minutes = hms[1];
            var seconds = hms[2];
            var cs = _model.centiseconds();

            // Draw Big MM:SS. n
            _renderer.drawDigit(dc, _bigCells[0], (minutes/10)%10 as Number);
            _renderer.drawDigit(dc, _bigCells[1], (minutes)%10 as Number);
            _renderer.drawDigit(dc, _bigCells[2], (seconds/10)%10 as Number);
            _renderer.drawDigit(dc, _bigCells[3], (seconds)%10 as Number);
            _renderer.drawDigit(dc, _smallCells[0], (cs/10)%10 as Number);
            _renderer.drawDigit(dc, _smallCells[1], (cs)%10 as Number);

            //draw ms hand
            

            // Colon between minutes and seconds. (Might refactor, only needs to be drawn once)
            //_renderer.drawColon(dc, _colonX, _bigY, _bigHeight, _colonDot, on);

            // Small centiseconds.
        
            if(topRightBoundingBox){
                drawSmallHand(topRightBoundingBox, cs as Float, dc);
            }
            
            //drawSmallPair(dc, smallCells, cs, on, off);

            // Hour badge: only once the stopwatch has passed an hour.
            if (hours > 0) {
                drawHourBadge(dc, hours);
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
