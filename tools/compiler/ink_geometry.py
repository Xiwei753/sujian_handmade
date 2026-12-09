"""Pressure and pen-order timing shared by font and drawing export."""


def pressure_radius(width: float, pressure: float, minimum: float = 0.0) -> float:
    return max(width * (0.4 + 0.6 * min(max(pressure, 0.0), 1.0)) / 2.0, minimum)


def stroke_start_ns(previous_source_end: int | None, previous_end: int, source_start: int) -> int:
    """Preserve positive pen-up gaps and remain monotonic after clock resets."""
    return previous_end + (0 if previous_source_end is None else max(0, source_start - previous_source_end))
