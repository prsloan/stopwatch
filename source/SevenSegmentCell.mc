import Toybox.Lang;

//! Geometry of a single seven-segment digit cell, in pixels.
//!
//! Deliberately a tiny plain data holder: the view owns one per visible digit
//! slot and mutates nothing but the coordinates when it relayouts. Keeping this
//! separate from the renderer means `SevenSegmentRenderer` can stay entirely
//! stateless.
class SevenSegmentCell {

    var x as Number;
    var y as Number;
    var width as Number;
    var height as Number;
    var thickness as Number;

    function initialize(x as Number, y as Number, width as Number, height as Number, thickness as Number) {
        self.x = x;
        self.y = y;
        self.width = width;
        self.height = height;
        self.thickness = thickness;
    }
}
