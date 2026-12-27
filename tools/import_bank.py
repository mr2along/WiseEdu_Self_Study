"""Chuyển PDF "600 câu hỏi dùng cho sát hạch lái xe" của Cục CSGT thành dữ liệu của app.

Cài: pip install pymupdf pillow
Chạy: python3 tools/import_bank.py duong-dan.pdf

Đáp án đúng trong PDF là phương án được gạch chân. Script dừng nếu có câu
không nhận ra đúng một đáp án, để không đưa đáp án đoán vào app.
"""

import io
import json
import re
import shutil
import sys
from pathlib import Path

import pymupdf
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
BANK = ROOT / "assets" / "questions" / "bank.json"
IMAGES = ROOT / "assets" / "questions" / "images"
VERSION = "bộ 600 câu của Cục Cảnh sát giao thông, áp dụng từ 1/6/2025"

CHAPTERS = [
    ("rules", 1, 180),
    ("culture", 181, 205),
    ("driving", 206, 263),
    ("vehicle", 264, 300),
    ("signs", 301, 485),
    ("situations", 486, 600),
]


def ids(ranges):
    result = set()
    for part in ranges.replace(" ", "").split(","):
        first, _, last = part.partition("-")
        result.update(range(int(first), int(last or first) + 1))
    return result


# Phụ lục I, II, III của Công văn 2262/CSGT-P5 ngày 7/5/2025.
CULTURE = "182,185,187,189,191-195,200"
SITUATIONS = (
    "486,487,490,492,495,499,500,503-505,507-509,517,520,525,527-529,538-540,"
    "543,548,553,556,559,560,562,565,567,568,583,592,600"
)
GROUPS = {
    "motorcycle": ids(
        "1-13,19-22,24,26-41,43-49,51-54,56,57,59,63-77,80,81,87,88,90-94,"
        "96-100,102,103,107,109-111,119,123-126,137,138,140-142,145,146,151,"
        f"155,163,167,178,{CULTURE},206,215,219,232,233,240-242,254,255,"
        "257-261,303-307,313-315,317,318,322-326,329,330,335,345-351,354,360,"
        "362,364,366-377,380-382,386,387,389-391,393-395,397,398,400,401,"
        "411-413,415,419,422,427,430-435,437-442,445,450-452,454,455,457-461,"
        f"474-476,478,{SITUATIONS}"
    ),
    "b1": ids(
        "1-13,19-22,24,26-41,43-49,51-57,59,63-78,80-82,87-94,96-100,102,103,"
        "107-111,119,123-126,137-142,145,146,151,155,157,162,163,165-167,178,"
        f"{CULTURE},206,215,219,232,233,240-242,254,255,257-261,266,285,"
        "303-307,313-315,317,318,322-326,329,330,332-335,344-351,354,355,"
        "360-362,364,366-377,380-398,400-402,405-413,415,416,418-427,430-443,"
        f"445,446,450-452,454-461,474-483,485,{SITUATIONS}"
    ),
    "car": set(range(1, 601)),
}
CRITICAL = {
    "motorcycle": ids("19-22,24,26-28,30,47,48,52,53,63-65,68,70-72"),
    "b1": ids(
        "19-22,24,26-28,30,47,48,52,53,63-65,68,70-74,87,89-92,215,254,255"
    ),
    "car": ids(
        "19-28,30,32,34,35,47,48,52,53,55,58,63-68,70-74,85-93,97,98,102,117,"
        "163,165,167,197,198,206,215,226,234,245,246,252-255,260"
    ),
}


def split_columns(line):
    """Tách dòng có nhiều phương án đặt cạnh nhau, bỏ khoảng trắng ở hai đầu."""
    chars = [
        (c["c"], pymupdf.Rect(c["bbox"]), bool(span["flags"] & 16))
        for span in line["spans"]
        for c in span["chars"]
    ]
    text = "".join(c[0] for c in chars)
    starts = [0, *(m.end() for m in re.finditer(r"\s{4,}(?=\d\s*\.)", text))]
    for start, end in zip(starts, [*starts[1:], len(chars)]):
        part = chars[start:end]
        while part and part[-1][0].isspace():
            part.pop()
        while part and part[0][0].isspace():
            part.pop(0)
        if part:
            box = pymupdf.Rect()
            for _, char_box, _ in part:
                box |= char_box
            yield box, "".join(c[0] for c in part), part[0][2]


def page_items(page):
    """Các dòng chữ và hình trên trang theo thứ tự từ trên xuống."""
    items = []
    for block in page.get_text("rawdict")["blocks"]:
        for line in block.get("lines", []):
            for box, text, bold in split_columns(line):
                if not (box.y0 < 56 and text.isdigit()):
                    items.append(("text", box, text, bold))
    for info in page.get_image_info():
        items.append(("image", pymupdf.Rect(info["bbox"]), None, False))
    return sorted(items, key=lambda i: (round(i[1].y0), i[1].x0))


def underlined_width(box, rules):
    """Độ dài phần gạch chân nằm dưới dòng chữ."""
    return sum(
        max(0, min(box.x1, r.x1) - max(box.x0, r.x0))
        for r in rules
        if box.y0 + box.height * 0.6 < r.y0 < box.y1 + 2
    )


def parse(doc):
    questions, current, option = {}, None, None
    for number, page in enumerate(doc):
        rules = [
            d["rect"]
            for d in page.get_drawings()
            if d["rect"].height < 2 and d.get("fill") != (1.0, 1.0, 1.0)
        ]
        for kind, box, text, bold in page_items(page):
            if kind == "image":
                if current:
                    current["images"].append((number, box))
                continue
            start = re.match(r"Câu\s*(\d+)\s*[.:]\s*(.*)", text)
            if start and bold:
                current = {"text": [start[2]], "options": {}, "images": []}
                questions[int(start[1])] = current
                option = None
                continue
            if current is None or re.match(r"\s*CHƯƠNG\s", text):
                current = None
                continue
            answer = re.match(r"\s*(\d)\s*\.\s*(.*)", text)
            index = int(answer[1]) if answer else 0
            # Phương án xếp hai cột có thể đọc ra theo thứ tự 1, 3, 2, 4.
            is_new = index not in current["options"]
            if answer and is_new and index <= len(current["options"]) + 2:
                option = {"text": [answer[2]], "width": 0, "underline": 0}
                current["options"][index] = option
            elif option:
                option["text"].append(text)
            elif bold and not current["images"]:
                current["text"].append(text)
            else:
                # Chú thích như "Biển 1" nằm giữa hình và phương án.
                current["images"].append((number, box))
                continue
            if option:
                option["width"] += box.width
                option["underline"] += underlined_width(box, rules)
    return questions


def clean(parts):
    text = re.sub(r"\s+", " ", " ".join(p.strip() for p in parts)).strip()
    text = re.sub(r"\s+([,.;:?!])", r"\1", text)
    # PDF gốc ngắt đôi chữ "bộ" ở câu 3.
    return text.replace(" b ộ ", " bộ ")


def save_image(doc, number, regions):
    pages = {p for p, _ in regions}
    strips = []
    for page in sorted(pages):
        area = pymupdf.Rect()
        for p, box in regions:
            if p == page:
                area |= box
        pix = doc[page].get_pixmap(matrix=pymupdf.Matrix(2, 2), clip=area)
        strips.append(Image.open(io.BytesIO(pix.tobytes("png"))).convert("RGB"))
    out = Image.new(
        "RGB", (max(s.width for s in strips), sum(s.height for s in strips)), "white"
    )
    top = 0
    for strip in strips:
        out.paste(strip, (0, top))
        top += strip.height
    out.save(IMAGES / f"{number}.webp", quality=80, method=6)


def main(path):
    doc = pymupdf.open(path)
    parsed = parse(doc)
    problems = []
    if sorted(parsed) != list(range(1, 601)):
        missing = sorted(set(range(1, 601)) - set(parsed))
        problems.append(f"Số câu đọc được: {len(parsed)}, thiếu {missing}")
    result = []
    for number, item in sorted(parsed.items()):
        if sorted(item["options"]) != list(range(1, len(item["options"]) + 1)):
            problems.append(f"Câu {number}: phương án {sorted(item['options'])}")
            continue
        item["options"] = [o for _, o in sorted(item["options"].items())]
        marked = [
            i
            for i, o in enumerate(item["options"])
            if o["width"] and o["underline"] / o["width"] > 0.5
        ]
        if len(marked) != 1 or len(item["options"]) < 2:
            shares = [round(o["underline"] / o["width"], 2) for o in item["options"]]
            problems.append(f"Câu {number}: tỉ lệ gạch chân {shares}")
            continue
        entry = {
            "id": number,
            "chapter": next(c for c, a, b in CHAPTERS if a <= number <= b),
            "text": clean(item["text"]),
            "options": [clean(o["text"]) for o in item["options"]],
            "answer": marked[0],
            "groups": [g for g, s in GROUPS.items() if number in s],
            "criticalIn": [g for g, s in CRITICAL.items() if number in s],
        }
        if item["images"]:
            entry["image"] = f"assets/questions/images/{number}.webp"
        result.append(entry)
    if problems:
        sys.exit("\n".join(problems))
    shutil.rmtree(IMAGES, ignore_errors=True)
    IMAGES.mkdir(parents=True)
    for number, item in parsed.items():
        if item["images"]:
            save_image(doc, number, item["images"])
    BANK.write_text(
        json.dumps(
            {"version": VERSION, "questions": result}, ensure_ascii=False, indent=1
        )
        + "\n",
        encoding="utf-8",
    )
    print(f"Đã nhập {len(result)} câu, {sum('image' in q for q in result)} câu có hình")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
