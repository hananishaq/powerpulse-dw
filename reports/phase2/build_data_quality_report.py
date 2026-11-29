"""Build the Phase 2 Data Quality Report from an exported measured DQ run."""
import argparse
import json
from pathlib import Path
import sys
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.platypus import (
    PageBreak, Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle,
)

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "etl"))
from common import EVIDENCE  # noqa: E402

NAVY = colors.HexColor("#133247")
TEAL = colors.HexColor("#087F89")
GRAY = colors.HexColor("#526574")
PALE = colors.HexColor("#EDF5F7")
STYLES = {
    "title": ParagraphStyle("title", fontName="Helvetica-Bold", fontSize=25,
                            leading=30, textColor=NAVY, spaceAfter=14),
    "h": ParagraphStyle("h", fontName="Helvetica-Bold", fontSize=13,
                        leading=17, textColor=TEAL, spaceBefore=12, spaceAfter=7),
    "body": ParagraphStyle("body", fontName="Helvetica", fontSize=9.5,
                           leading=14, textColor=NAVY, spaceAfter=7),
    "small": ParagraphStyle("small", fontName="Helvetica", fontSize=8,
                            leading=11, textColor=GRAY, spaceAfter=6),
    "cell": ParagraphStyle("cell", fontName="Helvetica", fontSize=7.8,
                           leading=10.5, textColor=NAVY),
}


def fmt(value):
    if value is None:
        return "NULL"
    try:
        from decimal import Decimal
        number = Decimal(str(value))
        return f"{number:,.0f}" if number == number.to_integral() else f"{number:,.4f}"
    except Exception:
        return str(value)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence", type=Path, default=EVIDENCE / "latest_dq.json")
    parser.add_argument(
        "--output", type=Path,
        default=ROOT / "reports/phase2/Data_Quality_Report.pdf",
    )
    args = parser.parse_args()
    data = json.loads(args.evidence.read_text(encoding="utf-8"))
    run = data["run"]
    checks = data["checks"]
    if not run.get("completed_at"):
        raise SystemExit("Cannot report an unfinished quality run")

    story = []

    def paragraph(text, style="body"):
        story.append(Paragraph(text, STYLES[style]))

    def heading(text):
        paragraph(text, "h")

    def table(rows, widths):
        cells = [[Paragraph(escape(str(cell)), STYLES["cell"]) for cell in row]
                 for row in rows]
        result = Table(cells, colWidths=widths, repeatRows=1, hAlign="LEFT")
        result.setStyle(TableStyle([
            ("BACKGROUND", (0, 0), (-1, 0), PALE),
            ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ("LINEBELOW", (0, 0), (-1, 0), 0.7, TEAL),
            ("LINEBELOW", (0, 1), (-1, -1), 0.25, colors.HexColor("#D5E1E6")),
            ("LEFTPADDING", (0, 0), (-1, -1), 6),
            ("RIGHTPADDING", (0, 0), (-1, -1), 6),
            ("TOPPADDING", (0, 0), (-1, -1), 6),
            ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
        ]))
        story.extend([result, Spacer(1, 8)])

    passed = sum(check["status"] == "PASS" for check in checks)
    negative = [check for check in checks if check["category"] == "Negative test"]
    paragraph("POWERPULSE / PHASE 2 / DATA QUALITY", "small")
    paragraph("Data Quality Report", "title")
    paragraph("Measured completeness, accuracy, integrity, and negative-test evidence")
    table([
        ["Measured result", "Value"],
        ["Overall quality status", run["status"]],
        ["Checks passed", f"{passed} / {len(checks)}"],
        ["Negative tests detected", f"{sum(c['status'] == 'PASS' for c in negative)} / {len(negative)}"],
        ["Started (UTC)", run["started_at"]],
        ["Completed (UTC)", run["completed_at"]],
        ["DQ run ID", run["run_id"]],
    ], [180, 319])
    paragraph("PostgreSQL " + escape(run["server_version"]), "small")
    paragraph("Code revision at execution: " + escape(run["source_commit"]), "small")
    heading("Scope and interpretation")
    paragraph(
        "The committed EIA-930 subset covers five balancing authorities and 87,720 "
        "authority-hours from operating dates 1 January 2024 through 31 December 2025. "
        "Checks independently parse and hash the selected CSVs, then reconcile raw, typed "
        "staging, conformed dimensions, demand facts, and generation facts."
    )
    paragraph(
        "PASS means the measured database agrees with the frozen source baseline and the "
        "stated control. Known source blanks and generation-total discrepancies remain "
        "visible; they are findings, not silently corrected ETL failures."
    )
    heading("Key measured totals")
    metrics = data.get("metrics", {})
    table([["Metric", "Measured value"]] +
          [[name.replace("_", " "), fmt(value)] for name, value in metrics.items()],
          [300, 199])

    story.append(PageBreak())
    paragraph("Validation results", "title")
    paragraph(
        "Every row below was exported from project_reporting.dq_check_result. Expected and "
        "actual values, status, execution time, and explanatory detail remain in the JSON "
        "evidence and PostgreSQL result table."
    )
    table([["Check / category", "Expected", "Actual", "Result"]] + [
        [check["check_name"].replace("_", " ") + " / " + check["category"],
         fmt(check["expected"]), fmt(check["actual"]), check["status"]]
        for check in checks
    ], [287, 74, 74, 64])

    story.append(PageBreak())
    paragraph("Method, findings, and reproduction", "title")
    heading("Source and lineage controls")
    paragraph(
        "The validator recalculates each selected CSV SHA-256, verifies per-file manifest "
        "counts, parses source measures independently, and compares natural keys, UTC/local "
        "time, operating date, offsets, file/hash, and source row."
    )
    files = run.get("input_files", data.get("input_files", []))
    table([["Selected CSV", "Rows", "Verified subset SHA-256 (prefix)"]] + [
        [item["file"].replace("EIA930_BALANCE_", ""), fmt(item["rows"]),
         item["subset_sha256"][:24]] for item in files
    ], [226, 64, 209])
    heading("Missingness and eligibility")
    paragraph(
        "Demand, forecast, and reported total generation each contain 218 NULLs. "
        "There are 316 authority-hours with at least one core NULL and 120 with all three. "
        "Forecast scoring includes only observed pairs where actual demand is positive and "
        "forecast demand is nonnegative (87,399 baseline pairs)."
    )
    heading("Generation reconciliation")
    paragraph(
        "Signed generation is preserved, including 31,007 negative observations. Of 87,471 "
        "comparable authority-hours, 6,958 exceed max(10 MW, 1% of absolute reported total): "
        "PJM 6,873 and ERCO 85. These source-quality findings are disclosed, not changed."
    )
    heading("Negative tests and cleanup")
    paragraph(
        "The default run creates unconstrained session-local scratch copies, injects a "
        "duplicate and orphan references, removes expected coverage, and introduces unsafe "
        "join fan-out. Detector counts must match the injected faults. All scratch objects "
        "are explicitly dropped; real warehouse rows are never modified."
    )
    heading("Reproduce")
    paragraph(
        "1. Create the database once with sql/00_setup/00_create_database.sql and configure "
        "your local .env.<br/>2. Run <b>python etl/run_complete_pipeline.py</b>.<br/>"
        "3. Inspect reports/phase2/evidence/latest_dq.json and the persisted DQ tables.<br/>"
        "4. Regenerate this PDF with <b>python reports/phase2/build_data_quality_report.py</b>."
    )

    def footer(canvas, document):
        canvas.saveState()
        canvas.setStrokeColor(TEAL)
        canvas.line(48, A4[1] - 32, A4[0] - 48, A4[1] - 32)
        canvas.setStrokeColor(colors.HexColor("#D5E1E6"))
        canvas.line(48, 42, A4[0] - 48, 42)
        canvas.setFont("Helvetica", 8)
        canvas.setFillColor(GRAY)
        canvas.drawString(48, 28, "POWERPULSE | Phase 2 | Data Quality Report")
        canvas.drawRightString(A4[0] - 48, 28, f"Page {document.page}")
        canvas.restoreState()

    args.output.parent.mkdir(parents=True, exist_ok=True)
    document = SimpleDocTemplate(
        str(args.output), pagesize=A4, leftMargin=48, rightMargin=48,
        topMargin=49, bottomMargin=57,
        title="PowerPulse Phase 2 - Data Quality Report",
        author="PowerPulse team",
    )
    document.build(story, onFirstPage=footer, onLaterPages=footer)
    print(args.output)


if __name__ == "__main__":
    main()
