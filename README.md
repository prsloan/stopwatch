# Stopwatch

A Garmin Connect IQ **watch app** written in Monkey C, targeting Garmin watches.

**Primary target: Instinct 3 Solar (45mm / 50mm)** — the device this app is
built and sideloaded against. It is a 176x176, 1-bit (black/white) MIP display
with a semi-octagon shape and no touch input, so the UI is designed around
physical buttons and monochrome graphics.

This is the initial skeleton ("hello world") project — a standard watch app that
shows a layout and an example menu. It is a starting point for development.

## Project layout

```
manifest.xml                 App id, type, entry class, supported products, permissions
monkey.jungle                Build configuration (project.manifest)
source/
  StopwatchApp.mc            AppBase entry point (getInitialView)
  StopwatchView.mc           View — layout + drawing (onUpdate)
  StopwatchDelegate.mc       BehaviorDelegate — input handling
  StopwatchMenuDelegate.mc   MenuInputDelegate — menu selection handling
resources/
  strings/strings.xml        Localized strings
  menus/menu.xml             Main menu definition
  drawables/drawables.xml    Bitmap/drawable definitions (+ launcher_icon.svg, monkey.png)
  layouts/layout.xml         Declarative view layout
build.sh                     Build / run helper script
```

## Prerequisites

1. **Connect IQ SDK** — install via the
   [Garmin SDK Manager](https://developer.garmin.com/connect-iq/sdk/) (this repo
   was set up against SDK **9.2.0**). The SDK manager writes the active SDK path
   to `~/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg`.
2. **A developer signing key** — required to compile a `.prg`:

   ```sh
   openssl genrsa -out developer_key.pem 4096
   openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem \
           -out developer_key.der -nocrypt
   ```

   `build.sh` looks for `developer_key.der` in the repo root. Override with
   `DEVELOPER_KEY=/path/to/key.der`. **Never commit your key.**
3. *(Optional)* **Connect IQ simulator** for `./build.sh run`, and the
   [Monkey C VS Code extension](https://marketplace.visualstudio.com/items?itemName=garmin.monkey-c)
   for editing/builds from the editor.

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

All currently-listed devices share the 176x176 semi-octagon screen, so the UI
scales across them. When adding a device with a different form factor, verify
the layout in the simulator — the Instinct's 1-bit palette means colour-based
designs (like the stock Connect IQ templates) will not render as intended.

## Next steps

- Rename `Stopwatch*` classes / `@Strings.AppName` if you want a different name.
- Give the app a stable UUID (`iq:application id`) before publishing.
- Replace the placeholder layout/menu with real stopwatch UI and logic.
