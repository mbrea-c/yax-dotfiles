import subprocess
import unicodedata


def build_items():
    items = []

    for i in range(0x110000):
        char = chr(i)
        name = unicodedata.name(char, None)
        if name is not None:
            items.append(f"{char} {name}")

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
