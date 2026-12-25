# Interface redesign: one-page brief

For parts U1 to U5. Read this page, `AGENTS.md` and the goal in your prompt. Skip the plan. The old look is in `docs/milestone-4/before/ui/`.

**The user's words:** "pretty amateur, like a web game. Give it a modern menu system but in keeping with the period." This is a new design, not a tidy-up.

**The idea:** behave like a modern big-studio game, and look as if the ship's own printers and brass-founders made it in 1912. Modern: full screen, few words, large type, clear focus, quick eased motion, one hand on keys, mouse or controller. Period: fine typesetting, paper, engraved brass, builders' drawings, ruled ledgers.

## Never again

- A bordered, rounded card floating over the scene. Rows of pill buttons. Emoji or arrow characters as icons.
- Everything on show at once. Lists of identical rows. Labels such as `[EXTERIOR]`, `(-Z)` or "Close [Esc / M]".
- Fonts that nobody chose. Plain default sliders, switches and menus.
- Art Deco: sunbursts, stepped corners and geometric capitals are 1920s. In 1912 it is Edwardian: old-style serif, small capitals, thin double rules, restrained Art Nouveau line.
- Copies of real White Star Line papers passed off as genuine, or a company logo.

## The design

- **World first.** Menus fill the screen over the live ship, softly blurred and darkened. Type sits straight on the picture or on one large sheet of paper, never in boxes within boxes.
- **Focus** is a thin brass rule that slides to the chosen item, which brightens and moves 8 px. No filled buttons, apart from one main action on a page.
- **Type:** display serif for titles, text serif for reading, plain grotesque in small capitals for labels and keys. The fonts are in `assets/ui/fonts/`: Libre Caslon Display, Libre Caslon Text (upright only, so no italics) and Libre Franklin. Use U1's named styles only. Body text at least 18 px at 1080p. Lines of 55 to 75 characters.
- **Colour:** navy, parchment and brass as now, brass for focus and little else. Paper pages are cream with dark ink.
- **Motion:** 150 to 300 ms, eased, starting at once and never blocking a key. Reduced motion uses plain fades.
- **Key pictures** change with the device in use. Hints appear when useful, then leave.

## Rules

- Use U1's kit (`scripts/ui/kit/`). If it lacks something, add it there only if your prompt gives you that file. Otherwise report it.
- Keep the functions and signals that `main.gd`, `input_router.gd` and the tests call. Where a test names an old button, change it to test the same behaviour. Never drop or weaken a check.
- `Esc` goes back one step from everywhere. Everything works by keyboard alone. Text scale 0.9 to 1.3 must not cut off or overlap anything, at 1280 × 720 and 2560 × 1440 too.
- Contrast of at least 4.5 to 1 for reading text, over the brightest sky and the darkest night.
- All stories, evidence labels, credits and captions stay, with the same words.
- Textures and ornaments come from a script in `tools/`. No downloads without the user's yes in your prompt.

## Checking

Commands as in [SYSTEM_BRIEF](SYSTEM_BRIEF.md#checking). Give your test file a `capture()` function that opens each page (see `tests/capture_m3.gd`). Also run `log_and_classes`, `photographs`, `guidance`, `routes_by_keyboard` and `--part=systems`, side by side.

Ask of each picture: would this pass in a trailer beside a big-studio game? Name what looks like a web page, remove it, look again.

## Keeping it lean

- **Last step of every part:** the whole suite, about a minute: `lockf -k /tmp/titanic-m3-test.lock sh tests/run_parallel.sh 2>&1 | grep -E 'FAIL|TOTAL'`. It must end with 0 failed. Leave nothing running in the background.
- **Be quick:** independent tests side by side, at most 6, and one graphics job.
- Lay a page out whole, then adjust. One contact sheet per round, plus one full picture for type and spacing. Four to six rounds is normal.
- Commit after each working step. Report in under 200 words: result, final test lines, contact sheet path, open problems.
