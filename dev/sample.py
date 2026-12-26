"""Build the fictional, offline PDF fixture. Only needed to refresh the example."""
from pathlib import Path
from reportlab.pdfgen.canvas import Canvas
from reportlab.lib.colors import HexColor
from pypdf import PdfReader

out = Path(__file__).resolve().parents[1] / "inst/examples/Harbor.pdf"
pdf = Canvas(str(out), pagesize=(360, 478), invariant=1)
pdf.setTitle("Harbor Library | Opening hours pilot")
pdf.setAuthor("Fictional example for reviewr")
ink, teal, muted, soft = "#183436", "#116457", "#445F60", "#E9F3F0"


def line(x, y, text, face="Helvetica", size=12, color=ink):
    assert x + pdf.stringWidth(text, face, size) < 338, text
    pdf.setFont(face, size)
    pdf.setFillColor(HexColor(color))
    pdf.drawString(x, 478-y, text)


def box(x, y, width, height, color):
    pdf.setFillColor(HexColor(color))
    pdf.rect(x, 478-y-height, width, height, fill=True, stroke=False)


def frame(number, title):
    box(25, 23, 12, 12, teal)
    line(44, 33, "HARBOR LIBRARY", "Helvetica-Bold", 10, teal)
    line(250, 33, "PILOT REPORT", "Helvetica", 9, muted)
    box(25, 47, 310, .8, "#A4BFBB")
    line(25, 84, title, "Times-Bold", 25)
    box(25, 431, 310, .8, "#A4BFBB")
    line(25, 451, "Fictional report for the reviewr sample.", "Helvetica", 9, muted)
    line(302, 451, f"{number} / 2", "Helvetica-Bold", 10, teal)


def paragraph(y, *lines):
    for i, text in enumerate(lines):
        line(25, y+i*17, text, "Times-Roman", 13)


frame(1, "Opening hours pilot")
paragraph(118, "Harbor Library added two hours on Saturdays.",
          "The team wanted to see whether the extra time",
          "changed the number of people coming through",
          "the door.")
box(25, 202, 310, 81, soft)
line(39, 225, "OBSERVATION PERIOD", "Helvetica-Bold", 9, teal)
line(39, 248, "Eight weeks before the change.", "Times-Roman", 14)
line(39, 267, "Eight weeks after the change.", "Times-Roman", 14)
line(25, 324, "Counting method", "Times-Bold", 17)
paragraph(349, "Staff counted entries on Saturdays and Sundays.",
          "They used the same counter and included all",
          "entries through the main door in both periods.")
pdf.showPage()
frame(2, "What changed?")
line(25, 115, "The counter recorded more entries during the pilot.", "Times-Roman", 13)
paragraph(143, "Average weekend visits rose from 450 to 523 after",
          "the library extended its Saturday hours.")
box(25, 189, 310, 105, soft)
line(39, 212, "MEAN ENTRIES PER WEEKEND", "Helvetica-Bold", 9, teal)
for y, tag, count, color in [(226, "Before", 450, "#749995"), (254, "After", 523, teal)]:
    line(39, y+12, tag, "Helvetica", 11)
    box(90, y, count*.35, 14, color)
    line(285, y+12, str(count), "Helvetica-Bold", 12)
line(25, 330, "What the count misses", "Times-Bold", 17)
paragraph(355, "Staff counted entrances, so the same person could",
          "appear several times. The team did not track unique",
          "visitors or compare the branch with another site.")
pdf.showPage()
pdf.save()
pages = PdfReader(out).pages
assert len(pages) == 2
assert "450 to 523" in pages[1].extract_text()
