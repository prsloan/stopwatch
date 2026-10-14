import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;

//! Screen geometry and safe-area rules.
//!
//! This class exists so that no other class ever hardcodes a pixel size. All
//! layout is expressed as a fraction of the available drawing area, and this
//! class converts those fractions to pixels once, in `onLayout`.
//!
//! Two device realities drive the rules here:
//!
//!   1. **The sub-screen cutout.** Instinct watches have a small circular window
//!      physically overlaid on the display, always anchored to the top-right
//!      corner of the drawing area. Nothing important may be drawn underneath it.
//!      Its size varies by model (~25-35% of the canvas), so we reserve the
//!      whole top-right corner as a "quiet zone" rather than trying to model the
//!      circle exactly.
//!
//!   2. **Round and semi-octagon corners.** On AMOLED round screens the extreme
//!      corners fall outside the glass, and on the Instinct the panel is a semi
//!      octagon. Content is kept inside an inscribed safe square whose factor
//!      depends on the reported screen shape.
//!
//! All measurements are resolved once at layout time; nothing here is called
//! during a repaint.
class ScreenMetrics {

    //! Fraction of the canvas reserved at the top-right for the sub-screen
    //! window. Derived from the device profiles: the window's right edge sits at
    //! roughly 64% of the canvas width and its bottom at roughly 35% of the
    //! height, so we round outward to whole thirds for a safety margin.
    const SUBSCREEN_ZONE_W = 0.34;   // right-hand third
    const SUBSCREEN_ZONE_H = 0.38;   // top ~third

    //! Inscribed-square factors: the largest centred square that stays clear of
    //! the bezel, as a fraction of the shorter canvas edge.
    const SAFE_FACTOR_ROUND = 0.70;        // round AMOLED
    const SAFE_FACTOR_SEMI_ROUND = 0.80;
    const SAFE_FACTOR_SEMI_OCTAGON = 0.88; // Instinct MIP
    const SAFE_FACTOR_RECTANGLE = 0.94;    // fully rectangular panels

    //! Small inward inset applied to the content band top, as a fraction of the
    //! shorter edge, so content never kisses the bezel or the cutout.
    const BAND_INSET_F = 0.02;

    private var _canvasWidth as Number;
    private var _canvasHeight as Number;
    private var _screenShape as System.ScreenShape;

    function initialize(dc as Graphics.Dc) {
        _canvasWidth = dc.getWidth();
        _canvasHeight = dc.getHeight();
        _screenShape = System.getDeviceSettings().screenShape;
    }

    //! Shorter canvas edge, the basis for square-ish sizing.
    function minEdge() as Number {
        return _canvasWidth < _canvasHeight ? _canvasWidth : _canvasHeight;
    }

    //! Convert a fraction of the canvas width to pixels.
    function pctW(fraction as Float) as Number {
        return (_canvasWidth * fraction).toNumber();
    }

    //! Convert a fraction of the canvas height to pixels.
    function pctH(fraction as Float) as Number {
        return (_canvasHeight * fraction).toNumber();
    }

    //! Convert a fraction of the shorter edge to pixels. Use this for anything
    //! that should stay visually square across form factors.
    function pctMin(fraction as Float) as Number {
        return (minEdge() * fraction).toNumber();
    }

    //! The factor of the shorter edge that is safe from the bezel on this
    //! device's screen shape.
    function safeFactor() as Float {
        var shape = _screenShape;
        if (shape == System.SCREEN_SHAPE_ROUND) {
            return SAFE_FACTOR_ROUND;
        } else if (shape == System.SCREEN_SHAPE_SEMI_ROUND) {
            return SAFE_FACTOR_SEMI_ROUND;
        } else if (shape == System.SCREEN_SHAPE_SEMI_OCTAGON) {
            return SAFE_FACTOR_SEMI_OCTAGON;
        }
        return SAFE_FACTOR_RECTANGLE;
    }

    //! Width of the largest centred square that clears the bezel.
    function safeWidth() as Number {
        return pctMin(safeFactor());
    }

    //! X of the left edge of the safe square.
    function safeLeft() as Number {
        return (_canvasWidth - safeWidth()) / 2;
    }

    //! Y of the top edge of the safe square.
    function safeTop() as Number {
        return (_canvasHeight - safeWidth()) / 2;
    }

    //! True when this device has a sub-screen window we must avoid. We detect it
    //! from the screen shape: the semi-octagon MIP family is the one with the
    //! physical cutout.
    function hasSubscreenZone() as Boolean {
        return _screenShape == System.SCREEN_SHAPE_SEMI_OCTAGON;
    }

    //! Right edge (exclusive) of the reserved top-right quiet zone. Content that
    //! must not be occluded should end to the left of this line when its
    //! vertical position is above `subscreenZoneBottom()`.
    function subscreenZoneLeft() as Number {
        if (!hasSubscreenZone()) {
            return _canvasWidth;
        }
        return _canvasWidth - pctW(SUBSCREEN_ZONE_W);
    }

    //! Bottom edge (exclusive) of the reserved top-right quiet zone.
    function subscreenZoneBottom() as Number {
        if (!hasSubscreenZone()) {
            return 0;
        }
        return pctH(SUBSCREEN_ZONE_H);
    }

    //! True when the given rectangle overlaps the sub-screen quiet zone.
    //! Callers use this to verify critical content stays visible.
    function overlapsSubscreen(x as Number, y as Number, w as Number, h as Number) as Boolean {
        if (!hasSubscreenZone()) {
            return false;
        }
        var zoneLeft = subscreenZoneLeft();
        var zoneBottom = subscreenZoneBottom();
        // No horizontal overlap, or no vertical overlap -> clear.
        if (x + w <= zoneLeft || x >= _canvasWidth) {
            return false;
        }
        if (y + h <= 0 || y >= zoneBottom) {
            return false;
        }
        return true;
    }

    //! Top edge of the vertical band that is safe for primary content.
    //!
    //! On devices with a sub-screen window this is pushed below the reserved
    //! top-right quiet zone, so the main readout is never laid out underneath
    //! the physical cutout. On devices without one it is simply the top of the
    //! safe square.
    function contentBandTop() as Number {
        var inset = pctMin(BAND_INSET_F);
        if (hasSubscreenZone()) {
            var belowZone = subscreenZoneBottom() + inset;
            return belowZone > safeTop() ? belowZone : safeTop() + inset;
        }
        return safeTop() + inset;
    }

    //! Horizontally centre a block of a given width, using the safe square.
    function centeredX(blockWidth as Number) as Number {
        return safeLeft() + (safeWidth() - blockWidth) / 2;
    }

    //! Height in pixels of the given font, resolved from font metrics rather
    //! than a hardcoded constant.
    function fontHeight(dc as Graphics.Dc, font as Graphics.FontType) as Number {
        return dc.getFontHeight(font);
    }
}
