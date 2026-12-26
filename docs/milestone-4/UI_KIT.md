# The menu kit

For parts U2 to U5. Code: `scripts/ui/kit/`. Working example: `scripts/ui/pause_settings.gd`. Specimen of the paper page: `_capture_paper()` in `tests/m3/m4_ui_kit.gd`. Art: `tools/ui/build_ui_art.py` (Blender) writes `assets/ui/art/`.

```gdscript
var page := KitPage.new(KitPage.Kind.PICTURE)      # or PAPER. Add it to your panel, then fill page.content
var menu := KitMenu.new()
page.content.add_child(menu)
var first := menu.add("Continue", "Go back to where you were.", _on_continue)
page.chosen.connect(func(item): line.text = KitFocusRule.holder(item).get("hint"))
page.footer.show_hints([[["ui_up", "ui_down"], "Choose"], [["ui_accept"], "Select"], [["pause_cancel"], "Back"]])
page.open(first)                                    # page.close() hides at once, and the blur clears by itself
```

| Piece | Call | Notes |
| --- | --- | --- |
| Page | `KitPage.new(kind)`, `open(first)`, `close()` | Blur, grading, margins, footer, brass rule. Hides the node `HUD` meanwhile |
| Next page | `page.leave()`, `open(first, true)` | From one page to another with no flash of the sharp picture between |
| Clear picture | `page.set_clear(wide, fade)` | The scene stays sharp and bright, and is dark only behind type at the left. For a title |
| Window of light | `page.set_window(middle, reach)` | Shares of the screen. Only where there is no type |
| Confirm step | `page.ask(question, text, yes, no, on_yes)` | Starts on "no". `Esc` leaves only this step |
| Words | `KitText.new(words, style, role)` | Roles: `text`, `quiet`, `brass` |
| Menu, item | `menu.add(words, hint, action)` | `KitItem` is a Button. `note` puts quiet words at its right end; give it a width |
| Guided walks | `WalkList.new()`, `refresh()`, `chosen(id)` | `scripts/ui/walk_list.gd`, used by the title and the ship's menu |
| Main action | `KitAction.new(words, hint)` | The brass plate. One to a page |
| Tabs | `KitTabs.new(names)`, `changed(index)`, `select(i)` | `Q` and `E` anywhere, or left and right |
| Setting | `KitRow.new(name, hint, control, figure)` | `figure` turns a slider's value into words |
| Controls | `KitSlider.new(low, high, step, default)`, `KitSwitch.new()`, `KitChoice.new([[value, "Name"], …])` | HSlider, BaseButton, and `changed(value)`. `set_options(list, value)` gives a choice a new list |
| Keys | `KitKey.for_action("ui_accept")`, `for_key(KEY_Q)`, `KitFooter` | Follow the last device. Hidden if it has no such button |
| Marks | `KitRule.new()`, `KitRule.new(true)` | Double rule, tailpiece |
| Motion | `KitMotion.arrive(item, from)`, `fade(item, alpha)`, `approach(…)` | Reduced motion is built in |
| Sound | `KitSound.tick()`, `brass()`, `paper()` | Focus, action, page. The kit already plays them |

**Type** (`KitType`, pixels at 1080p): `DISPLAY` 104 page title, `HEADING` 54 title inside a page, `ITEM` 28 things to choose, `READING` 23 sentences (66 characters a line), `LABEL` 19 small capitals, `KEY` 17 key pictures, `NUMERAL` 26 figures, `TITLE` 236 and `STRAP` 19 the lockup of the title screen only. All follow the text size.

**Space:** margins 128 at the sides, 108 top, 116 bottom (paper: 168, 136, 180). Rows 92. Menu items about 60. Gap between groups 30 to 52.

**Time:** 0.15 s brightening, 0.22 s rule and tabs, 0.30 s page. The chosen item moves 8 px.

**Rules**

- Your own control: give it `rule_rect()` (screen rectangle; the rule lies on its lower edge) and take colours from `Kit.color(self, role)`, so it works on both kinds of page.
- Draw thin lines with `Kit.hairline()`, or they drop out at 1280 × 720. Get art from `Kit.art()`: a texture loaded inside `_draw()` and not kept shows white.
- Set focus neighbours where a slider or tabs take left and right. Copy `_words_in()` and `_check_layout()` from the test to check fit and contrast. `page.hardest_ground(rect)` gives the worst background.
- The controller has no A or B on `ui_accept` and `ui_cancel` yet. Part 14 adds them, and the kit then answers and shows them.

**Pages and the way back** (`main.gd`)

- Esc is one step back. The router's stack holds what is open. The ship's menu (`ship_menu.gd`) and the title stay in it, hidden, under the chart, the Log and Settings, and return when those emit `closed`. `_trail` remembers panels passed through, such as the Log on the way to a story.
- A panel needs `visible`, a close function that emits `closed`, and its line in `_close_walking_panels()`. Steps inside a panel deal with Esc themselves, in `_input()`.
- If a new panel is a kit page, open it with `open(first, true)` and close it with `leave()` when the ship's menu is beneath it.
- The title never shows in tests, captures and benchmarks, or with `-- --no-title`. `main.open_title()` opens it.

## Gaps found by the Chart

`KitText` in the READING style forces the page's width, the footer takes only actions, and `KitAction` cannot light up without focus. `scripts/ui/chart/chart_text.gd` shows a way round the first.
