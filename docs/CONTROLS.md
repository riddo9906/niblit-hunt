# Controls

All gameplay actions work on keyboard/mouse and Xbox gamepad. Menus are also
usable with keyboard/mouse or gamepad.

## Gameplay

| Action | Keyboard / mouse | Xbox gamepad |
| --- | --- | --- |
| Move | W A S D | Left stick |
| Free camera | Mouse | Right stick |
| Sprint (hold) | Left Shift | LB |
| Sprint (double-tap) | Tap W twice quickly | Flick left stick forward twice |
| Dodge (direction + i-frames) | Space | B |
| Tackle / clash guard | Z | Keyboard Z |
| Light attack | Left mouse button | X |
| Heavy attack | Right mouse button | Y |
| Launcher (lifts the monster for air juggling) | V | Right trigger |
| Weapon throw / recall | X | Back (View) |
| Charge-and-dash finisher | Hold and release F | Hold and release RB |
| Interact / deathblow / confirm / carve / climb / vault | E | A |
| Swap owned weapon | Tab | L3 (press left stick) |
| Lock-on camera | Q | R3 (press right stick) |
| Heal (Herb Poultice) | R | D-pad Up |
| Sharpen (Whetstone) | T | D-pad Down |
| Place Snare Trap | G | D-pad Left |
| Throw Lull Pod | H | D-pad Right |
| Toggle controls screen | F1 | Share (MISC1) or Pause menu > Controls |
| Pause menu | Esc | Start (Menu) |
| Quick save | F5 | Pause menu > Save Game |
| Quick load | F9 | Pause menu > Load Last Save |

## Menu navigation

| Action | Keyboard / mouse | Xbox gamepad |
| --- | --- | --- |
| Move focus / click | Arrow keys or mouse | D-pad or left stick |
| Confirm | Enter or click | A |
| Back / close | Esc | B |

## Hunter notes

- Sprint drains stamina. Stamina regenerates after a short delay when you are
  not sprinting, climbing, or attacking. At zero stamina, sprint is locked
  until stamina recovers above 20.
- Dodge has i-frames at the start of the roll (0.05 s to 0.40 s). Direction
  comes from your movement input; with no input, the hunter backsteps.
- Combo timing: press light or heavy during a move to buffer the next attack.
  The next move starts at the current move's chain point. Light and heavy can be
  mixed when the move data allows it. Dodge cancels an attack from the midpoint
  of its active window through recovery.
- Finisher: hold F / RB to charge (the bar fills), then release to dash forward.
  A full charge gives maximum damage. The dash has super armour, so it does not
  flinch, but you still take damage.
- Sharpness: Keen (>=60%) deals x1.15, Honed (>=30%) x1.0, Dull x0.8, Blunt x0.6.
  Sharpen with T / D-pad Down; it takes 2.0 seconds and is interrupted by hits.
- Heal with R / D-pad Up; it takes 1.25 seconds and heals 48 health.
- Trap and capture: when Brambletusk limps and retreats, place a Snare Trap in
  its path. When it is held, throw two Lull Pods from within 9 m. You can also
  keep attacking to slay it, then carve the carcass three times with E / A.
- Climb: walk to the scout ladder in Brindlewatch and press E / A. Move forward
  or back to climb. Dodge drops off. Stamina drains while climbing.
- Vault: walk up to the fallen log on the trail and press E / A.
- Lock-on stays on the nearest monster until toggled off or the monster dies.

- Parry: press heavy just before a monster hit. A successful parry negates damage, shows "Parry!", and adds 38 posture. At full posture the monster breaks and a Deathblow prompt appears; press E / A to execute it. Red unblockable telegraphs cannot be parried by a normal parry; dodge them or tackle a heavy or aerial red attack into a struggle.
- Tackle and struggle: press Z to lunge forward with a brief clash guard. If a charge, dash, heavy, grapple or aerial attack lands during the guard, both fighters lock into a struggle. Press heavy (right mouse / Y) or light (left mouse / X) during the struggle to overpower the monster, add posture and open a counter attack with bonus damage. If the struggle times out, the hunter takes reduced damage and staggers.
- First-person attack camera: each hunter attack smoothly blends the camera into first person for the swing and back to third person afterward. While in first person, mouse or right stick aims the strike so the camera chooses the hit zone (head, body or tail).
- Attack transitions: every invoked attack completes its startup, active and early recovery frames before a new attack, dodge, jump, charge or tackle can begin. Buffered combo inputs start at the chain window, keeping a smooth continuous combo flow.
- Boss bar: Brambletusk's health and posture bars are wider for readability, and the struggle prompt appears on screen during a clash.
- Launcher and air attacks: V / right trigger starts Rising Cut (or Rising Fang), lifting the monster. Air light and heavy attacks follow the launcher chain while you are airborne.
- Weapon throw: X / Back sends a spinning weapon model to a nearby target, hits it, and recalls the weapon to the hand.
- Style meter: varied hits, parries, dodges, launchers, throws and deathblows raise the style rank (D to SSS). It decays after 2.5 seconds without a gain.
