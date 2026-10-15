import Toybox.Lang;

//! Seven-segment glyph data (the flyweight).
//!
//! Every digit on screen shares the same immutable segment pattern table below;
//! no per-digit objects are ever allocated. A glyph is a plain integer bitmask
//! where each bit says whether one of the seven segments is lit:
//!
//!      --A--
//!     F|   |B
//!      --G--
//!     E|   |C
//!      --D--
//!
//! This is a `module` rather than a class: it is a pure namespace of constants
//! and free functions, so there is nothing to instantiate and no per-call
//! allocation.
module SevenSegmentGlyph {

    // Segment bit positions.
    enum {
        SEG_A = 1,      // top
        SEG_B = 2,      // top-right
        SEG_C = 4,      // bottom-right
        SEG_D = 8,      // bottom
        SEG_E = 16,     // bottom-left
        SEG_F = 32,     // top-left
        SEG_G = 64      // middle
    }

    // A blank cell (leading zeros suppressed).
    const BLANK = 0;
    // The dash used as a separator when a group is blank.
    const DASH = SEG_G;

    // Patterns for '0'..'9'. Index == digit value.
    // Constant for the life of the program and never mutated.
    // (Monkey C has no binary literals, so these are written in decimal with the
    // segment letters spelled out beside each entry.)
    const DIGITS = [
        0x3F, // 0: 0011 1111 (A, B, C, D, E, F)
        0x06, // 1: 0000 0110 (B, C)
        0x5B, // 2: 0101 1011 (A, B, D, E, G)
        0x4F, // 3: 0100 1111 (A, B, C, D, G)
        0x66, // 4: 0110 0110 (B, C, F, G)
        0x6D, // 5: 0110 1101 (A, C, D, F, G)
        0x7D, // 6: 0111 1101 (A, C, D, E, F, G)
        0x07, // 7: 0000 0111 (A, B, C)
        0x7F, // 8: 0111 1111 (A, B, C, D, E, F, G)
        0x6F  // 9: 0110 1111 (A, B, C, D, F, G)
    ];


    //! Look up the segment pattern for a decimal digit (0-9).
    //! Out-of-range values return BLANK rather than throwing, so the renderer
    //! never needs a try/catch on a hot path.
    function forDigit(digit as Number) as Number {
        if (digit < 0 || digit > 9) {
            return BLANK;
        }
        return DIGITS[digit];
    }

    //! True when the given segment bit is lit in the pattern.
    function isLit(pattern as Number, segment as Number) as Boolean {
        return (pattern & segment) != 0;
    }
}
