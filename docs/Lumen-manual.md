# Lumen — user manual

Version 0.2. This manual uses ASD-STE100 Simplified Technical English.

## 1 General

### 1.1 Purpose

Lumen is a Mac application. It controls DMX lights and plays audio cues.

Lumen uses this equipment:

- An ENTTEC DMX USB Pro interface.
- An Intech Grid PBF4 MIDI controller. This controller is optional.
- DMX lights.

### 1.2 Requirements

- A Mac with macOS 14 or later. An Intel Mac from 2019 is sufficient.
- One free USB port for the ENTTEC DMX USB Pro.
- One free USB port for the PBF4, if you use it.

### 1.3 Terms

| Term | Meaning |
|---|---|
| Show | A file that contains the column settings and the audio cues. The file name ends in `.lumen`. |
| Venue | The list of lights in one room. The venue stays on this Mac. |
| Bar | One row of lights, for example a truss. |
| Column | One of the 4 control strips: knob, fader and button. |
| Cue | One item in the audio list: an audio file or a silence. |
| DMX address | The first DMX channel of a light. |

## 2 Installation

1. Download the DMG file from the releases page.
2. Open the DMG file.
3. Drag Lumen to the Applications folder.
4. Start Lumen.
5. If macOS shows a warning, right-click Lumen and select **Open**.

## 3 The window

The window has 3 pages. Use the buttons at the top to go to a page.

| Page | Button | Purpose |
|---|---|---|
| Show | **Show** (left) | Operate the lights and the audio during a performance. |
| Lights | **Lampen** (right) | Program the columns and the lights. |
| Audio | **Audio** (right) | Program the audio cues. |

When you go from the Show page to a different page, Lumen asks for confirmation.

The status dots are at the top right:

- **DMX** is green when the ENTTEC DMX USB Pro is connected.
- **PBF4** is green when the PBF4 controller is connected.

Click the show name at the top to change the name of the show.

## 4 Venue

### 4.1 Make a venue

1. Go to the Lights page.
2. Click **Zaal bewerken…**.
3. Click **Edit** to confirm.

### 4.2 Add bars

1. In the bars list, type a name in the field **Nieuwe balk**.
2. Click **Toevoegen**.
3. Put the bars in sequence. The bar that is nearest to the computer is the first bar.
4. Use the arrow button to set the direction of the DMX cable on that bar.

### 4.3 Add lights

1. Select the lamp type in the list. Known lamps are at the top of the list.
2. Set the DMX mode on the lamp to the same mode.
3. Select the bar.
4. Type the quantity of lights.
5. Click **Toevoegen**.

Lumen gives the lights DMX addresses in sequence.

### 4.4 Cable sequence

The sequence of the light list is the sequence of the DMX cable. The first light connects to the ENTTEC.

- Use the arrow buttons to move a light up or down.
- Use the reverse button of a bar to reverse the sequence of all lights on that bar.

### 4.5 Known lamps

| Lamp | Modes in Lumen |
|---|---|
| Briteq BT-Theatre 50WW | 1CH (8b), 2CH (8b), 2CH (16b), 3CH (16b) |
| Algam Slimpar 1210 Quad | 8CH |

For all other lamps, select a generic type. The generic type must have the same channel sequence as the lamp.

### 4.6 Smooth fades (16-bit)

The **Vloeiendheid** column shows the smoothness of each light:

| Indication | Meaning | Action |
|---|---|---|
| **16-bit** (green) | The mode has fine channels. Fades are smooth. | No action. |
| **Kan 16-bit** (orange) | The lamp has a 16-bit mode, but it is set to an 8-bit mode. | Set the 16-bit mode in the menu of the lamp. Then click the indication. Then examine the DMX addresses. |
| **Fijnere stappen** (check box) | 8-bit lamp. Lumen uses the dimmer and the colour channels together to make finer steps near black. | Keep the check box on. Set it to off only if the lamp operates incorrectly. |
| **8-bit** (grey) | The lamp has no 16-bit mode. | No action is possible. |

NOTE: Lumen cannot change the mode in the menu of a lamp. You must do this on the lamp.

## 5 Lights page

### 5.1 Select the lights for a column

1. Click a column on the controller. A grey frame shows the selected column.
2. Click the lights on the map. The selected lights pulse.
3. Click a light again to remove it from the column.

- **Alles** selects all lights.
- **Geen** removes all lights from the column.
- Click the black area around the controller to cancel the selection.

A small dot on a light shows that the light is also in a different column.

### 5.2 Pulse in the room

When **Pulseren in de zaal** is on, the selected lights also pulse in the room. The pulse stops on the Show page.

### 5.3 Colour

1. Click the colour circle above the column.
2. Select a colour in the colour window.

If the lights cannot make the colour, Lumen shows a warning and a better colour.

If a column contains only lights without colour, the circle is white. You cannot click it.

### 5.4 Knob mode

Set the knob mode with **Knoppen** at the bottom of the Lights page. The setting is in the show file.

| Mode | Knob function |
|---|---|
| **Fadetijd** | The knob sets the fade time, from 0 s (Direct) to 20 s. |
| **Kleur** | The knob selects 1 of 12 colours. All changes are instant. |

The 12 colours, from left to right: white, red, orange, yellow, lime, green, teal, cyan, sky blue, blue, purple, pink.

## 6 Show page

### 6.1 Lights

| Control | Function |
|---|---|
| Fader | Sets the light level. The level changes over the fade time. |
| Button | Sets the light to 100 % while you push it. |
| Knob | Sets the fade time or the colour. Refer to 5.4. |
| **BLACKOUT** | Sets all lights to off. Click again to set the lights on again. |

When 2 columns use the same light:

- The highest level is used.
- The colour of the last column that you touched is used.

### 6.2 Audio

| Key or button | Function |
|---|---|
| Space or **GO** | Starts the next cue. |
| Esc or **STOP** | Fades out all audio. Push again during the fade to stop immediately. |

- Click a grey cue to make it the next cue.
- Click the **✕** of a cue to stop only that cue.

## 7 Audio page

### 7.1 Add cues

1. Click **Bestanden toevoegen…**, or drag audio files into the list.
2. Lumen copies the files into the show.

To add a silence, click **+ Stilte**. A silence fades out all audio over its length. The default length is 3 s.

### 7.2 Cue settings

| Setting | Function |
|---|---|
| **Herhalen** | The cue plays again and again. |
| **Stop bij volgende GO** | The cue fades out when the next GO starts a different cue. |

### 7.3 Listen to a file

1. Click **▶** in front of the cue.
2. Click or drag on the bar to go to a different position.
3. Click **■** to stop.

The preview does not change the show. It stops when you push GO or go to a different page.

### 7.4 Output

Select the audio output at the bottom of the Audio page. Set the fade time of Esc/STOP next to it.

## 8 PBF4 controller

### 8.1 MIDI input

Default settings, MIDI channel 1:

| Control | Column 1 | Column 2 | Column 3 | Column 4 |
|---|---|---|---|---|
| Knob | CC 32 | CC 33 | CC 34 | CC 35 |
| Fader | CC 36 | CC 37 | CC 38 | CC 39 |
| Button | CC 40 | CC 41 | CC 42 | CC 43 |

To change a setting, open **MIDI-instellingen…** and use MIDI learn.

A control can also send pitch bend (14-bit, 16,384 steps). This gives smoother fades than CC (128 steps). Use a different MIDI channel for each control that sends pitch bend.

If a control sends CC, Lumen makes the small steps smooth.

### 8.2 LED output

Lumen sends the LED colours as CC 100 to CC 111 (red, green, blue for each column):

| LED | MIDI channel |
|---|---|
| Above the fader | 16 |
| Above the knob | 15 |
| In the button | 14 |

NOTE: The Grid needs a script that receives these messages and sets the LEDs.

## 9 Export for a player

1. Click **•••** at the top right.
2. Click **Exporteren voor speler…**.
3. Save the file.

The file contains the show and the venue. A player, for example a Raspberry Pi, can use this file.

## 10 Troubleshooting

| Problem | Possible cause | Action |
|---|---|---|
| The DMX dot is red. | The ENTTEC is not connected. | Connect the ENTTEC. Wait 2 seconds. |
| A light does not come on. | The DMX address or the mode is incorrect. | Examine the address and the mode on the lamp and in **Zaal bewerken…**. |
| A fade shows steps near black. | The lamp uses an 8-bit mode. | Refer to 4.6. |
| The colour circle cannot be clicked. | The column contains only lights without colour, or the knob mode is **Kleur**. | No action is necessary. |
| Space does not start a cue. | You are not on the Show page. | Go to the Show page. |
