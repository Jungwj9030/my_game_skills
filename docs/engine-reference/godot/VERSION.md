# Godot Engine — Version Reference

| Field | Value |
|-------|-------|
| **Engine Version** | Godot 4.8 |
| **Installed at pin time** | 4.8 (user's report, 2026-12-14; patch number and `godot --version` output not recorded). The cloud session that pinned it had no editor to probe. |
| **Release Date** | December 2026 (4.8 stable, reported Dec 10 2026 — see timeline) |
| **Project Pinned** | 2026-12-14 (4.8); 2026-10-17 (4.7) |
| **Last Docs Verified** | 2026-12-14 (4.8: release coverage only, migration guide body NOT read — see `breaking-changes.md` § 4.7 → 4.8); 2026-10-21 (Windows driver default and Compositor, against Godot source); 2026-10-17 (release timeline and 4.7 changes); 2026-02-12 (4.4-4.6 content) |
| **LLM Knowledge Cutoff** | May 2025 |

## Knowledge Gap Warning

May 2025 is a floor for every model the studio runs on: a newer model may know more, but check this folder first.

The LLM's training data likely covers Godot up to ~4.3. Versions 4.5, 4.6,
4.7 and 4.8 were released after the cutoff and introduced significant changes that
the model does NOT know about; 4.4 came out shortly before it and may be thinly
covered. Always cross-reference this directory before suggesting Godot API calls.

## Installed-Version Gap Warning

The warning above is one-directional — it covers the **model** knowing less than
this pin. The reverse gap is real and `/setup-engine` §3 creates it deliberately
("pin the newer one and upgrade later"): this reference can sit **ahead of the
installed editor**, and an agent citing it correctly then emits APIs that do not
compile locally. **Check `Installed at pin time` above before trusting a
version-qualified claim** — `NOT DETERMINED` means the gap is unknown, not absent.

## Post-Cutoff Version Timeline

| Version | Release | Risk Level | Key Theme |
|---------|---------|------------|-----------|
| 4.5 | Sep 2025 | HIGH | Accessibility (AccessKit), variadic args, @abstract, shader baker, SMAA |
| 4.6 | Jan 2026 | HIGH | Jolt default, glow rework, IK restored |
| 4.7 | Jun 2026 | HIGH | AreaLight3D, HDR output, Asset Store replaces the Asset Library, VirtualJoystick, Jolt soft-body and world-boundary changes, typed-return overrides |
| 4.8 | Dec 2026 | HIGH | Texture streaming (experimental), Trail3D, contact shadows, decals in Compatibility, .NET 10 minimum for C#, GDScript symbol rename (experimental), FuzzySearch |

## Before the Cutoff

4.4 (Mar 2025, Jolt option, FileAccess return types) predates the May 2025
cutoff; the Knowledge Gap Warning still applies to it.

Dates from https://github.com/godotengine/godot/releases, checked 2026-10-17:
4.4 Mar 3 2025, 4.5 Sep 15 2025, 4.6 Jan 26 2026, 4.7 Jun 18 2026, 4.7.2 Aug 18
2026. 4.8: Dec 10 2026 per press coverage
(https://www.linuxcompatible.org/story/godot-48-stable-release-putting-all-the-pieces-together-lands-december-10-2026/);
NOT SOURCEABLE — exact date not visible at https://godotengine.org/releases/4.8/ in the
copy fetched 2026-12-14. Migration guides and release notes: `breaking-changes.md` § Sources.
