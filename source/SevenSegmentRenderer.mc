import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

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

    //! Build the seven segment polygons for one digit cell, in A..G order (the
    //! same order as the `SEG_*` bits, so segment `i` is lit when bit `i` is set).
    //!
    //! The geometry depends only on the cell, never on the digit shown, so call
    //! this once per cell at layout time and reuse the result on every repaint.
    //! Points are rounded to whole-pixel Numbers here (Floats are boxed objects
    //! and would be re-allocated by every `fillPolygon` otherwise).
    function buildShape(cell as BoundingBox) as Array {
        var x = cell.x;
        var y = cell.y;
        var w = cell.width-1;
        var h = cell.height;
        var m = .5*h; //middle
        var H = .1*h; //thickness of a segment
        var s = .55*H; //half-thickness of the middle bar; 

        var top = [pt(x+1,y),pt(x+w-1,y),pt(x+w-H-1,y+H-1),pt(x+H+1,y+H-1)]; //A
        var rightTop = [pt(x+w,y+1),pt(x+w,y+m-1),pt(x+w-H,y+m-H-1),pt(x+w-H,y+H+1)]; //B
        var bottomRight = [pt(x+w,y+m+1),pt(x+w,y+h-1),pt(x+w-H,y+h-H-1),pt(x+w-H,y+m+H+1)]; //C
        var bottom = [pt(x+w-1,y+h),pt(x+1,y+h),pt(x+H+1,y+h-H+1),pt(x+w-H-1,y+h-H+1)]; //D
        var bottomLeft = [pt(x,y+h-1),pt(x,y+m+1),pt(x+H-1,y+m+H+1),pt(x+H-1,y+h-H-1)]; //E
        var leftTop = [pt(x,y+1),pt(x+H,y+H+1),pt(x+H,y+m-H-1),pt(x,y+m-1)]; //F
        var tip = 2;
        var mid = [pt(x+tip,y+m),pt(x+tip+s,y+m-s),pt(x+w-tip-s,y+m-s),pt(x+w-tip,y+m),
                   pt(x+w-tip-s,y+m+s),pt(x+tip+s,y+m+s)]; //G
        return [top, rightTop, bottomRight, bottom, bottomLeft, leftTop, mid];
    }

    //! Draw one digit from a shape built by `buildShape`.
    //!
    //! Only lit segments are filled: the caller clears the frame to black first,
    //! so painting unlit segments would just be wasted work on every repaint.
    function drawDigit(dc as Graphics.Dc, shape as Array, digit as Number) as Void {
        var pattern = SevenSegmentGlyph.forDigit(digit);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        for (var i = 0; i < 7; i++) {
            if ((pattern & (1 << i)) != 0) {
                dc.fillPolygon(shape[i]);
            }
        }
    }

    //! A whole-pixel point.
    private function pt(x as Numeric, y as Numeric) as Array<Number> {
        return [Math.round(x).toNumber(), Math.round(y).toNumber()];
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
}
