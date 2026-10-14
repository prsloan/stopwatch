# Stopwatch

A Garmin Connect IQ **watch app** written in Monkey C, targeting Garmin watches.

**Primary target: Instinct 3 Solar (45mm / 50mm)** — the device this app is
built and sideloaded against. It is a 176x176, 1-bit (black/white) MIP display
with a semi-octagon shape and no touch input, so the UI is designed around
physical buttons and monochrome graphics.

The stopwatch renders the elapsed time as an **old digital seven-segment
display**, and is deliberately structured around a *flyweight* so the memory
footprint stays tiny.

## Design

### The seven-segment flyweight

There is exactly **one graphical definition** of a digit in the whole app: the
segment bitmask table in `SevenSegmentGlyph`. A digit is a plain integer where
each bit says whether one of the seven segments is lit:

```
     --A--
    F|   |B
     --G--
    E|   |C
     --D--
```

`SevenSegmentRenderer` walks the same seven rectangles for every cell and masks
them with the pattern for the current digit. No per-digit objects are allocated:
the renderer is stateless and shared, and the six-digit layout is computed once
in `onLayout` and reused on every repaint. A repaint performs **no heap
allocation**, which keeps the app responsive and avoids GC pauses while timing.

### Timing accuracy

`StopwatchModel` never accumulates time tick-by-tick. It stores an anchor and
derives elapsed time from the difference between two `System.getTimer()`
readings. `System.getTimer()` is a monotonic millisecond counter, so:

- a dropped frame or slow repaint cannot make the clock drift;
- changing the timezone or correcting the clock does not affect the reading;
- the refresh cadence (50 ms) controls only *smoothness*, never *accuracy*.

### Display layout

On the 176px MIP panel, a full `HH:MM:SS` of six digits would force 24px digits
and cramped strokes. Instead the common case gets the whole panel, while staying
clear of the top-right sub-screen window:

```
   ┌─────────┐
   │  1 2 : 3│4      <- four large seven-segment digits (MM:SS)
   │      . 5│6      <- centiseconds, small
   │         │
   │ H12     │       <- hour badge (lower-left), only after the first hour
   └─────────┘   ▲
                 └─ sub-screen cutout (top-right quiet zone)
```

Hours appear as a small badge only once the stopwatch passes 60 minutes.

### Buttons (Instinct 3 Solar)

| Button          | Action                          |
| --------------- | ------------------------------- |
| GPS / SELECT    | Start / stop                    |
| DOWN            | Reset (only while stopped)      |
| UP              | reserved (no-op)                |
| BACK / ESC      | Exit                            |

Reset is intentionally ignored while running so a stray press cannot wipe a
time the user is watching.

## Project layout

```
manifest.xml                    App id, entry class, supported products
monkey.jungle                   Build configuration
source/
  StopwatchApp.mc               AppBase entry point; builds model + view + delegate
  StopwatchModel.mc             Timing state (anchored, monotonic)
  StopwatchView.mc              Proportional layout, refresh cadence, composition
  StopwatchDelegate.mc          Button handling
  ScreenMetrics.mc              Safe-area + proportional sizing + font metrics
  SevenSegmentGlyph.mc          THE FLYWEIGHT: digit -> segment bitmask module
  SevenSegmentRenderer.mc       Stateless segment drawing (7 fillRectangle calls)
  SevenSegmentCell.mc           Tiny per-slot geometry holder
resources/
  strings/strings.xml           Localized strings
  drawables/drawables.xml       Launcher icon definition (+ launcher_icon.svg)
build.sh                        Build / run helper
```

## Proportional layout, the cutout, and typography

No class hardcodes a pixel size. `ScreenMetrics` owns all geometry and resolves
fractions of the available drawing area to pixels exactly once, in `onLayout`.

### The sub-screen cutout

The Instinct has a small **circular window physically overlaid on the display**.
On the Instinct 3 Solar it occupies the top-right **35% x 35%** of the canvas
(measured from the device profile; the other Instinct models are similar,
~25-39%). `ScreenMetrics` therefore reserves the top-right corner as a quiet
zone and pushes primary content below it via `contentBandTop()`. Nothing
important is ever laid out behind the window, and `overlapsSubscreen()` is used
as a defensive guard in `onLayout` in case the fractions are ever retuned.

That zone is also why the hour badge lives in the **lower-left**, not the corner
where a watch face would conventionally put it.

### Round and semi-octagon bezels

The safe area is an inscribed square whose factor depends on
`System.getDeviceSettings().screenShape`:

| Screen shape                     | Safe factor |
| -------------------------------- | ----------- |
| `SCREEN_SHAPE_ROUND`             | 0.70        |
| `SCREEN_SHAPE_SEMI_ROUND`        | 0.80        |
| `SCREEN_SHAPE_SEMI_OCTAGON`      | 0.88        |
| `SCREEN_SHAPE_RECTANGLE`         | 0.94        |

### Typography

Text is never placed with hardcoded pixel offsets. The hour badge is anchored
using `Dc.getFontHeight()` so it aligns flush with the safe square regardless of
which font the platform substitutes. The big digits are sized by *solving* for
the digit height that fills the available width and clamping it to the available
vertical band, so a layout tweak cannot overflow the screen.

## Prerequisites

1. **Connect IQ SDK** — install via the
   [Garmin SDK Manager](https://developer.garmin.com/connect-iq/sdk/) (this repo
   was set up against SDK **9.2.0**). The active SDK path is read from
   `~/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg`.
2. **A developer signing key** — required to compile a `.prg`:

   ```sh
   openssl genrsa -out developer_key.pem 4096
   openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem \
           -out developer_key.der -nocrypt
   ```

   `build.sh` looks for `developer_key.der` in the repo root. Override with
   `DEVELOPER_KEY=/path/to/key.der`. **Never commit your key.**
3. *(Optional)* **Connect IQ simulator** for `./build.sh run`, and the
   [Monkey C VS Code extension](https://marketplace.visualstudio.com/items?itemName=garmin.monkey-c).

## Build & run

```sh
./build.sh build                       # compile for the default device -> bin/
./build.sh build instinct3amoled45mm   # compile for another device
./build.sh run instinct3solar45mm      # compile and launch in the simulator
./build.sh devices                     # list installed device ids
```

## Supported devices

Defined under `<iq:products>` in `manifest.xml`:

| Device id                 | Notes                                            |
| ------------------------- | ------------------------------------------------ |
| `instinct3solar45mm`      | **Primary target** (45mm / 50mm, 176x176, 1-bit) |
| `instinct3amoled45mm`     | Same form factor, AMOLED                         |
| `instinct2` / `instinct2s` / `instinct2x` | Same 176x176 semi-octagon family |

All currently-listed devices share the 176x176 semi-octagon screen. When adding
a device with a different form factor, verify the layout in the simulator — the
Instinct's 1-bit palette means colour-based designs will not render as intended,
and the layout constants in `StopwatchView` assume a ~176px width.

## Next steps / ideas

- Lap support (a list of lap times using the small digit renderer).
- Use the UP button for laps.
- Wake the backlight briefly on start/stop.
- Configurable `MM:SS` vs `HH:MM:SS` layout for round, larger displays.
