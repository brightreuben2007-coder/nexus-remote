NEXUS REMOTE ADD-ON: UI DESIGN
==============================

This extends NEXUS_Remote_Codex_Build_Prompt.txt. All of its working rules
still apply.


WHAT TO DO NOW
--------------
Finish your current phase first. Then note in progress.md that this design
applies to every screen from Phase 1 on. Do not build screens early.

Reference images are in docs/design/:
  Nexus_PC_Pairing_Interface.png
  NEXUS_Industrial_Remote_Dashboard.png
  Connected_Gamepad_Interface.png
They show the mood and layout. Where an image and this file disagree, THIS FILE
WINS. If an image is missing, tell me.


1. THE IDEA
-----------
The app should feel like a well-made piece of hardware: flat, solid, quiet.
Do not use default Material styling, ripples, gradients, glass effects, neon,
glows, large rounded cards or emoji. No Xbox or PlayStation logos.


2. TOKENS (define once in core/theme, never hardcode in widgets)
----------------------------------------------------------------
Colours
  background    #161513
  surface       #22211E
  well          #0F0E0D   (stick wells, meter tracks)
  outline       #56524A
  text          #E6DCC8
  textMuted     #9A9386
  accent        #FF6A00   (default active, pressed, connected)
  accentFill    #B94700   (default pressed button face)
  lampOff       #5A564F

Android players can change the accent from the dashboard or the gamepad
pause menu. Offer eight swatches and custom six-digit RGB input. Reject
pure white and black, lift dark highlights for contrast and derive a darker
pressed face for readable labels. Preview both values before applying them.
Save locally across restarts. Select Orange to restore the original pair.

Type (bundle the font files and licences; no downloading at runtime)
  Titles, labels, buttons: Barlow Condensed SemiBold/Bold, uppercase,
  letter spacing 1.
  Readouts and body text: IBM Plex Mono.
  Sizes: title 36, button 20, label 14, readout 16, body 14.

Shape
  Outline 1.5 dp. Radius 8 dp. Spacing steps 4, 8, 12, 16, 24.
  Primary buttons have chamfered (cut) corners of 12 dp.
  Depth: a solid 3 dp darker bottom edge, not a soft shadow.

Press behaviour (all controls)
  On touch down, instantly: move down 2 dp, shrink the bottom edge to 1 dp,
  turn the outline accent. No fade-in delay. Haptic tick.
  Release animates back in 80 ms.
  Disabled: 40% opacity, no haptic.


3. SHARED STATUS BAR
--------------------
Lamp, PC name, divider, latency.
  Not paired    grey lamp, "NOT PAIRED", no latency
  Connecting    blinking accent lamp, "CONNECTING"
  Connected     solid accent lamp, PC name, "8 ms"
  Lost          grey lamp, "DISCONNECTED", tap to retry
Always pair colour with words. Never show fake values; use "--".


4. GAMEPAD (landscape, immersive)
---------------------------------
Positions are control CENTRES in dp on a 780 x 360 reference canvas. Scale
uniformly, keep inside safe areas and away from system gesture edges.

  Control       Centre (x, y)   Size
  LT            66, 34          92 x 48
  LB            180, 34         92 x 48
  Status bar    390, 32         240 x 36
  RB            600, 34         92 x 48
  RT            714, 34         92 x 48
  Left stick    120, 128        130 diameter
  D-pad         122, 267        116 x 116
  L3            215, 182        40 circle
  BACK          321, 108        100 x 40
  START         459, 108        100 x 40
  MENU          390, 165        80 x 32
  Y             663, 91         52 circle
  X             612, 136        52 circle
  B             714, 136        52 circle
  A             663, 181        52 circle
  Right stick   663, 288        116 diameter
  R3            565, 288        40 circle

- Order is mirrored: LT, LB on the left and RB, RT on the right.
- Every touch target is at least 48 x 48 dp, even if drawn smaller. Targets
  must not overlap.
- LT and RT are analogue: touch and slide down to increase. Show the amount as
  an accent fill. A quick tap gives 100%.
- Sticks: the positions above are resting positions. On touch, the stick
  centres under the thumb within its own area, never covering another control.
  Show direction with an accent arc on the knob.
- MENU needs a long press (600 ms) to avoid accidents. It opens: edit layout,
  settings, exit.
- Keep the middle and lower centre empty.


5. HOME (portrait)
------------------
Top to bottom: "NEXUS" wordmark with two thin rules each side, status bar, a
large PAD button (the only one with a permanent accent outline), a row of five
mode buttons (TOUCH, KEYS, MEDIA, SYSTEM, APPS), then CPU and RAM meters.
- No toggle switches. Mode buttons are navigation and light only when pressed.
- Modes not yet built are disabled. Meters show "--" until Phase 8.


6. PAIRING (portrait)
---------------------
Wordmark, status bar (NOT PAIRED), "PAIR YOUR PC", short accent rule, "Scan the
code shown on your computer", square camera view with four corner marks,
"ENTER MANUALLY" button.
- Design states for: camera permission refused, expired code, wrong
  certificate, PC unreachable. Say what happened and what to do next.


7. ALL OTHER SCREENS
--------------------
Use the same tokens, status bar, header and press behaviour. Before building a
screen with no mockup, describe its layout in a few lines and wait for my
approval.


8. CHECKS
---------
- Test on the S22 at default and large font size. Nothing clipped.
- Add golden tests for pairing, home and gamepad once I approve them.
- At the end of each UI phase, ask me for device screenshots and fix the
  differences.
