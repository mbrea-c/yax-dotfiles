"""Compose a synthetic font family from faces belonging to other families.

Some terminals resolve a font family through fontconfig but then pick the
bold/italic faces themselves, from within that one family (kitty), or ignore
fontconfig aliases entirely (ghostty). Neither can be told "take bold from a
different family". This builds a real, single family whose four faces are
drawn from wherever we like, so that constraint stops mattering.

Usage: mk-synthetic-family.py SPEC.json OUTDIR
"""

import json
import os
import sys

from fontTools.ttLib import TTCollection, TTFont

# slot -> (subfamily name, usWeightClass, bold, italic)
SLOTS = {
    "regular": ("Regular", 400, False, False),
    "bold": ("Bold", 700, True, False),
    "italic": ("Italic", 400, False, True),
    "boldItalic": ("Bold Italic", 700, True, True),
}

COLLECTION_EXTS = (".ttc", ".otc")
FONT_EXTS = (".ttf", ".otf") + COLLECTION_EXTS

# Name records that can carry the original family/style. All of them have to go,
# not just the Windows/English ones: fontconfig reads every platform and language
# record, so a survivor leaves the family multi-valued and apps pick the old name.
NAME_IDS_TO_STRIP = (1, 2, 3, 4, 6, 16, 17, 18, 21, 22)


def face_names(font):
    """Typographic family/subfamily, falling back to the legacy pair.

    Iosevka puts ("Iosevka Term Slab", "Light Italic") in 16/17 and the squashed
    ("Iosevka Term Slab Light", "Italic") in 1/2. The former is what fontconfig
    reports and what a person would write, so prefer it.
    """
    name = font["name"]
    family = name.getDebugName(16) or name.getDebugName(1) or ""
    style = name.getDebugName(17) or name.getDebugName(2) or ""
    return family.strip(), style.strip()


def open_face(path, index):
    if path.lower().endswith(COLLECTION_EXTS):
        return TTCollection(path).fonts[index]
    return TTFont(path)


def build_index(roots):
    """Map (family, style) -> (path, index) over every face under roots."""
    index = {}
    for root in roots:
        for dirpath, _, filenames in os.walk(root):
            for filename in sorted(filenames):
                if not filename.lower().endswith(FONT_EXTS):
                    continue
                path = os.path.join(dirpath, filename)
                try:
                    if filename.lower().endswith(COLLECTION_EXTS):
                        for i, font in enumerate(TTCollection(path).fonts):
                            index.setdefault(face_names(font), (path, i))
                    else:
                        index.setdefault(face_names(TTFont(path)), (path, 0))
                except Exception as exc:  # a broken font shouldn't fail the build
                    print("warning: skipping %s (%s)" % (path, exc), file=sys.stderr)
    return index


def rename(font, family, subfamily, weight, bold, italic):
    postscript = "%s-%s" % (family.replace(" ", ""), subfamily.replace(" ", ""))
    full = "%s %s" % (family, subfamily)

    name = font["name"]
    name.names = [n for n in name.names if n.nameID not in NAME_IDS_TO_STRIP]
    records = (
        (1, family),
        (2, subfamily),
        (3, full + ";synthetic"),
        (4, full),
        (6, postscript),
    )
    for name_id, value in records:
        name.setName(value, name_id, 3, 1, 0x409)  # Windows / Unicode BMP / en-US
        name.setName(value, name_id, 1, 0, 0)  # Macintosh / Roman / English

    os2 = font["OS/2"]
    os2.usWeightClass = weight
    # fsSelection: bit0 ITALIC, bit5 BOLD, bit6 REGULAR (mutually exclusive with the others)
    selection = os2.fsSelection & ~(1 | (1 << 5) | (1 << 6))
    selection |= (1 if italic else 0) | ((1 << 5) if bold else 0)
    if not italic and not bold:
        selection |= 1 << 6
    os2.fsSelection = selection

    # head.macStyle: bit0 bold, bit1 italic. Kept consistent with fsSelection or
    # matchers disagree with each other about what this face is.
    font["head"].macStyle = (
        (font["head"].macStyle & ~3) | (1 if bold else 0) | (2 if italic else 0)
    )

    return postscript


def main():
    spec_path, out_dir = sys.argv[1], sys.argv[2]
    spec = json.load(open(spec_path))
    family = spec["familyName"]
    requested = spec["faces"]

    index = build_index(spec["roots"])

    # Resolve every face up front: a missing source should fail the build loudly
    # rather than silently render as some substituted font later.
    missing = [
        (slot, req["family"], req["style"])
        for slot, req in requested.items()
        if (req["family"], req["style"]) not in index
    ]
    if missing:
        print("error: source faces not found for family %r:" % family, file=sys.stderr)
        for slot, fam, style in missing:
            print("  %-11s family=%r style=%r" % (slot, fam, style), file=sys.stderr)
        print("\navailable faces:", file=sys.stderr)
        for fam, style in sorted(index):
            print("  family=%r style=%r" % (fam, style), file=sys.stderr)
        return 1

    os.makedirs(out_dir, exist_ok=True)
    for slot, req in sorted(requested.items()):
        subfamily, weight, bold, italic = SLOTS[slot]
        path, face_index = index[(req["family"], req["style"])]
        font = open_face(path, face_index)
        postscript = rename(font, family, subfamily, weight, bold, italic)
        font.save(os.path.join(out_dir, postscript + ".ttf"))
        print("%-11s <- %s / %s" % (slot, req["family"], req["style"]))

    return 0


if __name__ == "__main__":
    sys.exit(main())
