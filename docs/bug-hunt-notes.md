# Bug hunt notes (Dec 23 2026 beta)

Build checked: "BETA (Dec 23 2026)" on main, run headless in Godot 4.7.2.
The fixes are on this branch, one commit and one test each.

## Bugs fixed on this branch

1. Boss rewards were lost if the game closed during the talk after the fight
   (Spire F5 boss, Spire F10 boss, Borer Mk II). After F5 the stairs to
   floor 6 stayed locked for good. Test: `scenes/test_boss_rewards.tscn`.
2. With 2 Spire set pieces, Waterys and Gamersnacks lost up to 15 HP every
   time a save loaded. Test: `scenes/test_set_hp_load.tscn`.
3. The 4-piece Spire set ("wider timed press") did nothing. The bonus was
   worked out but never used. Test: `scenes/test_set_timing.tscn`.
4. An item chest opened with a full bag (9 max) said "You found" but gave
   nothing. Now it stays closed. Test: `scenes/test_full_bag_chest.tscn`.

## Bugs found but not fixed

- Ultimates still hurt the Clockwork Concierge while its pylons should make it
  immune. Measured: 3 pylons up, Present era, one ultimate took it from 480 to
  424 HP. A normal hit did 0. The pylon puzzle can be skipped this way.
- "Silenced" and "Soaked" are set in fights but have no effect.
- Lasting Light's text says only "Party damage -25% this round". It also
  heals 25% HP.
- Hold Fast and Smoke Screen show "Support ready." in battle instead of what
  they did.
- If you never Guard against QA, the fight cannot end: no one takes damage and
  you cannot run.
- Only one item drop per battle, even when more than one foe rolls a drop.

## Tests on a clean copy (before any fix)

74 of 81 test scenes pass. These 7 fail the same way before and after the fixes:

- `test_spire`, `test_gearworks`, `test_spire_wing2`, `test_spire_walk`,
  `test_spire_foyer_walk`, `test_spire_enemy_walk`: they need files that are
  not in the repo. The three walk tests never quit after the error.
- `test_field_sprites`: 4 sprite checks fail (art, not changed).

## Boss balance

Each fight was run 120 times with the real battle code: 30 fights for each of
four classes (Mage, Warrior, Rogue, Priest).

"Normal player": beats every field group once, opens chests, buys shop gear,
carries some healing items, guards when the boss warns, hits Good most of the
time (25% Perfect, 50% Good, 25% Miss).
Arrival level = the level after beating every field group once.

| Boss | Arrival level | Win, 2 members | Win, 3 members |
|---|---|---|---|
| Gull Captain | 4 | 100% | 100% |
| King Bat | 8 | 100% | 100% |
| Frost Scout (side) | 10 | 100% | 100% |
| Shade Warden | 10 | 100% | 100% |
| Drill Foreman | 12 | 100% | 100% |
| Frost Overseer | 12 | 100% | 100% |
| Season Golem | 13 | 100% | 100% |
| HR Shade | 14 | 100% | 100% |
| VP Frostbyte + EX | 15 | 100% | 100% |
| Thornhorn | 17 | 100% | 100% |
| First Mate Grudge | 18 | 100% | 100% |
| Frost Wraith | 19 | 100% | 100% |
| Founder Frost + Winter Root | 20 | 100% | 100% |
| Cinderkeeper (side) | 22 | 100% | 100% |
| Borer Mk II | 24 | 100% | 100% |
| Old Mossback | 25 | 100% | 100% |
| Spire F5 Placeholder | 10 | 100% | 100% |
| Spire F10 Concierge | 14 | 100% | 100% |
| Spire F15 Librarian | 15 | 100% | 100% |
| Spire F20 Tidebinder | 18 | 100% | 100% |
| Spire F25 QA | 22 | 100% | 100% |
| Spire F30 Patch Notes | 26 | 100% | 100% |

Spire levels are the design levels in `spire_encounters.gd`.
Win rates are the same with and without ultimates, and 2 levels lower.
With 3 members most fights end in 2 to 5 rounds.

Weak player: 4 levels lower, no shop gear, no items, no ultimates, worse timing
(10% Perfect, 45% Good, 45% Miss). Every boss was still won 100% of the time,
except:

- Spire F15 Librarian, 2 members: 99%
- Spire F20 Tidebinder, 2 members: 84% (Priest 11 of 30). Some fights never
  ended: healing outpaced damage.
- Spire F30 Patch Notes, 2 members: 95% (Priest 24 of 30)

Player who never guards (no ultimates):

- Spire F15 Librarian: 0% at level 13 and 2% at level 15 with 2 members;
  62% at level 13 and 98% at level 15 with 3 members
- Spire F25 QA, 2 members: 0% (the fight never ends)
- Spire F30 Patch Notes: 0% with 2 or 3 members

## Balance ideas (nothing changed)

- Story bosses are far too easy, even for a weak player. Late bosses hit for
  only 8 to 20 damage against 120 to 170 HP. Raise late boss attack, or
  slow down how fast gear adds defense.
- 3-member fights are much shorter than 2-member fights (often 2 to 5 rounds
  against 7 to 15). Bosses could get tougher when the third member joins.
- Tidebinder's healing (20 or 38 HP a turn, plus 240 on a surge) can outpace
  a weak 2-member party (Priest and Waterys at level 14). Heal a bit less
  so the fight always ends.
- QA: a player who never guards is stuck in a fight that cannot end.
  Something should end it, for example the boss slowly getting stronger.
