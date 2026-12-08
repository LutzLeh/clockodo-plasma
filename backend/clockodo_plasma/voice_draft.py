# SPDX-License-Identifier: MPL-2.0
"""Conservative suggestions for one completed work interval from a German dictation."""

import re
from datetime import UTC, date, datetime, time, timedelta, tzinfo

HOURS = (
    "null",
    "ein",
    "zwei",
    "drei",
    "vier",
    "fünf",
    "sechs",
    "sieben",
    "acht",
    "neun",
    "zehn",
    "elf",
    "zwölf",
    "dreizehn",
    "vierzehn",
    "fünfzehn",
    "sechzehn",
    "siebzehn",
    "achtzehn",
    "neunzehn",
    "zwanzig",
    "einundzwanzig",
    "zweiundzwanzig",
    "dreiundzwanzig",
)
HOUR_VALUES = {**{word: value for value, word in enumerate(HOURS)}, "eins": 1}
HOUR = r"(?:[01]?\d|2[0-3]|" + "|".join(sorted(HOUR_VALUES, key=len, reverse=True)) + ")"
CLOCK = rf"(?:halb\s+{HOUR}|{HOUR}(?::[0-5]\d|\s*Uhr(?:\s+[0-5]?\d\b)?)?)"
RANGE = re.compile(rf"\b(?:von\s+)?({CLOCK})\s*(?:bis|[–—-])\s*({CLOCK})\b", re.I)
DAY = re.compile(r"\b(\d{4}-\d{2}-\d{2}|\d{1,2}\.\d{1,2}\.\d{4}|heute|gestern|vorgestern)\b", re.I)
MULTIPLE = re.compile(r"\b(?:pause|pausen|danach|anschließend|zwischendurch|unterbrochen)\b", re.I)
OTHER_DAY = re.compile(
    r"\b(?:montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag|letzte[nsr]?)\b", re.I
)
ISO_DAY = re.compile(r"\d{4}-\d{2}-\d{2}")
HH_MM = re.compile(r"(?:[01]\d|2[0-3]):[0-5]\d")


def _clock(value: str) -> time:
    value = value.casefold()
    half = value.startswith("halb ")
    value = value.removeprefix("halb ").strip()
    parts = re.split(r"\s*uhr\s*|:", value)
    hour = int(parts[0]) if parts[0].isdigit() else HOUR_VALUES[parts[0]]
    if half:
        return time((hour - 1) % 24, 30)
    return time(hour, int(parts[1]) if len(parts) == 2 and parts[1] else 0)


def _day(value: str, today: date) -> date:
    offsets = {"heute": 0, "gestern": 1, "vorgestern": 2}
    if value.casefold() in offsets:
        return today - timedelta(days=offsets[value.casefold()])
    if "." in value:
        return datetime.strptime(value, "%d.%m.%Y").date()
    return date.fromisoformat(value)


def suggest(transcript: str, today: date) -> dict[str, str]:
    text = " ".join(transcript.split())[:1000]
    dates = list(DAY.finditer(text))
    # ISO dates look like several ranges. Remove date tokens before looking for time.
    without_date = DAY.sub(" ", text)
    ranges = list(RANGE.finditer(without_date))
    draft = {"date": "", "start": "", "end": "", "description": text}
    if len(dates) > 1 or len(ranges) != 1 or MULTIPLE.search(text):
        return draft
    try:
        day = _day(dates[0][0], today) if dates else today
        start, end = map(_clock, ranges[0].groups())
    except (ValueError, KeyError):
        return draft
    if start >= end:
        return draft
    draft.update(
        date="" if not dates and OTHER_DAY.search(text) else day.isoformat(),
        start=start.strftime("%H:%M"),
        end=end.strftime("%H:%M"),
    )
    description = RANGE.sub(" ", without_date, count=1).strip(" .,:;–-")
    draft["description"] = " ".join(description.split())
    return draft


def booking_times(day: str, start: str, end: str, zone: tzinfo) -> tuple[datetime, datetime]:
    if not (ISO_DAY.fullmatch(day) and HH_MM.fullmatch(start) and HH_MM.fullmatch(end)):
        raise ValueError("invalid format")
    times = []
    for wall_time in (start, end):
        local = datetime.fromisoformat(f"{day}T{wall_time}")
        first = local.replace(tzinfo=zone).astimezone(UTC)
        second = local.replace(tzinfo=zone, fold=1).astimezone(UTC)
        if first != second or first.astimezone(zone).replace(tzinfo=None) != local:
            raise ValueError("ambiguous or invalid local time")
        times.append(first)
    if times[0] >= times[1]:
        raise ValueError("interval must be positive")
    return times[0], times[1]
