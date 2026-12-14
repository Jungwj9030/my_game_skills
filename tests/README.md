# Test Infrastructure

**Engine**: Godot 4.8 (GDScript)
**Test Framework**: GdUnit4 6.2.3, committed in `addons/gdUnit4/`
**CI**: `.github/workflows/tests.yml`
**Setup date**: 2026-12-14

## Directory Layout

```
tests/
  unit/core/   # Pure rules: day/night cycle, survivor stats, barricades, stash, loot, waves
  unit/game/   # Map routing and loot spots (nodes, no rendering)
  smoke/       # Critical path list for /smoke-check
production/qa/
  evidence/    # Retained screenshots of the running game
```

## Running Tests

```bash
godot --headless --path . --import
godot --headless -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd -a res://tests --ignoreHeadlessMode
```

Run the import once after cloning, or the runner exits 1 without running anything.
Exit 0 = pass, 100 = a test failed, 101 = passed but a test leaked nodes. The two
`ERROR:` lines about `127.0.0.1:0` are expected.

In the editor: the GdUnit4 plugin is already enabled (Project → Project Settings →
Plugins); right-click `tests/` → Run Tests.

## Watching a whole run without playing

```bash
godot --path . -- --autoplay --timescale=4 --seed=1
```

All four survivors are bots; the run ends on the result screen. Add
`--shots=/some/dir --shot-every=20 --quit-at=770` to save screenshots and print a
one-line summary, `--night=3` to jump straight to the third night, or `--idle`
instead of `--autoplay` to leave the player standing still (balance check: the
three bots alone should lose by night 3). Demo runs skip the profession screen and
make the player a nurse; add `--class=carpenter` (or `courier`, `reservist`) to
pick another. `--class` alone also skips the screen in a normal game.

## Naming

File `[system]_[feature]_test.gd`, function `test_[scenario]_[expected]`.
