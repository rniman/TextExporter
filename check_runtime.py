"""Keep this probe parseable by older interpreters so the launcher can explain failures."""
import sys


def main():
    if sys.version_info < (3, 10):
        return 10
    try:
        import PIL
    except ModuleNotFoundError as exc:
        if exc.name == "PIL":
            return 11
        raise
    if not 10 <= int(PIL.__version__.split(".")[0]) < 12:
        print(PIL.__version__)
        return 12
    from PIL import Image, ImageChops, ImageColor, ImageDraw, ImageFilter, ImageFont, features

    if not features.check("freetype2") or not features.check("zlib"):
        return 13
    return 0


if __name__ == "__main__":
    sys.exit(main())
