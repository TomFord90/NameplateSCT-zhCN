# NameplateSCT

## [1.75] (2026-12-08)

### New animation style: ClassicNumbers (`classicnumbers`)

- **Adapted from ClassicNumbers (`NameplateSCT.lua`, `Options/Settings.lua`, `Locales/enUS.lua`)** — selectable as **ClassicNumbers** across all animation dropdowns (`ability`, `autoattack`, `crit`, `heal`, `healCrit`, `miss`).
- **Normal hits spread into alternating lanes and pop upward** — consecutive non-crit hits on the same anchor spread across `{ 0, 60, -60, 120, -120 }` lanes and rise with `LibEasing.OutQuad` easing.
- **Crits fan around the nameplate** — consecutive crits on the same anchor fan outward (`0`, `+55`, `-55`, `+110`, `-110`, with a slight upward stagger) and stay anchored while `powSizing` pops their scale.
- **Fade-in + fade-out alpha curve** — fades in with `LibEasing.OutQuint` over the first 30% of the animation duration, then fades out with `LibEasing.InExpo`.
- **Clean pooling (`recycleFontString`)** — resets `classicLaneX`, `classicLaneY`, and `classicCrit` on recycle so pooled FontStrings never leak state between animations.

### Reliability & performance

- **Early dead/hidden anchor recycle (`AnimationOnUpdate`)** — skips alpha, sizing, and trajectory work when a number's anchor is hidden or its unit is dead, recycling immediately.
- **Duration floor (`Animate`)** — clamps `animatingDuration` to at least `0.05` s so a zero/negative speed setting cannot divide by zero.
- **Masque reskin gating (`AnimationOnUpdate`)** — skips `MSQGroup:ReSkin()` when `showIcon` is off or `MSQGroup` is nil.

### Version & verification

- **All seven `NameplateSCT*.toc` files report 1.75.**
- **Verification gates:** `wowlua_ls check .` passes with 0 errors and 0 warnings, `bash Tests/run.sh` passes 466 checks with 0 failures (12 new checks for `classicnumbers`), and `luac5.1 -p` passes on all Lua files.

## [1.74] (2026-12-08)

### Secret-access & analyzer hygiene

- **Pre-guarded `UnitAttackSpeed` results (`NameplateSCT.lua`)** — `strictSwingGap` and pet swing-gap resolution in `isYourDamageOrMiss` now check `canaccessvalue(mainSpeed)` / `canaccessvalue(petSpeed)` around the `pcall(UnitAttackSpeed, ...)` block before reading numeric values, removing redundant inner `canaccessvalue` checks.
- **Cleared `inject-field`, `undefined-field`, and `incomplete-signature-doc` hints (`NameplateSCT.lua`)** — declared `screenAnchors`, `migratedSettings`, `defaultsUpdated`, and `castFrame` on `NameplateSCT`, added `NameplateSCTFontString` and `NameplateSCTIcon` classes for pooled FontStrings and icon textures, narrowed `castFrame` in `RegisterCastAttribution`, and added `@return` annotations to `NameplateSCT:DrawHeal`, `NameplateSCT:HealEvent`, and `iconTexture`.
- **Diagnostics configuration & formatting (`NameplateSCT.lua`, `.wowluarc.json`)** — removed `multi-return-projection` from `.wowluarc.json` (`diagnostics.enable` and `diagnostics.severity`) and normalized comment alignment and line wrapping in `NameplateSCT.lua`.

### Version & verification

- **All seven `NameplateSCT*.toc` files report 1.74.**
- **Verification gates:** `wowlua_ls check .` passes with 0 errors and 0 warnings, `bash Tests/run.sh` passes 454 checks with 0 failures, and `luac5.1 -p` passes on all Lua files.

## [1.73] (2026-11-28)

### Attribution is gated on evidence the client fired for you

On Forever the only per-hit damage source is `UNIT_COMBAT`, and its payload is
`unitTarget, event, flagText, amount, schoolMask` — the **victim**, with no attacker field anywhere
in it. `C_CombatLog.GetCurrentEventInfo` is not in the public namespace, the `C_CombatLogSecure` copy
is `Environment = "SecureOnly"`, and `C_DamageMeter`'s `sourceGUID` lives on
`DamageMeterCombatSource`, a per-session aggregate rather than a hit. On the combat-log clients the
check is exact (`playerGUID == sourceGUID` in `CombatFilter`); on Forever the only thing that can
prove a number is yours is an event the client fired for *you*.

This release makes that the rule for every attributable source, and tightens the sources that
cannot be proven at all. In a 20–40-man raid every melee and every healer is on the same target, so
these are exactly the moments that decide whether a stranger's number lands on your plate.

### On-hit procs draw, on your own swing

Windfury extra attacks, paladin seal damage and weapon enchant procs never drew: every admission
rule needs a cast, an aura, an AoE window, a pet target or a swing of your own, and a proc has none
of them. A physical proc reached the swing rule but lost the race for the single swing token; a holy
proc (a seal hit) never reached it at all, because that rule only considers physical damage.

- **New Priority 4b in `isYourDamageOrMiss`.** A hit on your current target, while your auto attack
  is running, inside `SWING_WINDOW.PROC` (0.10 s) of your own swing, is admitted when it is a spell
  action or a non-physical school, up to `SWING_WINDOW.MAX_PROC_HITS` (2) per swing.
- **The window is opened only by `C_SwingTimer`'s `PLAYER_SWING`** — the one signal that says the
  swing was yours — and never by the inferred attack-speed beat.
- **The budget is exactly a Windfury proc.** Two extra attacks per proc, so two numbers; a third in
  that window could only be another player's proc.
- **Both extra attacks draw.** The per-alias duplicate collapse now compares the unit token as well
  as the action: a hit is reported once per token that names the same mob, so an alias repeat always
  arrives from a *different* token while the second extra attack arrives from the token just
  accepted. Alias repeats are still collapsed and still counted in the dashboard's `duplicates`.
- **A proc is not an auto attack.** It draws with the ability animation and the school colour of the
  damage it dealt, and a plain physical swing in that window stays refused — it is indistinguishable
  from another player's white hit, which is what 1.71's swing token exists to stop.

### Swing windows, sized for a raid

| Window | 1.72 | 1.73 | What it decides |
| :--- | ---: | ---: | :--- |
| `SWING_WINDOW.PLAYER` | 0.30 | **0.10** | how long after `PLAYER_SWING` a physical hit still counts as that swing |
| `SWING_WINDOW.PROC` | 0.30 | **0.10** | how long that swing's on-hit procs may follow it |
| `SWING_WINDOW.EARLY` | 0.15 | **0.10** | how early before your predicted beat a hit may land |
| `SWING_WINDOW.LATE` | 0.40 | **0.25** | how late after it a hit may land |

- **A strict white hit now needs your swing stamp, full stop.** The attack-speed beat model is no
  longer consulted once the client has shown it reports `PLAYER_SWING`: a physical hit with no
  pending stamp is refused rather than matched to an inferred beat. The beat model survives only for
  a client that never fires the event, so such a client keeps drawing instead of going silent.
- **A stamp authorises only the kind of attack that produced it.** `PLAYER_SWING` carries
  `swingType` (`MainHand` 0 / `OffHand` 1 / `Ranged` 2): a Ranged stamp cannot consume a melee hit
  and a melee stamp cannot consume a `RANGE` shot. A mismatched hit leaves the stamp pending for its
  real owner, so an Auto Shot and a melee swing in the same instant cannot borrow each other's
  number.
- **Both sides of every boundary are pinned**, on a fresh swing so the per-swing budget cannot mask
  the result.

### Latency was measured, then answered

`GetNetStats()` exposes the client's latency list, but whether latency should move the window
depends on which way the clock runs: if the damage lands a round trip after the local swing stamp,
everything before it is a blind spot where only somebody else's hit can appear. Rather than assume,
the addon records the observed delay between its `PLAYER_SWING` stamp and the damage event that
consumed it — `swinglag=<ms> n=<count> hist=<ten 20 ms buckets>+<overflow> net=<home>/<world>` in
*Copy details* — and the dashboard's **Window probe** narrows both windows in game for the test.

- **The answer: the damage rides the stamp.** A solo fight kept drawing at a 0.05 s window, so the
  stamp and its damage are handed over together rather than a round trip apart. Windows were
  halved, not centred on latency.
- **0.10 s ships rather than 0.05 s.** 0.05 s is verified, but two frames at 30 fps is already
  66 ms, so 0.10 s is the floor that does not punish a slow client. Latency stays a reported
  number, not an input: with the pair arriving together it has nothing to correct.

### Healing was the biggest remaining leak

- **The strict direct-heal window drops from 1.6 s to 0.8 s** (`HEAL_WINDOW.STRICT_CAST`). A direct
  heal lands with the cast that produced it, so 1.6 s was five times the exposure for no gain.
- **The HoT tail is bounded to one number per tick.** After one of your HoTs landed it used to admit
  *any* heal on that recipient for `HEAL_WINDOW.HOT` (12 s) — in a 40-man raid that is every
  healer's direct heal on the tank, drawn as yours, dozens of numbers from one cast. It now admits
  one per `HEAL_WINDOW.HOT_GAP` (1.8 s), roughly your HoT's own tick interval. The tail still cannot
  say *who* healed the recipient, so this bounds the rate instead of pretending to attribute it.
- **The heal timings live in one `HEAL_WINDOW` table**, which also kept the main chunk under Lua
  5.1's 200-local ceiling.

### The pet interval follows the pet's own attack speed

Strict admits one pet number per pet swing. The gap was a flat 0.75 s; it is now
`min(2.2, UnitAttackSpeed("pet") × 0.9)` with 0.75 s as the floor. A slow pet is throttled to its
real period — fewer of other players' hits on its target — while a fast pet is never throttled below
the old floor, and a client that cannot answer keeps the floor.

### A converted swing draws nothing, and a zero never draws

Raptor Strike, Heroic Strike, Cleave, Maul and Mongoose Bite ride your next melee swing and consume
it. The client reports that swing separately from the ability's damage, so the swing report was
drawn as a white hit — a number with no value behind it — and it also spent the swing token the
procs need.

- **`NEXT_SWING_ABILITIES`** lists those abilities (every rank id across the classic families); they
  are damage-capable by definition, so an explicit cast is recorded even when the client cannot
  answer `IsSpellHarmful`.
- **The converted swing is refused, not drawn.** While such an ability is queued for the plate, or
  landed within `SWING_WINDOW.NEXT_SWING_LANDED` (0.35 s), a physical swing report from that plate is
  dropped with the reason `swing converted by an ability`, without consuming the swing token. The
  ability's own hit keeps drawing with its spell icon and ability animation.
- **Only a real next-swing ability does this.** A plain offensive cast leaves your white swing alone.
- **A zero amount is never drawn.** `UNIT_COMBAT` drops a readable zero before the threshold and
  `DamageEvent` drops `amount == 0` when `absorbed == 0`, matching Blizzard's own floating text
  (`CombatText.lua`: `if data == 0 then return end`). A secret amount is never tested — that is what
  a secret value is — so on Forever the zero is prevented by refusing the converted swing. A fully
  absorbed hit still draws, because its value lives in `absorbed`.

### Deliberately untouched

`DAMAGE_CAST_WINDOW`, the AoE windows, `GROUND_AOE_WINDOW` and the channel window cover projectile
and channel travel time and gate one number per cast, so shortening them would drop your own spells.
`MODERN_DUPLICATE_WINDOW` stays: it is what stops the client's per-alias repeat from drawing twice.

### Diagnostics

- `swings` (client swing stamps), `procs` (hits admitted by the proc rule), `swinglag` with its
  histogram, `net` latency and an `actions=WOUND:n,SPELL:n,…` histogram all print from *Copy details*,
  so which side of the client a hit arrives on can be read off one fight instead of guessed.
- **Window probe** narrows both swing windows to 0.05 s in game, for testing against a live client
  without editing code.

### Code structure

- **The main chunk sits on Lua 5.1's 200-local ceiling.** Three new file-level locals broke loading
  (`main function has more than 200 local variables`). The swing carry state is one table, the swing
  and heal windows are one table each, the last attributed spell is one `{ id, at }` table and the
  two jitter maps are one `randomOffset` pair. Another file-level local now requires freeing one.
- **`isYourDamageOrMiss` returns a drop reason** as a fourth value, so the dashboard's "last drop"
  line tells a converted swing apart from a plain refusal.

### Verification

- **454 offline checks, 0 failed** (`bash Tests/run.sh`); 48 are new: procs inside and outside the
  window, both extra attacks of a Windfury proc with their alias repeats, the per-swing budget, the
  off-target and no-auto-attack cases, stamp-kind matching in both directions, the beat model not
  authorising a stamp-less hit or a proc, the window boundaries both ways, the converted swing, the
  plain-cast control, the probe switch, the adaptive pet interval, the HoT tail gate, both zero paths
  and the absorbed-hit exception.
- **`wowlua_ls check .` reports no errors or warnings** across 12 addon files (47 vendored library
  files skipped), and every Lua file parses with Lua 5.1.
- **All seven `NameplateSCT*.toc` files report 1.73.**

### Known limitations

- **The alias rule assumes one firing per token per hit.** A repeat is collapsed only when it arrives
  from a different token, which is what the client's per-alias report of one hit looks like. The
  dashboard's `duplicates` counter shows whether collapsing happens at all.
- **A proc that shares the white hit's action** (a `WOUND`-actioned seal, for example) is collapsed
  with it, because the two cannot be told apart. Procs that arrive as `SPELL` — how the combat log
  reports Windfury and seal damage — are unaffected.
- **DoT ticks cannot be attributed at all.** The only proof is `HARMFUL|PLAYER` — the mob carries a
  debuff you applied — and the tick may be anyone's. Throttling would reduce the count while making
  your own ticks *less* likely to be the one shown, so the lever is the existing **Periodic**
  category switch rather than a window.
- **If a client reports a next-swing ability's damage on the swing report instead of the spell hit**,
  the pair is symmetric and the suppression flips with it.

## [1.72] (2026-11-27)

### Analyzer correctness and defensive widget handling

- **Typed the optional Masque group on the addon frame (`NameplateSCT.lua`).** The frame now has
  an explicit `NameplateSCTFrame` type with an `MSQGroup` field, so `wowlua_ls` can verify the
  `AddButton`, `RemoveButton` and `ReSkin` calls without diagnostic suppression. This is a type-only
  change; the Masque integration still initializes only when Masque is present.
- **Declared the shared selection-menu state (`Options/Widgets.lua`).** `selectMenu`,
  `selectCatcher` and `selectMenuRows` now have explicit addon-field types for static analysis.
- **Guarded button-label painting (`Options/Widgets.lua`).** `PaintButtonState` resolves the button
  and label through nil-safe locals before recoloring, so a missing button or label cannot raise
  while a widget is being refreshed.

### Release metadata and offline verification

- **Bumped all seven `NameplateSCT*.toc` files to 1.72.** No Lua file contains a hard-coded addon
  release version: `Options/Settings.lua` reads the active TOC's `Version` metadata, so the seven
  TOC edits update every in-game version label without duplicating the value in Lua.
- **Synchronized `README.md` and `AGENTS.md`.** Both now report version 1.72 and the current
  406-check runtime result. The documented verification path is `wowlua_ls`, the Lua 5.1 runtime
  harness and `luac5.1`; `luacheck` is not part of this release check.
- **Made the development loop LSP-first (`AGENTS.md`, `README.md`).** Use `lsp_symbols` to locate
  code and `lsp_diagnostics` immediately after each edited Lua file; reserve `wowlua_ls check .`
  for the final whole-addon gate instead of repeatedly running the slow full scan per edit.
- **Full-gate verification passed.** `wowlua_ls check .` reports no errors or warnings across 12 addon files
  (47 vendored library files skipped), all 60 repository Lua files parse with Lua 5.1, and
  `bash Tests/run.sh` reports 406 checks with 0 failures.

## [1.71] (2026-11-18)

### Restricted-client correctness: secret cast targets, refused comparisons, player-only attribution

A deep audit of the two combat paths (UNIT_COMBAT numbers and cast-based attribution) found one
definite restricted-client crash and several ways the "Strict (your hits & heals only)" promise
could admit another player's hit. This release fixes them without changing any saved setting.

- **Fixed a secret-comparison crash in `balanced`/`all` mode.** On Forever and Midnight the
  `UNIT_SPELLCAST_SENT` target can be a secret string. The AoE heuristic stored it only when
  readable but then fell back to the raw value, which reached a `targetName == ""` comparison and
  raised a Lua error. Only the guarded plain value is passed now, and the AoE helper itself refuses
  secret input, so an unreadable target is treated as "unknown" instead of crashing.
- **`UnitIsUnit` returning no values is no longer mistaken for a real answer.** The client's
  `RequiresComparableUnitTokens` precondition makes the call return nothing when tokens cannot be
  compared. The guard now reports that case as unanswered, so refused comparisons do not suppress
  your own numbers.
- **A raid or group member's numbers are no longer drawn.** `UNIT_COMBAT` reports a party or
  raid member's own hits and the damage they take, and its only clue to who they are is the unit
  token. A new guard compares that token with the player through `UnitIsUnit`'s
  `CanCompareUnitTokens` precondition, normalises the answer to a plain boolean, and caches only
  that post-guard answer. Members are then denied in every attribution mode, while your own unit
  still draws.
- **Your own white swings are identified by the client's swing timer.** `C_SwingTimer` reports
  `PLAYER_SWING` when **your** auto attack leaves, with a plain `swingDuration` and `swingType`
  (`MainHand`/`OffHand`/`Ranged`). A physical hit on your current target that arrives inside the
  swing window is yours and consumes that swing event, so a second player's hit in the same window
  is refused; a hit with no swing behind it falls back to the weapon-period beat model, and a hit
  off that beat is refused individually. Before this, any hit later than one interval was
  accepted, which is how another player's white hit drew on your plate.
- **Your own damage keeps drawing.** Your casts, DoTs, channels, pet and white swings still
  produce numbers on target and off target; the guard only removes other players' units.
- **Strict attribution no longer guesses from the victim.** A mob carrying your debuff, or one you
  merely have threat on, no longer admits a hit in strict mode: only a confirmed target or pet
  target can. Your own DoT ticks still draw; another player's hit on a dotted mob no longer does.
- **Client returns are matched exactly.** `UnitInParty` returns a plain `bool` (`Nilable = false`)
  while `UnitInRaid` returns a raid **index** (`luaIndex`, `Nilable = true`,
  `SecretWhenUnitIdentityRestricted`) — a number, not a boolean, and it can be secret. The guard
  reads each shape correctly instead of testing both with `== true`, which is why raid members
  were never blocked before. `UnitGUID` is read through a guard that answers a plain GUID string
  or nil, so a secret or refused unit token can no longer raise from `NAME_PLATE_UNIT_ADDED`.
  `C_NamePlate.GetNamePlateForUnit` is documented as returning exactly one non-nilable
  `NamePlateFrame`; it is now wrapped so its own refusal cannot raise, and no nil is invented for
  a result the client guarantees.
- **Cross-realm name aliasing fixed.** Short names are matched only when both names have no realm
  or the realms agree, so `Name-RealmA` can no longer satisfy a cast recorded for `Name-RealmB`.
- **Regression coverage** for the secret cast target, comparison refusals, secret group GUIDs,
  target-of-target tokens and realm collisions; the group/raid comparison guard is no longer dead
  code in the harness.

## [1.70] (2026-11-16)

### New styles: arc, sway, wave and a Classic-style rise

Numbers can now rise and move at the same time, and the Classic preset's straight float is
available as its own style.

- **`arc`** rises like the vertical style while sweeping out to one side, easing to a stop at the
  edge.
- **`sway`** rises while drifting out to one side and back to centre.
- **`wave`** rises while oscillating through two lateral passes with a slight decay.
- **`classic`** is the ClassicFCT preset's motion: a straight linear rise with no easing, over the
  Animation speed setting.
- All four are selectable per hit type on the Animations page — outgoing, on-you and healing rows
  alike — because they are ordinary values in the same list the other styles come from.
- They consume the existing settings rather than adding any: **Animation speed** sets the
  duration, and alpha, offsets, jitter, strata, icons and sizing are the shared ones every other
  style already uses. No new saved settings, no migration.
- The styles are implemented the same way as the existing ones: named distance constants beside
  `ANIMATION_VERTICAL_DISTANCE` and the fountain/rainfall constants, per-number values assigned in
  `Animate`, and the motion computed from `fontString.animatingDuration`.
- **A style name that no longer exists no longer freezes a number.** A profile that saved a
  removed style falls back to the default vertical style instead of leaving the text motionless.

## [1.69] (2026-11-14)

### Heal icons fall back to the spell name, and damage/miss gain the same GUID guards

`HealEvent` took `spellName` from the combat log and never used it, so a heal whose payload
carried no `spellId` (the parser clears id 0) drew its number without the icon even though the
name identifies the spell.

- **The name now reaches the icon lookup:** `HealEvent` forwards it to `DrawHeal`, which passes it
  into `DisplayText`'s `spellName` slot, where `GetSpellTexture(spellId or spellName or "")`
  already used it as the fallback. The `UNIT_COMBAT` heal caller passes no name, so
  restricted-client healing is unchanged.
- **Secret guard at the boundary:** the name is forwarded only after `isSecretValue(spellName)`
  proves it plain, so a secret name can never reach `GetSpellTexture` and taint the icon lookup.
  Losing the hint costs the icon only — the amount, which may legitimately stay secret, still
  draws.
- **Damage and misses close the same hole:** `DamageEvent` and `MissEvent` compared `guid` to the
  player GUID and indexed `guidToUnit[guid]` unguarded, exactly what `HealEvent` was just hardened
  against. Both now read the GUID once behind `isSecretValue`, skip the plate lookup when it is
  secret, and `MissEvent` compares a single `onPlayer` flag instead of `playerGUID ~= guid` four
  times.
- **One guarded icon sink:** `DisplayText`, `DisplayIconWithoutText` and `DisplayTextOverkill` now
  resolve their texture through a shared `iconTexture` helper, which takes the spell id first and
  refuses a secret spell name — so every number (damage, miss, heal, overkill, icon-only) is
  covered, not just heals.
- **Removed `ColorText`:** the pre-1.64 colour helper was unreferenced dead code that still wove
  `|Cff` codes into the text. Colour is a FontString property now, and a secret amount cannot be
  concatenated, so the helper would have broken the secret contract had anything ever called it
  again. `GetTextColor`, `GetHealColor` and `hexToRGB` are the only colour paths left.
- **Cast tracker hardening:** the `UNIT_SPELLCAST_*` handlers ignore calls that arrive with no
  event name, channels remember their `castGUID`, and `UNIT_SPELLCAST_CHANNEL_STOP` clears only the
  channel that actually stopped instead of closing an unrelated one.

### White auto-attacks, a yellow ability colour, and crits that keep the colour they had

The colour rules painted every crit in one colour and gave abilities their spell-school colour, so
a white swing crit turned yellow and a fireball drew orange instead of the yellow an ability is
meant to have.

- **Auto-attacks are white on their own switch:** melee swings, Auto Shot and wands take
  `whiteAutoAttacks` and no longer depend on `damageColor` being on, so turning school colouring
  off cannot turn swings yellow. `RANGE_DAMAGE` is now read as a ranged auto-attack instead of an
  ability, so Auto Shot and wand shots are white on both combat paths.
- **New `useAbilityColor` (default on) and `abilityColor` (default `ffff00`):** every
  non-auto-attack hit draws in one ability colour. Turn it off and the existing `damageColor`
  school colouring takes over exactly as before.
- **`useCritColor` now defaults off:** a crit keeps the colour of the hit that produced it — a
  white swing crit stays white, an ability crit keeps the ability colour. Turning the switch on
  restores the single `critColor` override.
- **Wired into `/nsct`:** the Colours page gains "Use an ability colour" and "Ability colour
  (hex)"; the school toggle and the normal-hit field grey out while the ability colour owns the
  decision, so no control silently does nothing.
- **Secret safe:** every colour here comes from plain profile text resolved to numbers before the
  text is written, and `GetTextColor` treats a secret spell name as "not an auto-attack" instead of
  comparing it.

## [1.68] (2026-11-14)

### Hardened player-only attribution (`targettarget`, heals, swings, AoE) & `/nsct` controls

- **Closed `targettarget` / derived token leaks:** In `UNIT_COMBAT`, `"targettarget"` (and other `*target` derived tokens) are promoted to `"player"` ONLY when `UnitIsUnit(unit, "player")` explicitly answers `true`; unverified derived tokens are dropped (`"target-of-target is not you"`) in both nameplate and screen modes so targeting a boss attacking a tank or targeting another player never leaks their hits or heals.
- **Closed buff/utility & heal window leaks:**
  - `isDamageCapableSpell` no longer blindly returns `true` for unknown/non-harmful spells (utility casts, buffs, potions), and `recordDamageCast` never fabricates `isTarget = true` when no target existed.
  - `isHealCapableSpell` excludes non-healing helpful buffs, dispels, blessings, shouts, and resurrections (`NON_HEAL_HELPFUL_SPELLS`). Direct single-target heals carry a 1-hit charge (`lastHealHitsLeft = 1`) instead of letting another healer's direct heals piggyback inside the 2s window, and only HoT/Mend Pet spells (`HOT_HEAL_SPELLS`) extend into the 12s HoT window.
- **Hardened strict AoE & swing gating:** Default `attributionMode = "strict"` never fails open on off-target AoE when `UnitThreatSituation("player", unit)` is secret/unreadable, and gates Priority-4 auto-attack fallbacks on `"target"` using `UnitAttackSpeed("player")` (and `glancing`) so raid/party melee spam on your target cannot flood as white swings.
- **Dashboard & Settings integration (`/nsct`):**
  - Added **Combat filter** (`attributionMode`: `strict`, `balanced`, `all`) to Dashboard **Quick Settings** and **General -> Player Attribution**.
  - Added **Include your DoTs on off-targets** (`attributePlayerDots`), **Include AoE on engaged mobs** (`attributeAoeCasts`), and **Include your pet's target** (`attributePetTargets`) to **General -> Player Attribution**.
  - Added **Auto-attacks always white** (`whiteAutoAttacks`, default `true`) to **Appearance -> Colours**, and included active `filter=` in Dashboard **Copy details**.

## [1.67] (2026-11-14)

### Fixed: Only show damage/heals from you, white swings, and yellow abilities & crits

On restricted clients (`UNIT_COMBAT`), off-target nameplates previously drew damage and misses from other players, pinned single-target or self-only heals still left a brief window for other healers' numbers, and auto-attack swings drew yellow instead of white while crits defaulted to non-yellow.

- **Strict player-only damage & miss attribution (`UNIT_COMBAT`):** Damage and misses on hostile nameplates now require positive player ownership—targeted offensive cast attribution (`UNIT_SPELLCAST_SENT`/`START`/`CHANNEL_START`/`SUCCEEDED`), active player DoT/debuff verification via `C_UnitAuras.GetUnitAuraInstanceIDs(unit, "HARMFUL|PLAYER", 1)` (e.g. Flame Shock, Serpent Sting), AoE/channel casts gated by player engagement (`UnitThreatSituation("player", unit)`), active melee auto-attack / Auto Shot on `"target"` (`PLAYER_ENTER_COMBAT`/`PLAYER_LEAVE_COMBAT`, `START_AUTOREPEAT_SPELL`/`STOP_AUTOREPEAT_SPELL`, `C_Spell.IsCurrentSpell`), or `"pettarget"`. Unattributed hits on off-targets or unattacked targets and damage taken by friendly units are dropped (`"not your damage"`), and `PLAYER_TARGET_CHANGED` / `NAME_PLATE_UNIT_REMOVED` clear stale unit attribution.
- **Tightened heal attribution (`isYourRecentHeal`):** Single-target heals with a captured recipient no longer admit unrelated allies during the 2s cast window, and self-only heals (e.g. Exhilaration, Crimson Vial, Desperate Prayer, Frenzied Regeneration) are restricted to player/pet.
- **Default colors restored:** Auto-attack swings and Auto Shot now pass `"melee"` to `GetTextColor` and check `"melee"` before `DAMAGE_TYPE_COLORS[school]` so normal swings render white (`#FFFFFF`), physical abilities render yellow (`#FFFF00`), elemental spells use school colors, and `useCritColor` defaults to `true` (`critColor = "ffff00"`) so crits render yellow (`#FFFF00`).

## [1.66] (2026-11-14)

### Fixed: Only show heals cast by you, not random heals on everyone

With `showHealing` enabled on Forever, `UNIT_COMBAT` (`HEAL`) previously drew every heal on any visible unit—other healers, potions/regen, and enemies healing themselves. And on Classic/CLEU, enabling `Show damage you take` (`personal`) also let other players' heals on you leak through.

- **Player heal attribution on restricted clients (`UNIT_COMBAT`):** Track `UNIT_SPELLCAST_SENT`, `UNIT_SPELLCAST_START`, `UNIT_SPELLCAST_CHANNEL_START`, `UNIT_SPELLCAST_CHANNEL_STOP`, and `UNIT_SPELLCAST_SUCCEEDED` for your healing/helpful casts (`C_Spell.IsSpellHelpful` plus ground/AoE/channel healing spells). Unattributed heals and heals on hostile units (`UnitCanAttack`) are dropped (`"not your heal"`).
- **HoT and channel support:** Channeled heals stay authorized until `UNIT_SPELLCAST_CHANNEL_STOP` (capped at 12s), cast/instant/AoE heals open a 2s window, and captured friendly recipients (`target`, `mouseover`, self, pet, or accessible `targetName`) keep a 15s HoT window with the cast's healing spell ID.
- **CLEU incoming-heal guard:** `CombatFilter` now requires `playerGUID == sourceGUID` (or your own pet/guardian) for heals even when `personal` damage taken is on.
- **Settings label:** Renamed `showHealing` in `/nsct` to **"Healing you cast"** with a clear description.

## [1.65] (2026-11-14)

### Fixed: Blizzard's in-world combat numbers stayed on screen on Forever

1.64 turned off `Blizzard_CombatText` and four `_v2` CVars, but WoW Forever still drew in-world floating combat text from other active `floatingCombatText*` CVars (auto-attacks, pet melee/spell damage, healing, absorbs, spell mechanics, auras, and non-`_v2` aliases) and allowed other addons or post-login timing to flip them back without re-applying.

- **Expanded steered CVar list:** Suppress and restore all 24 `floatingCombatText*` boolean CVars in both `_v2` and non-`_v2` forms alongside `enableFloatingCombatText`, and skip recording/restoring CVars that do not exist (`GetCVar == nil`) on the active client.
- **Guarded against late overrides:** Watch all steered CVars case-insensitively in `CVAR_UPDATE`, and schedule deferred `C_Timer.After(0, ...)` re-application on `OnEnable`, `PLAYER_ENTERING_WORLD`, `SETTINGS_LOADED`, and `ADDON_LOADED` (`Blizzard_CombatText`).
- **Accurate dashboard status:** Updated `GetBlizzardFCTStatus()` to verify `GetBlizzardFCTState()` across all world-text CVars even when `Blizzard_CombatText` is already unregistered.
- **Midnight AceConfig fix:** Pass `"1"`/`"0"` strings when toggling `floatingCombatTextCombatDamage_v2` via the legacy Midnight options menu.

## [1.64] (2026-11-14)

### Fixed: turning off Blizzard's numbers did nothing visible

The addon was steering the wrong switch. Reading the client's own combat-text code
(`Blizzard_CombatText`, forever branch) explains the whole report:

- `CombatTextTypeInfo` gives **damage and healing no CVar at all** - `DAMAGE`, `DAMAGE_CRIT`,
  `SPELL_DAMAGE`, `HEAL`, `PERIODIC_HEAL` and friends are declared with `show = 1` and no
  `cvar` field. Only avoidance, block/absorb, auras, gains and combat-state text carry one.
- What actually stops everything is the master switch `enableFloatingCombatText`:
  `CombatText:OnLoad()` calls `CombatTextUtil.UpdateEventRegistration(self, GetCVarBool(master))`
  and the settings callback repeats it when the value flips. With "0" the frame never registers
  for `COMBAT_TEXT_UPDATE`, so `OnEvent` never runs.
- So the old code wrote `floatingCombatTextCombatDamage_v2`, read it back as "0", and the client
  never looked at it - a green check over numbers that were still drawing. That is why the
  dashboard reported success while the numbers stayed.

The addon now turns off `enableFloatingCombatText`, and then drives the same registration call
itself so the change lands in the current session instead of after the next reload. Turning the
setting off hands the player's own values back and re-registers the client's renderer. The
per-category CVars are still steered as a second line of defence for the classic families, whose
`FloatingCombatText` reads them directly.

- **The write itself never landed either.** `SetCVar` takes a cstring value, and a rejected call
  does not raise - so passing the number `0` changed nothing while the toggle still looked on.
  The value is written as a string, read back to prove it stuck, and retried through
  `C_CVar.SetCVar` when the legacy global refuses. A client that still refuses is reported on the
  dashboard ("this client refused the CVar change") instead of looking like a broken toggle.
- A CVar this client does not expose is now skipped rather than counted as a failure, so the
  failure count means "the client refused", not "this family has fewer switches".
- The setting is re-applied on `PLAYER_ENTERING_WORLD`, because a loading screen can reset it.
- It was silently skipped in Screen mode, so the toggle did nothing at all for screen-mode
  players. The setting is honoured in both modes now, because it is the player's explicit
  choice rather than something the addon should decide from the display mode.
- **The dashboard check asks the client, not the CVar.** It reads
  `CombatText:IsEventRegistered("COMBAT_TEXT_UPDATE")`, so it is green only when the renderer
  actually stopped, and the failure hint names the reason ("the client is still drawing its own
  text", "enableFloatingCombatText still reads 1"). `Copy details` reports `fct=off` or
  `fct=on: <reason>`.
- **Turning the addon itself off hands the text back.** Muting the client while drawing nothing
  of our own would leave the player with no numbers at all, so suppression requires both
  *Addon enabled* and *Hide Blizzard's own numbers*.
- **The restore value can never be "0".** The record of what the switches held is per session;
  after a reload there is nothing to hand back, so a switch that already reads "0" is recorded
  at the client's own default instead. Un-ticking the setting gives the text back in every
  order of events, and a client setting the player made themselves is still left alone.
- **The setting stays authoritative.** If the game's own options (or another addon) turn
  Blizzard's text back on while the toggle is on, a `CVAR_UPDATE` handler puts it back. The
  echo of the addon's own write is recognised and skipped, so this is not a write loop.
- **A new dashboard check names another addon drawing numbers.** With *PlateSCT*, *ClassicFCT*
  or a similar addon loaded, "I turned Blizzard's off and they still show" is reported by name
  instead of looking like this toggle failing.

### Added: one switch per kind of hit

Every category the client reports now has a control instead of an implicit yes: **melee**,
**spell**, **ranged**, **damage over time**, **healing** and **pet damage**. A switched-off
category drops with its own recorded reason ("that kind of damage is off") so the dashboard
still answers why a number did not appear. Pet damage is marked *combat log only*: `UNIT_COMBAT`
reports the victim and the action but never the source, so no addon can tell a pet's hit from
yours on Forever.

### Added: healing

`HEAL` was dropped outright; it is drawn now, on the unit that received it, prefixed with `+` and
coloured with its own settings - a heal colour, an optional heal crit colour, and a heal / heal
crit animation pair. Heals on you follow the "show damage you take" placement but not its switch:
a heal is not damage, so it shows even with that setting off. On the combat-log clients the same
path covers `SPELL_HEAL` and `SPELL_PERIODIC_HEAL`.

### Fixed: colours now reach the screen on Forever

Colour was applied by wrapping the number in `|Cff...|r`. A secret amount may not be
concatenated, so on the restricted clients every colour setting was silently doing nothing - the
numbers were plain white. Colour is applied with `FontString:SetTextColor` now, from plain
numbers worked out before the text is written, so school colours, the normal-hit colour, the crit
colour, the miss colours and the heal colours all work on every client, and the shadow keeps its
own colour.

### Added: crits on the reduced clients

`UNIT_COMBAT` carries the same flag Blizzard's own combat feedback reads (`CRITICAL`, `CRUSHING`,
`GLANCING`), so crit colour, crit sizing and the crit animation are no longer combat-log-only.
They were previously disabled on Forever because the old code never looked at that flag.

### Added: where numbers about you are mounted

*Numbers about you* (damage you take, heals on you) can be mounted to the **screen area** or to
**your unit frame**, so they rise from your player frame the way PlateSCT's Incoming area does
when it is dragged over it. The *On you* offsets apply in both cases, and a unit frame the client
is not showing falls back to the screen instead of dropping the number.

### Scope: what the switch really turns off

`enableFloatingCombatText` is the whole renderer, so the answer is *everything* Blizzard draws:

- damage of every kind - melee, spell, ranged, periodic, and **pet damage** (a pet's hit is an
  ordinary damage event on the mob's unit)
- **healing**, absorbs, blocks and resists
- misses, dodges, parries, evades, immunes, deflects
- mana/energy/rage gains, honour and reputation changes, auras, reactives, combo points,
  entering and leaving combat, low-health and low-mana warnings

The consequence has to be said plainly: the addon draws **damage only** - `HEAL` and `ENERGIZE`
have always been dropped - so with the switch on there are no heal numbers anywhere, yours or
anyone else's. That is the client's design, not a gap in the toggle: on Forever a message
category with no CVar cannot be silenced on its own, and the only switch below "everything" is
"everything". Untick *Hide Blizzard's own numbers*, or disable the addon, and Blizzard's text
comes back as it was.

On the classic families it is finer-grained: those clients read
`floatingCombatTextCombatHealing` and friends directly, so the same toggle steers the categories
this addon replaces (damage, DoTs, avoidance, block/absorb) and leaves healing, gains, auras and
loot text alone.

### Changed: spell icons are off by default

Spell icons made a first install noisier than the numbers themselves. **Show spell icons** now
starts off, and an existing profile is moved over **once**, recorded on the saved variable, so a
player who turns them back on afterwards keeps them.

### Fixed: damage to you could still draw

Damage you take can reach `UNIT_COMBAT` under an alias that points at you rather than the
`player` token: while a mob is hitting you, your target's target *is* you. That token was not
treated as personal, so in screen mode it was drawn on the outgoing side even with **Show damage
you take** off. Any token the client compares equal to the player is promoted to the player
now, which puts it under the same setting, on the incoming side, and in the same duplicate
bucket. Damage to you stays off by default.

### Clarified: what "off-target" means

It is literal: *not the unit you currently have targeted*, not "my target's target". A hit on
any other mob's plate is drawn with the off-target size, opacity and stratum; your current
target keeps the normal look. `UnitIsUnit(unit, "target")` answers the question, and when the
restricted client refuses to compare, the number is kept rather than hidden.

### Tests

273 checks (was 189): the master switch goes off and the client's own renderer is unregistered,
a combat-text tick draws nothing while the setting is on, a CVar that reads "0" while the
renderer is still registered is reported as **not** stopped (the 1.64 green-check bug, pinned),
re-applying re-asserts the registration without relying on the client's settings callback,
turning the setting off restores the player's values and the renderer, a record lost to a reload
still hands the text back, a client setting the player made themselves is left alone, turning the
addon off hands the text back and turning it on mutes it again, a CVar the client does not expose
is not counted, unrelated CVars are left alone, a refused write is counted while the other
switches still change and the renderer still stops, the failure count clears on a clean pass, the
status helper answers from the client rather than from the addon's write, another loaded
number-drawing addon is named, each kind of hit is proved to obey its own switch, a heal draws
with a + and the heal colour, a heal crit uses the heal crit colour, healing off records its
reason, a `CRITICAL` flag drives the crit colour, size and animation on the reduced client, and
numbers about you mount to the unit frame or the screen as the setting says. Damage to you is
still dropped by default even when it arrives under a self-pointing alias. The test doubles for `SetCVar` and for `CombatText` model the real client:
non-string values are rejected, a named CVar can be refused, and the frame only counts a number
while it is registered.

## [1.63] (2026-11-14)

### Fixed: the page scrolled the wrong way

A wheel-up notch moved the page down and a wheel-down notch moved it up. The offset sign was
inverted; wheel-up now scrolls toward the top of the page.

### Fixed: page content ran past the bottom of the window

The page viewport is shorter than a page, and a plain frame does not clip its children, so rows
drew straight over the window edge and into the game world. Every page viewport now clips its
content (`SetClipsChildren`), so a row that does not fit is cut at the viewport edge instead of
escaping the window.

### Fixed: the window called a Forever client "Classic"

`isForever` and `isMidnight` were file locals and were never published on the addon table, so
`clientLabel()` fell through to "Classic" and any UI-side client decision was made with nil. Both
are exported now. The combat path and the CVar branch were unaffected - they use the locals - but
the header, the footer and the dashboard tiles were wrong on the client this addon exists for.

### Scrollbar

The gutter was 3px of near-invisible line on a dark surface. It is 4px with a visible track, a
32px minimum thumb and the same clamped travel.

### Visual

Toggle and select labels are centred on the same line as their control, instead of hugging the
top of the row while the switch or value button sits 12px lower.

### Guard: no shared font objects

The window and the render path set fonts per region only, never on a Blizzard font object
(`GameFontNormal:SetFont`) and never by assigning `STANDARD_TEXT_FONT`. Writing either repaints
every frame in the client that shares it - action bars, chat, tooltips. A static pin now fails
the build if such a write appears in any source file, red-proved by adding a dead branch that
does it.

### Tests

189 checks (was 182): the client identity is exported and the window labels it "Forever", every
page viewport clips, a wheel-down notch moves the content down while wheel-up returns it, and
no source line writes a shared font object.

## [1.62] (2026-11-14)

### Settings window: 1200x800, scaled to fit

- The window is designed at 1200x800 and scales itself down (never below 60%) on a smaller
  screen, so it cannot run off the edge of a laptop display.
- Every row carries a hairline and a hover fill, so wide rows stay scannable.

### New: settings search

The title bar has a search box. Typing switches to a Search page and shows every matching
setting as the real control - one live row per setting, created the first time it matches and
only moved and shown afterwards, so typing cannot leak frames. A query that matches nothing says
so; Escape clears the box and returns to the page the search started from.

### New: colour picker

Colour settings keep the hex box and gain a swatch that opens a 24-colour palette in the same
single menu every other selector uses - still exactly one popup in the addon.

### New: backup

A Backup page exports the profile as a plain `path=value` text block (select it, Ctrl+C) and
imports one back. The format is text and is never executed: import only writes keys that exist
in the schema, coerces each to the type the setting actually holds, and reports how many lines
were applied and refused. Multiline filter lists survive the round trip.

### Diagnostics: more sensitive, and in the window

- Every early return in both combat paths records why a hit was dropped: under the threshold,
  off-target text off, no nameplate, target-of-target, animation disabled, healing, filters,
  misses off, addon disabled, secret values, personal only.
- New counters: misses drawn, duplicates collapsed, secret amounts, client refusals, active and
  pooled FontStrings, last draw time, and whether the event source is subscribed.
- The dashboard runs six automatic checks (enabled, source subscribed, nameplates visible,
  events in the last 15 seconds, numbers in the last 15 seconds, Blizzard text not doubling),
  lists the counters, and names the last drop reason with its count.
- The shadow controls are also on the dashboard, beside the quick settings.

### Performance

- A slider drag used to refresh all eighty controls every frame. Slider changes are throttled to
  one refresh per 100 ms; toggles still refresh immediately.

### Tests

182 checks (was 145): drop reasons and counters, the dashboard status line, search (match, row
reuse, no match, Escape), the palette writing the picked hex, window size and fit scale, and
export/import including unknown keys, multiline values and numeric settings whose default is a
string.

## [1.61] (2026-11-14)

### New: configurable text shadow

`Text shadow` used to switch on the client's own `SetShadowOffset`, a fixed 1px copy with no
size, distance, angle or colour. Every number now carries its own shadow FontString:

- **size** - 50% to 200% of the number's own size
- **distance** - 0 to 12 px
- **angle** - 0 to 360 degrees, 315 being the down-right direction the old shadow used
- **opacity** and **colour** (hex)

Exactly one shadow is drawn: while the custom one is on, the client's offset copy is switched
off. Defaults (off, 100%, 1.5 px, 315, black) reproduce the previous 1px black shadow exactly,
so enabling it changes nothing until a slider moves. A secret amount is passed to both
FontStrings by identity and never formatted, and the shadow fades with the text because the
animation drives both alphas.

### New: live preview

The Appearance page draws the number in the current font, outline, size and colour - twice:
the target style and the smaller, faded off-target style - with the shadow applied. It updates
as you change a setting, so the shadow can be tuned by looking at it.

### Default font

An unknown or missing font falls back to the client's own default (`STANDARD_TEXT_FONT`)
instead of a hardcoded FRIZQT path, which has no glyphs on CJK and Cyrillic clients.

### Off-target numbers: verified

A hit on a mob that is not your target uses the off-target size and opacity and one stratum
lower, exactly as before; turning *Show text that is not on your target* off drops it entirely.
Both are now pinned by tests on the real event path, including the animation opacity.

### README

Rewritten as a download page: what the addon does, compatibility table, install steps, first
run, the eight settings pages, the shadow table, filters, off-target behaviour, FAQ, and the
quality bar. Badges and the addon logo sit at the top.

### Tests

145 checks (was 124): shadow size, offset from distance and angle, colour, opacity, the fade
with the animation, secret pass-through to both sinks, off-target size and opacity,
off-target suppression, the live preview, and the default-font fallback.

## [1.60] (2026-11-13)

### Settings: every option audited, and the window fixed to match

Every control now declares the profile path it owns, and the harness proves three things
instead of matching key names in the source text: each saved key has a control, each control
writes exactly its own key and nothing else, and each key is read by the addon. That audit
found four real defects:

- `personal` was read by the combat-log path and saved by the window, but was never declared
  in `defaults`, so it was always nil. It is declared, and the restricted path now honours it
  together with `displayOffTargetText`, which it had been ignoring.
- `modOffTargetStrata` was declared, saved and documented, and read nowhere. Off-target
  numbers now render one stratum under the target's while it is on; the explicit off-target
  stratum row greys out then, because it no longer applies.
- The 1.58 migration assigned a legacy nested table over the default subtree, so every key
  the old saved data did not mention became nil - the Numbers page then formatted a nil and
  threw. Nested tables are merged key by key now.
- A control whose parent option is off (`Off-target size` without a separate off-target
  look, icon options without icons, screen areas outside screen mode) is disabled instead of
  quietly saving a value nothing reads.

### Settings the restricted client cannot honour

Crit colour, overkill, absorbed amounts, personal-only, small-hit scaling and the crit /
auto-attack animations come from the combat log, which Forever and Midnight do not expose.
Those rows stay on their page but are disabled and say "combat log only", rather than
looking functional and doing nothing.

### One selection menu

Selection rows cycled one value per click, which is workable for two values and unusable for
a font list. They open a menu now. One menu object and one click-catcher exist for the whole
addon, so a second menu can never appear: opening another selection re-anchors the same
frame, and picking, clicking outside, switching page or hiding the window closes it. This is
a structural guarantee, and the harness counts the menu objects.

### Settings window

- Page header (title and one-line purpose) and a footer status line; a rejected value is
  explained there and the field itself turns red instead of a chat message.
- Dashboard is a status surface: four KPI tiles, a one-line health strip with a coloured
  state dot, an action bar (test number, test on you, reset counters, copy details), then the
  quick settings.
- Sidebar is grouped (Overview / Display / Data / About) with the addon version at the bottom.
- `Reset page` restores one page to its defaults; the profile reset on About needs a second
  click, because it is destructive and immediate.

### Tests

124 checks (was 99): the control audit in both directions, the write-isolation check, the
single-menu invariant (including "clicking the open row closes it"), per-page reset, hex
validation, and the disabled client-only rows.

## [1.59] (2026-11-13)

### Fixed: `/nsct` opened the Blizzard panel instead of the dashboard

`AceAddon:NewAddon` keeps the addon table in its own registry and never publishes it under the
addon's name. `Options/Widgets.lua` and `Options/Settings.lua` both look the object up as
`_G.NameplateSCT`, so both returned at their first statement: no palette, no window, and
`/nsct` fell through to the AceConfig panel. The addon now publishes itself, and the opener
reports a missing or throwing window instead of silently opening the wrong one.

The harness had been hiding this. Its AceAddon stub published the global itself, so the options
modules loaded in tests while they could never load in game. The stub no longer does that, and a
check now asserts the addon publishes itself.

### Fixed: `C_NamePlate.GetNamePlateForUnit` error on target-of-target

`UNIT_COMBAT` on Forever reports tokens such as `targettarget`, and the client raises
`Target-of-target unit tokens are not allowed for this call`. The token reached the plate lookup
on all three display paths. Derived tokens are now recognised before the call: a
nameplate-anchored draw is skipped for them (a target-of-target has no plate the client will
resolve) while screen mode still draws them, and a plain `target` token keeps working. The
harness stub raises the same error, so a regression fails the suite instead of a player's chat.

### Changed: the Blizzard AddOns section is a launcher

The legacy AceConfig tree duplicated every setting in one very tall page. The client's options
canvas does not scroll it, so the section ran off the bottom of the window and nothing in it
could be reached. It now holds the "enemy nameplates are disabled" warning, one **Open
NameplateSCT dashboard** button and a line pointing at the window. The duplicated **Filters**
subcategory is gone (the dashboard owns those two lists), and the colour, strata, position and
truncation maps that only the old tree used were deleted. AceDBOptions' Profiles page is still
registered there.

### Tests

92 checks (was 77): target-of-target tokens raise in the client stub and must not reach it in
either display mode, `/nsct` must open the dashboard and not the Blizzard panel, the AddOns
panel must expose a button that opens the dashboard and stay a launcher, and the addon must
publish itself as `_G.NameplateSCT`.

## [1.58] (2026-11-13)

### AceDB: settings now live in the profile, so profiles work

Settings were stored in AceDB's `global` namespace - one table shared by every profile and
character, which made AceDB profiles meaningless. They now live in `profile`, and a one-time
migration copies the old values across:

- Runs once, marked on the saved variable (`settingsNamespace = "profile"`), so switching or
  resetting a profile cannot resurrect old values.
- Copies nested tables by value, so the profile never shares a table with the legacy data.
- Keeps the old `global` table on disk as a recovery copy; it is simply no longer read.

`AceDBOptions-3.0` is now embedded and its Profiles page is registered in the legacy options
panel (About -> "Manage profiles"), giving new/copy/delete/reset without new code.

### Performance

- The animation loop asked the client for `UnitIsUnit` and `UnitIsDead` for **every** number
  on **every** frame. Both are restricted on Forever, so they were also a throw risk. Both are
  now cached per number with a 0.2 s / 0.25 s TTL: roughly 9 client calls per second per
  number instead of ~180.
- Cached values are plain booleans produced *after* the secrecy gate. A secret or refused
  answer collapses to `false` before it is stored, so no secret is ever held, compared or
  formatted later. The harness asserts the cached values are untainted.
- `SetFrameStrata` is only called when the stratum actually changes, instead of every frame
  for every number.
- Font paths are memoised (was a LibSharedMedia lookup per number, per event) and the cache is
  cleared when the font setting changes.
- Settings rows resolve their dotted path once instead of splitting it on every refresh.
- The dashboard refresh ticker is only attached while the window is shown; it used to run an
  `OnUpdate` forever.

### Reliability

- `canaccessvalue` / `issecretvalue` are called directly again. They are documented on every
  supported client (live, classic, classic_era, classic_anniversary and forever) and classic
  clients pass them through - answering "accessible" / "not secret" without caring about
  taint. Wrapping them hid the guard from the type checker and stopped it proving the taint
  contract.
- Helper return shapes now match the client contracts exactly: `UnitIsUnit` and `UnitIsDead`
  return a single bool, `UnitGUID` stays nilable, and a refused `issecretvalue` is read as
  "secret" rather than "not secret".
- **`GetStringHeight` is `SecretWhenAnchoringSecret`.** Once a FontString holds a secret amount
  its measured height is secret, and that height fed arithmetic in `powSizing` - the old
  `startHeight <= 0` comparison would have raised on every Forever number. The height is now
  read only under `canaccessvalue`, falling back to the requested font size.
- `UnitIsUnit` has a documented precondition (`CanCompareUnitTokens`) and returns nothing when
  it fails; that precondition is checked first, which also removes the nil return.
- `isSecretValue` carries `@secret-guard value is-secret`, so callers that guard with it narrow
  correctly instead of the helper hiding the guard from the analyzer.
- A zero animation duration is recycled instead of dividing by zero.
- `C_NamePlate` is never indexed unguarded.
- The window's `OnDragStop` uses `StopMovingOrSizing` (see 1.57).

### Tests

- Harness grew to 71 checks: the settings migration (values, false values, nested tables,
  copy-not-share, one-time marker, no second run), the untainted cache contract under a
  secret-returning `UnitIsUnit`/`UnitIsDead`, and the animation tick itself.

## [1.57] (2026-11-13)

### Settings window: brand palette and logo

- The dashboard palette is now sampled from the addon's own logo instead of borrowed from a
  reference addon: cool near-black surfaces, the logo orange as the single accent, logo gold
  for counters, logo red for danger.
- `logo.tga` was an 8-bit palettized TGA, which the client cannot decode, so the addon icon
  was blank. It is now a 512x512 32-bit uncompressed TGA (verified by a harness pin), and it
  is used in the window header and the About page.

### Screen mode

- New `Display mode`: Nameplates or Screen. Screen mode anchors every number to one of two
  configurable areas (outgoing / incoming) instead of a nameplate, so numbers can be read
  without nameplates enabled - the layout PlateSCT offers.
- Screen mode draws from `UNIT_COMBAT` even when a unit has no nameplate frame.

### Settings: complete and wired

- Every one of the 74 saved keys is reachable in the window; a harness pin now fails the build
  if a new default is added without exposing it.
- Pages scroll, so each page can hold the full set: Dashboard, General, Numbers, Appearance,
  Animations, Position, Filters, About.
- Added the settings that were previously only in the AceConfig panel or missing entirely:
  hit filtering and size modifiers, crit/miss colours and hex fields, icon options, strata,
  offsets/variance, screen areas, fireworks tuning, and text opacity.
- Two keys the render path already read (`removeBorder`, `showIconOnly`) were missing from the
  schema; both are now declared and exposed, as are the new `minDamage`, `showMisses`,
  `hideBlizzardFCT` and `screen` keys.

### Features taken from the reference addon

- `Ignore hits below` absolute damage floor, applied on both combat paths.
- `Show misses and avoidance` toggle, honoured by both combat paths.
- `Hide Blizzard's own numbers`: steers only the one combat-text CVar this addon owns, and
  only while nameplate mode is active, so the two cannot double up.

### Fixed (found by wowlua_ls)

- `Frame:StopMoving` does not exist in the client API (it is `StopMovingOrSizing`), so the
  settings window threw on every drag release. Now uses the real method.
- Spell attribution never registered: the code called `self:RegisterUnitEvent(...)` inside a
  `pcall`, but AceEvent exposes only `RegisterEvent`/`RegisterMessage`, so the call always
  failed silently. It now registers on a dedicated frame, and is unregistered on disable.
- Colour parsing no longer does arithmetic on a nil `tonumber` result, `GetStrata` can no
  longer hand nil to `SetFrameStrata`, a nil `destGUID` can no longer be used as a table key,
  and the thousands separator survives a value the pattern cannot match.

### Dependencies

- Bundled Ace3 updated to the current release set (47 library files across 13 directories).
  The `embeds.xml` load chain was re-verified end to end: 55 live Script/Include targets all
  resolve. `AceConfigDropdown-3.0` and `AceDBOptions-3.0` are referenced only in comments, so
  nothing is missing; `AceDBOptions-3.0` ships but is not embedded and never loads.

### Editor support

- `.wowluarc.json` is now correct for this project: `Libs/` is declared as a library root, so
  every vendored library is scanned for types with diagnostics suppressed (47 files), `Tests/`
  and `Media/` are ignored, and `globals.write` lists the `SCHOOL_MASK_*` shim instead of a
  leftover from another addon.
- `wowlua_ls check .` reports zero errors and zero warnings.

### Tests

- Harness grew to 53 checks: screen mode without a nameplate, the damage floor, the miss
  toggle, palette values, TGA header validity (type 2, 32-bit, power-of-two width) and full
  settings coverage.

## [1.56] (2026-11-13)

### Fixed: no numbers ever appeared on WoW Forever

The addon subscribed to `COMBAT_LOG_EVENT_UNFILTERED` and, when the client reported secret
value restrictions, it silently skipped that registration and registered nothing else. Forever
always reports restrictions on, so the addon loaded, saved its settings and drew nothing - with
no Lua error to explain it.

- Forever/Midnight now use `UNIT_COMBAT`, the only damage source a restricted client permits,
  while unrestricted clients keep the combat log path.
- Hits are anchored by resolving the unit token to its nameplate frame, so no secret `UnitGUID`
  key is ever used; duplicate reports of one hit on another alias of the same plate are collapsed.
- Secret damage amounts are passed to the FontString by identity, skipping every numeric
  comparison and formatting step; misses still render as words and school colours still apply.
- Spell attribution comes from the player's and pet's own `UNIT_SPELLCAST_SUCCEEDED` events.
- Added live diagnostics counters (`events`, `drawn`, path) that the dashboard reads.
- Hardened the animation loop: `UnitIsDead` is `AllowedWhenUntainted` on Forever and was
  called bare inside `OnUpdate`, where a raise would error every frame and stop all drawing;
  an unanswerable query now reads as "alive" and the number keeps animating.

### Added: new settings window

- New dashboard window opened by `/nsct`, adapted from PlateSCT's "Ember" settings design:
  warm near-black surfaces, one gold accent, Source Sans 3 typography (OFL, bundled), left
  navigation and quiet content pane.
- Dashboard reports client, combat source, events received and numbers drawn, and explains the
  likely cause when a counter stays at zero; also offers test numbers and a diagnostics copy.
- Pages: General, Appearance, Animations, Filters, About - all writing straight to the AceDB
  profile. The existing AceConfig/Blizzard panel is left in place as a fallback.

### Changed

- Base `NameplateSCT.toc` now declares interface `16001` as well; the client selects a TOC by
  interface value, and every other addon in this install lists it on the base TOC.
- Fixed the `fontShadow` default being written while the render path read `textShadow`, which
  made the text-shadow toggle a no-op.
- Fixed one Blizzard combat-text CVar read/write still using the pre-Midnight name.

### Tests

- Added `Tests/harness/unit_combat_test.lua` (`bash Tests/run.sh`): stubs the client API and
  proves the event source, the render path, alias de-duplication, secret pass-through, miss
  text, static hazard pins, and that every settings page builds. Restoring the old
  registration logic fails 11 of its checks, including "a FontString received text".

## [1.55] (2026-11-08)

- WoW Forever (Camelot 1.60.1, Interface 16001): Added dedicated `NameplateSCT_Forever.toc` with `## AllowLoadGameType: camelot`.
- Added WoW Forever / Camelot compatibility and updated floating combat text CVar to `floatingCombatTextCombatDamage_v2`.
- Added secret-value guards (`issecretvalue`) to prevent Lua errors when restrictions are active:
  - Guarded `NAME_PLATE_UNIT_ADDED` / `NAME_PLATE_UNIT_REMOVED` against indexing tables with secret GUIDs.
  - Guarded `CombatFilter` against secret GUIDs and event clues.
  - Safe pass-through of secret damage values directly to FontString text sinks without arithmetic, comparison, or string formatting failure.
  - Fallback to `C_CombatLog.GetCurrentEventInfo` with safe pcall event registration.
- Fixed duplicate `Spellshadow` school color mask key.
- Fixed global variable leak of `critical` in missed event handlers.
- Configured `.luacheckrc` and `.luarc.json` for linting and LuaLS validation.

## [1.54](https://github.com/Justw8/NameplateSCT/tree/1.54) (2026-07-15)

[Full Changelog](https://github.com/Justw8/NameplateSCT/compare/1.53...1.54) [Previous Releases](https://github.com/Justw8/NameplateSCT/releases)

- TBC: bump toc
