"""Build the sample figures and write assets/models/people/.

blender --background --factory-startup --python-exit-code 1 --python tools/blender/people/build_people.py [-- names] [--quick]
Names: woman, fireman (method A, needs MPFB; see README.md), own_woman, own_fireman (method B).
"""
import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import finish  # noqa: E402

BUDGET = dict(
    woman=dict(skin=7200, eyes=200, bodice=4400, skirt=2000, overskirt=2700, sash=320, frill=520, hair=2700, hat=1300, ribbon=900, shoes=900),
    fireman=dict(skin=8800, eyes=200, singlet=2900, trousers=3700, belt=320, scarf=900, hair=900, cap=1000, moustache=220, shoes=1400, wood=260, blade=320),
)
CLIPS = dict(woman=("stand", "walk", "sit"), fireman=("stand", "walk", "work"))


def main():
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = [w for w in words if not w.startswith("-")] or ["woman", "fireman"]
    finish.contact_shadow()
    for name in names:
        kind = name.replace("own_", "")
        if name == kind:
            import mpfb_body
            assert mpfb_body.available(), "MPFB is needed for this figure. See tools/blender/people/README.md"
        figure = importlib.import_module(name).make()
        eye = figure["marks"]["eye"]

        def density(part, at):
            if part == "eyes":
                return 2.6
            if part == "skin":
                return 2.3 if at[2] > eye - .13 else 1.05
            return dict(hair=.95, frill=.8, hat=.85, moustache=2.0, scarf=.9, wood=.45, blade=.5, shoes=.7, skirt=.72, overskirt=.78, trousers=.75).get(part, .9)
        finish.build(figure, name, BUDGET[kind], density, CLIPS[kind], kind == "woman")


if __name__ == "__main__":
    main()
