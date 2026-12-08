"""Build the PRD: inline the CSS and SVG figures into one HTML file, then print it to PDF with Edge.

python docs/prd/src/build.py
"""
import datetime as dt
import pathlib
import re
import subprocess

SRC = pathlib.Path(__file__).resolve().parent
OUT = SRC.parent
ROOT = OUT.parent.parent
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

DEFS = """<svg width="0" height="0" style="position:absolute" aria-hidden="true"><defs>
<marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="#55687A"/></marker>
<marker id="arr-jump" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="#C99A05"/></marker>
<marker id="arr-open" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="8" markerHeight="8" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10" fill="none" stroke="#55687A" stroke-width="1.5"/></marker>
<marker id="arr-gen" viewBox="0 0 12 12" refX="11" refY="6" markerWidth="12" markerHeight="12" orient="auto-start-reverse"><path d="M0,0 L12,6 L0,12 z" fill="#fff" stroke="#14202A" stroke-width="1.4"/></marker>
</defs></svg>"""


def gantt() -> str:
    """Timeline, right to left (RTL): week 1 on the right."""
    start = dt.date(2026, 11, 1)  # Sunday
    weeks = 13
    x0, x1 = 20, 640  # timeline area (x1 = start of time, on the right)
    ww = (x1 - x0) / weeks
    rows = [
        ("אפיון, תשתית וניסיון מפה", (2, 11), (4, 11), "done"),
        ("כניסה, דיווחים, תור ויומן", (5, 11), (5, 11), "done"),
        ("צ'ק ליסט, שכבות ושומרים", (6, 11), (7, 11), "done"),
        ("הקשחה, אבטחה ובדיקות", (9, 11), (15, 11), "done"),
        ("מסמך PRD (הגשה)", (16, 11), (21, 11), "done"),
        ("תיקון דיווח ומעקב בשטח", (8, 12), (28, 12), "now"),
        ("חיבור Firebase (Auth, Firestore, Rules)", (29, 12), (13, 1), "next"),
        ("בדיקות שימושיות עם שומרים", (7, 1), (20, 1), "next"),
        ("יכולות נוספות לפי הזמן (עובדים)", (14, 1), (23, 1), "next"),
        ("הקפאת קוד, תיעוד והדגמה", (24, 1), (30, 1), "next"),
    ]

    def x_of(d: dt.date, end=False) -> float:
        days = (d - start).days + (1 if end else 0)
        return x1 - days / 7 * ww

    h = 36 + len(rows) * 28 + 14
    out = [f'<svg viewBox="0 0 900 {h}" xmlns="http://www.w3.org/2000/svg" class="fig gantt">']
    for i in range(weeks + 1):
        x = x1 - i * ww
        out.append(f'<line x1="{x:.1f}" y1="24" x2="{x:.1f}" y2="{h-8}" class="grid"/>')
        if i < weeks:
            d = start + dt.timedelta(days=7 * i)
            out.append(f'<text x="{x-ww/2:.1f}" y="18" text-anchor="middle" class="wk">{d.day}.{d.month}</text>')
    for r, (label, a, b, kind) in enumerate(rows):
        y = 36 + r * 28
        ya = dt.date(2026 if a[1] > 6 else 2027, a[1], a[0])
        yb = dt.date(2026 if b[1] > 6 else 2027, b[1], b[0])
        xa, xb = x_of(ya), x_of(yb, end=True)
        out.append(f'<text x="885" y="{y+13}" text-anchor="start">{label}</text>')
        out.append(f'<rect x="{xb:.1f}" y="{y+2}" width="{xa-xb:.1f}" height="16" rx="4" class="bar-{kind}"/>')
        txt = f"{ya.day}.{ya.month}–{yb.day}.{yb.month}" if ya != yb else f"{ya.day}.{ya.month}"
        # ltr text: "end" puts its right edge at x (left of the bar), "start" its left edge.
        out.append(f'<text x="{xb-5:.1f}" y="{y+14}" text-anchor="end" class="wk">{txt}</text>'
                   if xb > 90 else f'<text x="{xa+5:.1f}" y="{y+14}" text-anchor="start" class="wk">{txt}</text>')
    today = x_of(dt.date(2026, 12, 8)) - ww / 14
    out.append(f'<line x1="{today:.1f}" y1="24" x2="{today:.1f}" y2="{h-8}" class="today"/>')
    out.append(f'<text x="{today:.1f}" y="{h-1}" text-anchor="middle" class="wk" style="fill:#D93A3F">היום 8.12</text>')
    out.append("</svg>")
    return "\n".join(out)


WF_HEADER = """<rect width="190" height="390" rx="16" class="wf-frame"/>
<rect x="164" y="11" width="16" height="16" rx="3" class="wf-fill"/>
<text x="158" y="20" class="wf-t wf-b">בית האריזה</text><text x="158" y="31" class="wf-s">שם, תפקיד</text>
<rect x="8" y="12" width="30" height="16" rx="4" class="wf-box"/><text x="23" y="23" text-anchor="middle" class="wf-s">יציאה</text>
<circle cx="50" cy="20" r="8" class="wf-box"/>
<line x1="0" y1="38" x2="190" y2="38" class="wf-line"/>"""

# A dimmed screen behind a bottom sheet that starts at y.
WF_SHEET = """<rect width="190" height="390" rx="16" class="wf-frame"/>
<rect x="164" y="11" width="16" height="16" rx="3" class="wf-fill"/>
<text x="158" y="20" class="wf-t wf-b">בית האריזה</text>
<line x1="0" y1="38" x2="190" y2="38" class="wf-line"/>
<rect x="1" y="1" width="188" height="388" rx="15" class="wf-dim"/>
<path d="M0,{y} q0,-14 14,-14 h162 q14,0 14,14 V374 q0,15 -15,15 H15 q-15,0 -15,-15 z" class="wf-sheet"/>
<rect x="80" y="{hy}" width="30" height="4" rx="2" class="wf-handle"/>"""

TAB_NAMES = ["מפה", "דיווח", "יומן משמרת", "צ'ק ליסט", "שכבות", "שומרים"]


def wf_tabs(sel: int, n: int = 6) -> str:
    cw = 190 / n
    out = ['<line x1="0" y1="352" x2="190" y2="352" class="wf-line"/><g class="wf-tabs6">']
    for i, name in enumerate(TAB_NAMES[:n]):
        cx = 190 - cw * (i + 0.5)
        if i == sel:
            out.append(f'<rect x="{cx - 10:.1f}" y="352" width="20" height="2.5" class="wf-dark"/>')
        out.append(f'<rect x="{cx - 5:.1f}" y="358" width="10" height="10" rx="2" class="wf-box"/>'
                   f'<text x="{cx:.1f}" y="380" text-anchor="middle"{" class=\"wf-b\"" if i == sel else ""}>{name}</text>')
    out.append("</g>")
    return "".join(out)


def wf_expand(src: str) -> str:
    src = src.replace("<!--HEADER-->", WF_HEADER)
    src = re.sub(r"<!--SHEET:(\d+)-->", lambda m: WF_SHEET.format(y=m.group(1), hy=int(m.group(1)) - 8), src)
    src = re.sub(r"<!--TABS:(\d)(?::(\d))?-->", lambda m: wf_tabs(int(m.group(1)), int(m.group(2) or 6)), src)
    # Numbered callout: <!--CO:n,x,y-->
    return re.sub(r"<!--CO:(\d+),([\d.-]+),([\d.-]+)-->",
                  lambda m: f'<g class="co"><circle cx="{m.group(2)}" cy="{m.group(3)}" r="8"/>'
                            f'<text x="{m.group(2)}" y="{float(m.group(3)) + 3.5}">{m.group(1)}</text></g>', src)


def wireframes(ids: list[str]) -> str:
    """One row of phone wireframes from wf/S-xx.svg, right to left (RTL), with captions."""
    pw, gap, side = 190, 44, 22
    w = len(ids) * pw + (len(ids) - 1) * gap + 2 * side
    out = [f'<svg viewBox="0 0 {w} 432" xmlns="http://www.w3.org/2000/svg" class="fig wf">']
    for i, sid in enumerate(ids):
        src = wf_expand((SRC / "wf" / f"{sid}.svg").read_text(encoding="utf-8"))
        cap = re.match(r"<!-- (.*?) -->", src).group(1)
        x = w - side - pw - i * (pw + gap)
        out.append(f'<g transform="translate({x},8)">{src}</g>')
        out.append(f'<text x="{x + pw / 2}" y="424" text-anchor="middle" class="wf-cap">{cap}</text>')
    out.append("</svg>")
    return "\n".join(out)


def legend(block: str) -> str:
    """Rows "S-01|n|text|FR" into a table grouped by screen."""
    rows = [r.split("|") for r in block.strip().splitlines() if r.strip()]
    out = ['<table class="wf-legend"><tbody>']
    for i, (scr, n, text, fr) in enumerate(rows):
        first = i == 0 or rows[i - 1][0] != scr
        span = sum(1 for r in rows if r[0] == scr)
        cell = f'<td class="scr" rowspan="{span}">{scr}</td>' if first else ""
        out.append(f'<tr>{cell}<td class="n"><span>{n}</span></td><td>{text}</td><td class="fr">{fr}</td></tr>')
    out.append("</tbody></table>")
    return "\n".join(out)


def build(src: pathlib.Path, out_html: pathlib.Path) -> None:
    """Inline the CSS, figures and wireframes of one document, and print it to PDF next to it."""
    html = src.read_text(encoding="utf-8")
    css = (SRC / "style.css").read_text(encoding="utf-8")
    font = (ROOT / "assets" / "fonts" / "Rubik[wght].ttf").as_uri()
    css = re.sub(r'url\("[^"]*Rubik\[wght\]\.ttf"\)', f'url("{font}")', css)
    html = html.replace("<!--CSS-->", f"<style>\n{css}\n</style>")
    html = html.replace("<!--DEFS-->", DEFS)
    html = html.replace("<!--FIG:gantt-->", gantt())

    def fig(m: re.Match) -> str:
        return (SRC / f"fig-{m.group(1)}.svg").read_text(encoding="utf-8")

    html = re.sub(r"<!--FIG:([\w-]+)-->", fig, html)
    html = re.sub(r"<!--WF:([\w,-]+)-->", lambda m: wireframes(m.group(1).split(",")), html)
    html = re.sub(r"<!--LEGEND(.*?)-->", lambda m: legend(m.group(1)), html, flags=re.S)
    missing = re.findall(r"<!--FIG:[^>]*-->", html)
    assert not missing, missing
    out_html.parent.mkdir(parents=True, exist_ok=True)
    out_html.write_text(html, encoding="utf-8")
    pdf = out_html.with_suffix(".pdf")
    subprocess.run([EDGE, "--headless", "--disable-gpu", "--no-pdf-header-footer",
                    f"--print-to-pdf={pdf}", out_html.as_uri()], check=True, timeout=120)
    print(pdf, pdf.stat().st_size)


def main() -> None:
    """The main PRD, then one PRD per big feature (src/features/*.html -> features/PRD-*.pdf).

    python docs/prd/src/build.py            # everything
    python docs/prd/src/build.py map log    # only these feature PRDs
    """
    import sys
    only = sys.argv[1:]
    if not only:
        build(SRC / "prd.html", OUT / "PRD-NightGuard.html")
    for src in sorted((SRC / "features").glob("*.html")):
        if only and src.stem not in only:
            continue
        build(src, OUT / "features" / f"PRD-{src.stem}.html")


if __name__ == "__main__":
    main()
