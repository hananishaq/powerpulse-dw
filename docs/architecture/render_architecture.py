"""Render the PowerPulse architecture to a presentation-ready PNG."""
from pathlib import Path

import matplotlib.pyplot as plt
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch

ROOT = Path(__file__).resolve().parent

FLOW = [
    ("EIA-930\nsource files", "source"),
    ("Acquisition\nchecksums + manifest", "source"),
    ("project_staging\nraw tables", "stage"),
    ("Cleaning + typed\nstaging tables", "stage"),
    ("project_dw\nconformed dimensions", "warehouse"),
    ("project_dw facts\ndemand + generation", "warehouse"),
    ("project_reporting\nQ01-Q10 views", "report"),
    ("Analytical SQL\nROLLUP + CUBE", "report"),
    ("Power BI\ndashboard", "report"),
    ("Business insights\n+ decisions", "report"),
]

COLORS = {
    "source": ("#E8F2FF", "#2864A0"),
    "stage": ("#E9F7F2", "#27856C"),
    "warehouse": ("#FFF4DA", "#BA7A16"),
    "report": ("#F3EAFE", "#7552A7"),
    "monitor": ("#FDECEC", "#B75151"),
}


def box(ax, x, y, width, height, label, kind, size=10):
    fill, edge = COLORS[kind]
    patch = FancyBboxPatch(
        (x, y), width, height,
        boxstyle="round,pad=0.012,rounding_size=0.018",
        linewidth=1.5, facecolor=fill, edgecolor=edge,
    )
    ax.add_patch(patch)
    ax.text(x + width / 2, y + height / 2, label, ha="center", va="center",
            fontsize=size, color="#183346", weight="semibold", linespacing=1.25)


def arrow(ax, start, end, dashed=False):
    ax.add_patch(FancyArrowPatch(
        start, end, arrowstyle="-|>", mutation_scale=12, linewidth=1.25,
        color="#516978", linestyle="--" if dashed else "-",
        connectionstyle="arc3,rad=0",
    ))


def main():
    fig, ax = plt.subplots(figsize=(19.2, 10.8), dpi=150)
    fig.patch.set_facecolor("#F8FAFC")
    ax.set_facecolor("#F8FAFC")
    ax.set_xlim(0, 1)
    ax.set_ylim(0, 1)
    ax.axis("off")
    ax.text(0.04, 0.94, "PowerPulse end-to-end data warehouse architecture",
            fontsize=22, weight="bold", color="#133247", va="center")
    ax.text(0.04, 0.905,
            "PostgreSQL pipeline over the committed EIA-930 snapshot · Phase 1 → Phase 2 → Phase 3",
            fontsize=11, color="#526574", va="center")

    width, height = 0.158, 0.13
    xs = [0.035, 0.228, 0.421, 0.614, 0.807]
    top_y, bottom_y = 0.67, 0.45
    positions = []
    for index, (label, kind) in enumerate(FLOW):
        row = 0 if index < 5 else 1
        column = index if row == 0 else 9 - index
        x = xs[column]
        y = top_y if row == 0 else bottom_y
        box(ax, x, y, width, height, label, kind)
        positions.append((x, y))

    for index in range(4):
        x, y = positions[index]
        nx, ny = positions[index + 1]
        arrow(ax, (x + width, y + height / 2), (nx, ny + height / 2))
    x, y = positions[4]
    nx, ny = positions[5]
    arrow(ax, (x + width / 2, y), (nx + width / 2, ny + height))
    for index in range(5, 9):
        x, y = positions[index]
        nx, ny = positions[index + 1]
        arrow(ax, (x, y + height / 2), (nx + width, ny + height / 2))

    ax.add_patch(FancyBboxPatch(
        (0.035, 0.075), 0.93, 0.25,
        boxstyle="round,pad=0.012,rounding_size=0.015",
        linewidth=1.0, facecolor="#FFFFFF", edgecolor="#CBD7DE",
    ))
    ax.text(0.055, 0.292, "Supporting evidence and monitoring", fontsize=13,
            weight="bold", color="#526574")
    monitor_labels = [
        "Cleaning logs", "ETL rejects\nrejected records", "ETL run logs",
        "Data-quality results\nrun ID · expected · actual · PASS/FAIL",
        "Phase 3\nvalidation evidence",
    ]
    monitor_xs = [0.06, 0.235, 0.41, 0.585, 0.79]
    monitor_widths = [0.135, 0.135, 0.135, 0.165, 0.145]
    for label, x, monitor_width in zip(monitor_labels, monitor_xs, monitor_widths):
        box(ax, x, 0.125, monitor_width, 0.11, label, "monitor", size=9.5)

    # Dashed evidence paths from implemented pipeline components.
    for source_index, target_x in [(3, 0.127), (3, 0.302), (4, 0.477),
                                   (5, 0.667), (7, 0.862)]:
        x, y = positions[source_index]
        arrow(ax, (x + width / 2, y), (target_x, 0.235), dashed=True)

    output = ROOT / "powerpulse_architecture.png"
    fig.savefig(output, bbox_inches="tight", facecolor=fig.get_facecolor())
    plt.close(fig)
    print(output)


if __name__ == "__main__":
    main()
