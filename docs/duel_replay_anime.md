# Niblit Hunt — 1–1 Counter-vs-Counter Duel Replay (Anime Storyboard & Prompt Script)

**Match Reference:** `PID 12940` (`tick 162 → 3159`, `150.0s`)  
**Matchup:** Hunter (Helium, `127.0.0.1:42423 → 42421`) vs. **Brambletusk** (Hydrogen, `127.0.0.1:42420 → 42422`)  
**Set Result:** **1–1 Split**  
- **Round 1 Winner:** Brambletusk (`186 / 1250 HP` remaining, `81.7s`)  
- **Round 2 Winner:** Hunter (`20 / 100 HP` remaining, `tick 3159`, `150.0s`)

## Match Totals
| Metric | Result |
|---|---:|
| **Attacks / Hits Landed** | `31` sent / `13` hits |
| **Forward Dodges (`DODGE_FWD`)** | `34` |
| **Parry-Counters (`PARRY_COUNTER`)** | `16` |
| **Counter-the-Counter (`c_cancels`)** | `6` (`COUNTER_DODGE_CANCEL` & `COUNTER_PARRY` vs `tusk_lunge` / `tail_sweep`) |
| **Feint Delays (`FEINT_DELAY`)** | `9` |
| **Auto-Heals** | `4` |
| **Auto-Vaults** | `3` |

---

## Creative Direction (Japanese Anime Style)
- **Visual Style:** High-contrast cel-shaded dark fantasy anime (*Ufotable* / *MAPPA* inspired). Razor-sharp black ink outlines, sweeping smear frames on halberd arcs, hand-drawn dust plumes, crimson-gold parry sparks, and dramatic camera whip-pans.
- **Setting:** **Eastern Ridge** at dusk — slate-blue storm clouds, wind-whipped grass, jagged mossy boulders, and warm amber rim lighting catching the metallic edge of the hunter's halberd and **Brambletusk's** splintered bramble-armored crest.
- **Audio Cues:**
  - Heavy bass drop on **`crest_slam`**
  - Metallic bell-ring clang on **`PARRY_COUNTER`**
  - High-pitched wind-slice whoosh on **`DODGE_FWD`**
  - Heartbeat thump when Hunter HP hits **`20 / 100`**
  - Silence-into-shatter on the final blow

---

## Scene-by-Scene Storyboard & AI Video Prompts

### Scene 1 — Cold Open & Opening Clash (`Ticks 162–315`)
> **Prompt:** Wide anamorphic anime shot, Eastern Ridge arena at dusk, wind sweeping tall grass. A lone hunter in dark ranger armor sprints forward from 40 meters away, gripping a long halberd gleaming with amber light. Opposite stands Brambletusk, a massive armored boar-beast covered in jagged thorns and dark wood plates. Sudden cut to tight close-up as Brambletusk whips its massive tail in a sweeping arc—the hunter explodes forward in a low blue-white blur, phasing through the dust cloud (`COUNTER_DODGE_CANCEL`) and emerging behind the beast.

### Scene 2 — Round 1: The Counter-vs-Counter Trade (`Ticks 729–1794`)
> **Prompt:** Dynamic handheld anime tracking shot. Brambletusk charges forward with a brutal `tusk_lunge`, glowing crimson eyes leaving light trails. At the last millisecond, the hunter plants a boot, slides diagonally, and slams the halberd shaft upward (`COUNTER_PARRY`). White-gold sparks erupt across the screen in a 2-frame impact flash. Both fighters freeze mid-stance, then trade feints—the hunter drops into a low crouch (`FEINT_DELAY`), baiting the boss—before unleashing a blazing `h2` overhead cleave (`-214 HP`) that cracks Brambletusk's shoulder plate. Rapid montage: hunter drinks a glowing green potion at `36/100 HP`, dodges twice, and clashes head-on as Brambletusk leaps high and drives a shattering `crest_slam` into the earth. Shockwave dust engulfs the frame. Blackout.
>
> **Title Card:** `ROUND 1 — BRAMBLETUSK (186 / 1250 HP REMAINING)`

### Scene 3 — Round 2: On the Brink (`Ticks 2484–2727`)
> **Prompt:** Muted, desaturated anime lighting with slow-motion raindrops drifting sideways. The hunter stands battered at `20/100 HP`, breathing heavily, crimson potion vial shattering empty on the rocks. From 34 meters away, Brambletusk bellows and charges. The hunter sprints straight into the monster, vaults cleanly over a fallen log (`AUTO_VAULT`), flips mid-air with trailing embers, and lands in a low battle stance.

### Scene 4 — The 10-Second Comeback (`Ticks 2985–3159`)
> **Prompt:** Frenetic sakuga-level anime climax, rapid camera orbit with speed lines and impact frames. At point-blank `2.3m` range, the hunter weaves through a flurry of sparks: **dodge-cancel** under a swipe → **parry-clang** that shoves Brambletusk's jaw sideways → split-second **feint pause** as the wind stops → blazing combo explosion: horizontal slash `l2` (`-50`), rising cut `l1` (`-44`), heavy spinning cleave `h1` (`-82`). Brambletusk retaliates with a desperate `tusk_lunge`—the hunter deflects it with a blinding **COUNTER_PARRY**, launches forward in a **DODGE_FWD** dash straight through the boss's shadow, and finishes the swing in dramatic silhouette. Brambletusk collapses in slow motion as glowing embers drift into the night sky.
>
> **Title Card:** `ROUND 2 — HUNTER (20 / 100 HP REMAINING) • SET TIED 1–1`
