import Toybox.Graphics;
import Toybox.Lang;

//! Stateless seven-segment renderer.
//!
//! This class owns no mutable state: it is constructed once and reused for every
//! digit, so the allocation count stays flat regardless of how many digits are
//! on screen or how often we repaint. Drawing a digit is:
//!
//!   for each of the seven segments
//!       if the flyweight says the segment is lit
//!           fill one rectangle
//!
//! Coordinates derive from the cell origin and size, so the same renderer works
//! for the big main display and (later) a small lap row.
class SevenSegmentRenderer {

    function initialize() {
    }

    //! Draw one seven-segment digit described by `pattern`.
    //!
    //! On the Instinct 3's 1-bit display the only reliable colours are BLACK and
    //! WHITE. `on` is the lit colour, `off` the unlit colour (used to keep the
    //! cell opaque so a previous digit never bleeds through).
    function drawDigit(dc as Graphics.Dc, cell as BoundingBox, digit as Number) as Void {
        var x = cell.x;
        var y = cell.y;
        var w = cell.width-1;
        var h = cell.height;
        var m = .5*h as Number; //middle
        var H = .1*h as Number; //thickness of a segment
        var s = .5*H as Number;
        var pattern = SevenSegmentGlyph.forDigit(digit);
        var on = Graphics.COLOR_WHITE;
        var off = Graphics.COLOR_BLACK;

        //initialize polygon map
        var top = [[x+1,y],[x+w-1,y],[x+w-H-1,y+H-1],[x+H+1,y+H-1]]; //A
        var rightTop = [[x+w,y+1],[x+w,y+m-1],[x+w-H,y+m-H-1],[x+w-H,y+H+1]]; //B
        var bottomRight =[[x+w, y+m+1],[x+w,y+h-1],[x+w-H,y+h-H-1],[x+w-H,y+m+H+1]]; //C
        var bottom = [[x+w-1,y+h],[x+1, y+h],[x+H+1,y+h-H+1],[x+w-H-1,y+h-H+1]]; //D
        var bottomLeft = [[x,y+h-1],[x,y+m+1],[x+H-1,y+m+H+1],[x+H-1,y+h-H-1]]; //E
        var leftTop = [[x,y+1],[x+H,y+H+1],[x+H,y+m-H-1],[x,y+m-1]]; //F
        var mid = [[x+1, y+m],[x+H+1,y+m-s+1],[x+w-H-1,y+m-s+1],[x+w-1,y+m],[x+w-H-1,y+m+s-1],[x+H+1,y+m+s-1]];//G
        //draw it
        drawSeg(dc, top , SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_A), on, off);
        drawSeg(dc, rightTop, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_B), on, off);
        drawSeg(dc,bottomRight, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_C), on, off);
        drawSeg(dc, bottom, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_D), on, off);
        drawSeg(dc, bottomLeft, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_E), on, off);
        drawSeg(dc, leftTop, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_F), on, off);
        drawSeg(dc, mid , SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_G), on, off);
        
    }

    //! Draw the separator colon (two dots) between the minutes and seconds
    //! groups, vertically centred on the digit row.
    function drawColon(dc as Graphics.Dc, x as Number, y as Number, height as Number, dotSize as Number, color as Graphics.ColorType) as Void {
        dc.setColor(color, color);
        var upperY = y + height / 2 - height / 5;
        var lowerY = y + height / 2 + height / 5;
        dc.fillRectangle(x - dotSize / 2, upperY, dotSize, dotSize);
        dc.fillRectangle(x - dotSize / 2, lowerY, dotSize, dotSize);
    }

    //! Draw a single segment as a filled rectangle.
    private function drawSeg(dc as Graphics.Dc, points as Lang.Array<Graphics.Point2D>, lit as Boolean, on as Graphics.ColorType, off as Graphics.ColorType) as Void {
        var color = lit ? on : off;
        dc.setColor(color, color);
        dc.fillPolygon(points);
    }
}
