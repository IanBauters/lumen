# Lumen

Mac app for DMX lights with an ENTTEC DMX USB Pro and an Intech Grid PBF4.
First version (0.1): venues, show files, 4 programmable PBF4 columns, Edit/Show mode.

## Build and install

Needs the Command Line Tools (no Xcode). In Terminal, in this folder:

```
./build.sh
```

macOS asks for an administrator name and password, then Lumen is in /Applications.
The app runs on Intel (2019 iMac) and Apple silicon. `./build.sh --no-install` only builds it into `build/`.

## How it works

- **Venue** (Edit venue…): the lights in a room, with number, name, group, type/DMX mode and start address. Stays on this Mac in `~/Library/Application Support/Lumen/venues.json`.
- **Show file** (`.lumen`): the 4 columns — name, colour, fade time and which fixture numbers. Saves automatically.
- **Show mode**: only the knobs, faders and buttons work. **Edit mode**: everything is live.
- **Knob** = fade time 0–20 s · **Fader** = level, fading over the knob time in both directions · **Button** = 100% while held, instantly.
- A light in two columns: last touched sets the colour, highest level wins.
- Without a PBF4 the on-screen controller works with the mouse; with a PBF4 it mirrors the hardware. Physical controls use pickup: they take over once moved past the current value.

## DMX

The Pro shows up as `/dev/cu.usbserial-…` (Apple's own driver, nothing to install). Lumen finds it by itself and reconnects if it's unplugged. Output is 40 frames per second, label 6 (standard DMX, no RDM).

Fixture types are generic for now (RGB, RGBW, Dimmer + RGBW, …). Exact profiles for the Algam Slimpar and Briteq BT-Theatre come once the models and modes are known.

## PBF4

Default MIDI mapping (change it with the slider icon at the top → click a box → move the control):
knobs CC 32–35, faders CC 36–39, buttons CC 40–43, MIDI channel 1.

LED colours (the LED above each fader) are sent as CC 100–111 on MIDI channel 16: per column red, green, blue (0–127). The PBF4 needs a small Grid Editor script to show them; that comes once the controller is here.

## Manual

Read the [user manual](docs/Lumen-manual.md).
