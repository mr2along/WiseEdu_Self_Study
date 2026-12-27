"""Vẽ các biển báo trong assets/signs. Chạy: python3 tools/build_signs.py"""
from pathlib import Path

RED, BLUE, YELLOW, INK = "#D0021B", "#0B57A4", "#FFCC00", "#111111"
OUT = Path(__file__).resolve().parent.parent / "assets" / "signs"

UP = '<path d="M50 20 L66 42 H56 V80 H44 V42 H34 Z" fill="{c}"/>'
TURN_LEFT = (
    '<path d="M62 78 V46 H40" fill="none" stroke="#111111" stroke-width="10"/>'
    '<path d="M42 32 V60 L22 46 Z" fill="#111111"/>'
)
SLASH = f'<path d="M22 22 L78 78" stroke="{RED}" stroke-width="9"/>'


def text(value, size, color=INK, y=None):
    y = y or 50 + size * 0.36
    return (
        f'<text x="50" y="{y}" font-family="sans-serif" font-size="{size}" '
        f'font-weight="700" text-anchor="middle" fill="{color}">{value}</text>'
    )


def ban(inner="", after=""):
    return (
        f'<circle cx="50" cy="50" r="43" fill="#FFFFFF" stroke="{RED}" '
        f'stroke-width="10"/>{inner}{after}'
    )


def no_stop(lines):
    return (
        f'<circle cx="50" cy="50" r="43" fill="{BLUE}" stroke="{RED}" '
        f'stroke-width="9"/><path d="{lines}" stroke="{RED}" stroke-width="9"/>'
    )


def warn(inner):
    return (
        f'<path d="M50 9 L95 87 H5 Z" fill="{YELLOW}" stroke="{RED}" '
        f'stroke-width="8" stroke-linejoin="round"/>{inner}'
    )


def blue_circle(inner):
    return f'<circle cx="50" cy="50" r="47" fill="{BLUE}"/>{inner}'


def blue_square(inner):
    return f'<rect x="5" y="5" width="90" height="90" rx="5" fill="{BLUE}"/>{inner}'


PRIORITY = (
    '<path d="M50 4 L96 50 L50 96 L4 50 Z" fill="#FFFFFF" stroke="#111111" '
    'stroke-width="2"/>'
    f'<path d="M50 20 L80 50 L50 80 L20 50 Z" fill="{YELLOW}" stroke="#111111" '
    'stroke-width="1.5"/>'
)

SIGNS = {
    "P.101": ban(),
    "P.102": f'<circle cx="50" cy="50" r="47" fill="{RED}"/>'
    '<rect x="18" y="41" width="64" height="18" fill="#FFFFFF"/>',
    "P.115": ban(text("10t", 34)),
    "P.117": ban(
        text("3,5m", 23)
        + '<path d="M50 17 L58 31 H42 Z M50 83 L58 69 H42 Z" fill="#111111"/>'
    ),
    "P.123a": ban(TURN_LEFT, SLASH),
    "P.123b": ban(
        f'<g transform="translate(100 0) scale(-1 1)">{TURN_LEFT}</g>', SLASH
    ),
    "P.127": ban(text("50", 44)),
    "P.130": no_stop("M21 21 L79 79 M79 21 L21 79"),
    "P.131a": no_stop("M21 21 L79 79"),
    "W.205a": warn(
        '<path d="M50 36 V78 M30 60 H70" stroke="#111111" stroke-width="10"/>'
    ),
    "W.207a": warn(
        '<path d="M50 33 V80" stroke="#111111" stroke-width="12"/>'
        '<path d="M32 62 H68" stroke="#111111" stroke-width="5"/>'
    ),
    "W.208": f'<path d="M50 91 L95 13 H5 Z" fill="{YELLOW}" stroke="{RED}" '
    'stroke-width="8" stroke-linejoin="round"/>',
    "W.209": warn(
        '<rect x="40" y="33" width="20" height="48" rx="4" fill="#111111"/>'
        '<circle cx="50" cy="42" r="6" fill="#D0021B"/>'
        '<circle cx="50" cy="57" r="6" fill="#FFCC00"/>'
        '<circle cx="50" cy="72" r="6" fill="#1B9E4B"/>'
    ),
    "W.233": warn(
        '<path d="M44 34 H56 L53 64 H47 Z" fill="#111111"/>'
        '<circle cx="50" cy="74" r="5.5" fill="#111111"/>'
    ),
    "R.122": f'<path d="M31 4 H69 L96 31 V69 L69 96 H31 L4 69 V31 Z" fill="{RED}" '
    'stroke="#FFFFFF" stroke-width="3"/>' + text("STOP", 28, "#FFFFFF"),
    "R.301a": blue_circle(UP.format(c="#FFFFFF")),
    "R.306": blue_circle(text("30", 46, "#FFFFFF")),
    "I.401": PRIORITY,
    "I.402": PRIORITY + '<path d="M26 74 L74 26" stroke="#111111" stroke-width="7"/>',
    "I.407a": blue_square(UP.format(c="#FFFFFF")),
    "I.408": blue_square(text("P", 72, "#FFFFFF")),
}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for code, body in SIGNS.items():
        (OUT / f"{code}.svg").write_text(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">'
            f"{body}</svg>\n",
            encoding="utf-8",
        )
    print(f"Đã vẽ {len(SIGNS)} biển báo")
