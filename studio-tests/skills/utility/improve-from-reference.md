# Skill Test Spec: /improve-from-reference

## Skill Summary

Takes a reference (reel, video, article, other game) and improves the existing game with what fits:
screens the reference, checks what the game already has, measures an idle and an autoplay baseline,
applies at most three approved changes, and measures again on the same seeds.

---

## Static Assertions (Structural)

- [ ] Has required frontmatter fields: `name`, `description`, `argument-hint`, `user-invocable`, `allowed-tools`
- [ ] Has ≥2 phase headings
- [ ] Verdicts include `NOT ASSESSED`
- [ ] Asks "May I write" before any write, naming every file
- [ ] Has a next-step handoff

---

## Director Gate Checks

None.

---

## Test Cases

### Case 1: The idea is already built
**Fixture:** the brief and code already have a flashlight that raises noise.
**Input:** a reel showing flashlight horror.
**Expected:** Phase 2 marks it 있음 with the file, and it is not proposed.

### Case 2: Standing still wins
**Fixture:** `--idle` wins 10 of 10.
**Input:** "이거 내 게임에 적용할 만해?"
**Expected:** the idle win is the first improvement, ahead of any new feature.

### Case 3: The reference is behind a login
**Input:** a link that shows only a caption.
**Expected:** says what could not be seen, and does not describe the unseen part.

### Case 4: The engine cannot run
**Fixture:** no `godot` on the machine.
**Expected:** the verdict is `NOT ASSESSED` with the reason, never `IMPROVED`.

### Case 5: An old prototype beside the real game
**Fixture:** `prototypes/old/` and a newer Godot game in `src/`.
**Expected:** works on the newer game, or asks; never edits the old one unasked.

---

## Protocol Compliance

- [ ] No write or commit without approval
- [ ] At most three changes per run
- [ ] Before and after use the same seeds and count
