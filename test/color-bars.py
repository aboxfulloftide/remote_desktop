#!/usr/bin/env python3
"""Display solid sRGB patches in a test session, or sample a lossless client capture."""
import argparse
import sys

COLORS = ("000000", "101010", "404040", "808080", "c0c0c0", "ebebeb", "ffffff",
          "ff0000", "00ff00", "0000ff", "ffff00", "00ffff", "ff00ff", "da8547")


def show():
    import gi
    gi.require_version("Gtk", "4.0")
    from gi.repository import Gtk, Gdk

    def activate(app):
        window = Gtk.ApplicationWindow(application=app, title="RDP color test")
        bar = Gtk.Box(homogeneous=True)
        css = Gtk.CssProvider()
        css.load_from_data("".join(
            f"#patch{i} {{ background-color: #{color}; }}"
            for i, color in enumerate(COLORS)).encode())
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        for i in range(len(COLORS)):
            patch = Gtk.Box()
            patch.set_name(f"patch{i}")
            bar.append(patch)
        window.set_child(bar)
        window.fullscreen()
        window.present()

    app = Gtk.Application(application_id="org.example.RdpColorTest")
    app.connect("activate", activate)
    return app.run([])


def measure(path, tolerance):
    from PIL import Image
    with Image.open(path) as source:
        image = source.convert("RGB")
    worst = 0
    for i, color in enumerate(COLORS):
        expected = bytes.fromhex(color)
        x = (2 * i + 1) * image.width // (2 * len(COLORS))
        # A clipped frame can still have a correct center row. Check both
        # edges of the frame as well, staying clear of inter-bar boundaries.
        xs = [x]
        if i == len(COLORS) - 1:
            xs.append(image.width - 1)
        for sx in xs:
            for y in (0, image.height // 2, image.height - 1):
                actual = image.getpixel((sx, y))
                error = max(abs(a - b) for a, b in zip(expected, actual))
                if error > tolerance:
                    print(f"({sx}, {y}) {color} -> {bytes(actual).hex()}  max error {error}")
                worst = max(worst, error)
    print(f"{image.width}x{image.height}: worst channel error {worst}/255")
    return int(worst > tolerance)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture", help="PNG of the full desktop without borders or padding")
    parser.add_argument("--tolerance", type=int, default=5, help="maximum channel error (default 5)")
    args = parser.parse_args()
    sys.exit(measure(args.capture, args.tolerance) if args.capture else show())
