English | [中文](usage.md)

# Using the badge

## Touch and buttons

| Action | List | Details |
|---|---|---|
| Tap a row | Opens that flight | Back to the list |
| Tap the title | Asks the sender for an update | Back to the list |
| Tap the clock | Next page | Back to the list |
| Swipe left or right | Turns the page | Previous or next flight |
| Swipe up or down | Turns the page | Back to the list |
| Press the upper button | Lights the screen, which goes dark after 60 seconds without use. Turns a lit screen off at once | Same |
| Hold the upper button | Brighter, in ten steps: 5, 10, 15, 20, 30, 40, 50, 60, 80, 100% | Same |
| Hold the upper button for about 3.5 seconds | Asks whether to switch off, see below | Same |
| Press the upper button twice | Keeps the screen on. Press twice again to undo | Same |
| Press the lower button | Next page | Next flight |
| Hold the lower button | Darker, down to 5% | Same |
| Hold a finger on the screen for about half a second | Opens the volume, see below | Same |
| Hold the lower button for 12 seconds, then let go | Enters rescue mode with USB plugged in, restarts without | Same |

The list turns its pages every 12 seconds. The details close after 30 seconds without use. The ring around the details counts down the last hour. The arcs to the right of the list stand for the pages. There are 1 to 5 pages of 6 flights, depending on how many flights there are.

Bluetooth and charging go on while the screen is dark, and new flights still arrive. Press either button to light the screen, and the list starts at its first page. Touch does not light it, to avoid accidents. While it is lit, every touch or press restarts the 60 seconds. Keeping the screen on ends when you turn it off with the button or the badge restarts. It pauses at 10% battery or less without USB.

Both buttons share one wire, so holding the upper button for more than 8 seconds also resets the badge.

## Without a sender

When an update fails or the sender disconnects, the badge keeps the last flights and removes those that have left by its own clock. When the data is too old, a red `STALE` appears at the bottom. At least the last page always stays, so the board never goes blank.

A restart or loss of power clears the flights. The badge then shows `WAITING FOR FLIGHT DATA` until the next update arrives.

## Switching on and off

- **Off:** hold the upper button for about 3.5 seconds and let go when `POWER OFF` appears. This is half a second after the brightness has reached its maximum. Tap `SWITCH OFF` or press the upper button again to confirm. Tap elsewhere, press the lower button or wait 8 seconds to cancel, which also restores the brightness. This works with a dark screen too.
- **On:** press either button, or plug in USB.
- Power goes off about 3 seconds after the screen turns black. The buttons do nothing in between. Switching off clears the flights, and they return once a sender connects.
- The badge cannot be switched off with USB plugged in. It asks you to unplug first.
- Do not hold the button for more than 8 seconds. That is the hardware reset, and the badge restarts.
- After it has switched itself off because of an empty battery, only USB starts the badge again. The buttons stay off so that repeated starts cannot drain the battery further.

## Sound

You only hear the badge when you do something. Turning a page, opening or closing the details, changing the flight and lighting the screen play the sound of the falling flaps. Pages that turn by themselves, details that close by themselves, the clock, new flight data and the charging screen are silent. The sound is synthesized, not recorded. See `firmware/tools/make_clicks.py`, or [listen to it](flaps.wav).

Hold a finger anywhere on the screen for about half a second to open the volume, which starts at 30%:

- Keep the finger down and slide up for louder or down for quieter, 10% per step. You can also let go and slide again.
- While the volume is open, the upper button makes it louder and the lower one quieter. Afterwards the buttons do their usual work again, so this does not clash with the brightness.
- Every step plays a sound at the new volume. 0 is silent, and the speaker then gets no power.
- Tap to close it, or leave it alone for 3 seconds.

## Battery

The arc at the bottom shows the battery. It turns yellow below 20% and red below 10%. A bolt next to the number means USB power. Plugging in USB shows a full-screen charging ring for a few seconds. Tap to close it.

- The percentage is worked out from the voltage, with one curve for charging and one for use, both taken from the original firmware. It is not accurate in the first minute after a start or after plugging or unplugging USB. After that it only rises while charging and only falls in use. It shows 99% at most until the battery is full.
- The badge charges while it is on, with the original currents: 200 mA, or 20 mA when the battery is very low. It stops at 4.20 V, which is 0.02 V below the original.
- Without USB it switches itself off at 3.5 V. Plugging in USB starts it again.
- When you plug in a badge with a very low battery, the charging ring and `LOW BATTERY` show for only 10 seconds, so that the backlight does not use up the charge. Press either button to see them again. The board starts by itself at 3.6 V.
- Leave USB plugged in if the badge stands somewhere with its screen always on.
