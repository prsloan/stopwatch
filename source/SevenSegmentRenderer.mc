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
    function drawDigit(dc as Graphics.Dc, cell as SevenSegmentCell, pattern as Number, on as Graphics.ColorType, off as Graphics.ColorType) as Void {
        var x = cell.x;
        var y = cell.y;
        var w = cell.width;
        var h = cell.height;
        var t = cell.thickness;
        var half = h / 2;

        // Stroke anchors, inset by the stroke thickness so strokes meet cleanly
        // at the corners without overlapping.
        var leftX = x;
        var rightX = x + w - t;
        var topY = y;
        var midY = y + half - t / 2;
        var bottomY = y + h - t;

        // Horizontal segments: A (top), G (middle), D (bottom).
        drawSeg(dc, leftX, topY, w, t, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_A), on, off);
        drawSeg(dc, leftX, midY, w, t, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_G), on, off);
        drawSeg(dc, leftX, bottomY, w, t, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_D), on, off);

        // Vertical segments: F/B top halves, E/C bottom halves.
        drawSeg(dc, leftX, topY, t, half, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_F), on, off);
        drawSeg(dc, rightX, topY, t, half, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_B), on, off);
        drawSeg(dc, leftX, midY + t, t, half, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_E), on, off);
        drawSeg(dc, rightX, midY + t, t, half, SevenSegmentGlyph.isLit(pattern, SevenSegmentGlyph.SEG_C), on, off);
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
    private function drawSeg(dc as Graphics.Dc, x as Number, y as Number, width as Number, height as Number, lit as Boolean, on as Graphics.ColorType, off as Graphics.ColorType) as Void {
        var color = lit ? on : off;
        dc.setColor(color, color);
        dc.fillRectangle(x, y, width, height);
    }
}
