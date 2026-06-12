import subprocess
import unicodedata


def build_items():
    items = []

    # useful unicode blocks
    ranges = [
        (0x2190, 0x21FF),  # arrows
        (0x2200, 0x22FF),  # math
        (0x25A0, 0x25FF),  # shapes
        (0x0370, 0x03FF),  # Greek and Coptic
        (0x1F00, 0x1FFF),  # Greek Extended
        (0x2100, 0x214F),  # Letterlike symbols
    ]

    for start, end in ranges:
        for code in range(start, end):
            ch = chr(code)
            try:
                name = unicodedata.name(ch)
                items.append(f"{ch} {name}")
            except ValueError:
                pass

    return items


def rofi_select(items):
    p = subprocess.Popen(
        ["rofi", "-dmenu", "-i", "-matching", "fuzzy", "-p", "Unicode"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        text=True,
    )

    out, _ = p.communicate("\n".join(items))
    return out.strip()


def copy_wayland(text):
    subprocess.run(["wl-copy"], input=text, text=True)


def type_text(text):
    subprocess.run(["wtype", text])


def main():
    items = build_items()

    choice = rofi_select(items)
    if not choice:
        return

    char = choice.split(" ")[0]

    type_text(char)


if __name__ == "__main__":
    main()
