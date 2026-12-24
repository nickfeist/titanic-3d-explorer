"""Build the sample figures and write assets/models/people/.

blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_people.py [-- names] [--quick]
Names: woman, fireman, and those in men.py and women.py. Needs MPFB; see README.md.
"""
import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import finish  # noqa: E402
import mpfb_body  # noqa: E402
import paint  # noqa: E402

BUDGET = dict(
    woman=dict(skin=7200, eyes=200, bodice=4400, skirt=2000, overskirt=2700, sash=320, frill=520, hair=2700, hat=1300, ribbon=900, shoes=900, book=180),
    fireman=dict(skin=8800, eyes=200, singlet=2900, trousers=3700, belt=320, scarf=900, hair=900, cap=1000, moustache=220, shoes=1400, wood=260, blade=320),
)
CLIPS = dict(woman=("stand", "talk", "walk", "sit", "sit_read", "lean_rail"), fireman=("stand", "talk", "walk", "work", "lean_rail"))
DENSITY = dict(hair=.95, frill=.8, hat=.85, moustache=2.0, scarf=.9, wood=.45, blade=.5, shoes=.7, skirt=.72, overskirt=.78, tunic=.78, trousers=.75,
               front=1.3, collar=1.2, tie=1.3, lapel=1.0, badge=2.6, buttons=1.3, book=1.4, tray=.9)
MALE = ("stand", "talk", "sit", "sit_read", "walk", "lean_rail")


def figure_of(name):
    """(figure, triangles for each part, clips) of one member of the cast."""
    if name in BUDGET:
        return importlib.import_module(name).make(), BUDGET[name], CLIPS[name]
    import men
    if name in men.MEN:
        return men.make(name), men.BUDGET, ("stand", "talk", "walk", "work") if name == "steward" else MALE
    import women
    if name in women.WOMEN:
        return women.make(name), women.BUDGET, ("stand", "talk", "sit", "sit_read", "walk") + (() if name == "girl" else ("lean_rail",))
    raise SystemExit(f"Unknown figure {name}")


def main():
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [w for w in words if not w.startswith("-")] or ["woman", "fireman"]
    assert mpfb_body.available(), "MPFB is needed. See tools/blender/people/README.md"
    if not all(n.endswith("_bare") for n in names):
        finish.contact_shadow()
    for wanted in names:
        # woman_bare: only the model without the hat, for a finished figure that must not change
        name = wanted.removesuffix("_bare")
        figure, budget, clips = figure_of(name)
        eye = figure["marks"]["eye"]

        def density(part, at):
            if part == "eyes":
                return 2.6
            if part == "skin":
                return 2.3 if at[2] > eye - .13 else 1.05
            return DENSITY.get(part, .9)
        finish.build(figure, name, budget, density, clips, paint.STYLE[name].get("lady", name == "woman"), bare_only=wanted != name)


if __name__ == "__main__":
    main()
