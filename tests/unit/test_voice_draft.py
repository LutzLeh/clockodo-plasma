# SPDX-License-Identifier: MPL-2.0
from datetime import UTC, date, datetime
from zoneinfo import ZoneInfo

import pytest

from clockodo_plasma.voice_draft import booking_times, suggest

TODAY = date(2026, 12, 8)


@pytest.mark.parametrize(
    ("text", "expected_date", "start", "end"),
    [
        ("Gestern von neun bis zehn Uhr Support für ACME.", "2026-12-07", "09:00", "10:00"),
        ("Am 1.12.2026 von halb zehn bis 11 Uhr 15 Support.", "2026-12-01", "09:30", "11:15"),
        ("2026-12-01 von 09:15 bis 10:45 am Intranet gearbeitet.", "2026-12-01", "09:15", "10:45"),
        ("Von 8 bis 9 Uhr Support.", "2026-12-08", "08:00", "09:00"),
    ],
)
def test_suggests_one_explicit_interval(text, expected_date, start, end):
    draft = suggest(text, TODAY)
    assert (draft["date"], draft["start"], draft["end"]) == (expected_date, start, end)
    assert draft["description"]


@pytest.mark.parametrize(
    "text",
    [
        "Gestern zwei Stunden Support",
        "Heute von 8 bis 9 Uhr und von 11 bis 12 Uhr Support",
        "Gestern von 8 bis 12 Uhr mit einer Pause",
        "Gestern von 23 bis 1 Uhr Support",
        "Am 30.02.2026 von 8 bis 12 Uhr Support",
    ],
)
def test_ambiguous_intervals_leave_times_empty(text):
    draft = suggest(text, TODAY)
    assert not draft["start"]
    assert not draft["end"]
    assert draft["description"] == text


def test_booking_uses_the_clockodo_time_zone():
    since, until = booking_times("2026-12-08", "09:00", "10:00", ZoneInfo("Europe/Berlin"))
    assert since == datetime(2026, 12, 8, 8, 0, tzinfo=UTC)
    assert until == datetime(2026, 12, 8, 9, 0, tzinfo=UTC)


def test_unsupported_weekday_leaves_date_for_manual_review():
    draft = suggest("Am Montag von acht bis neun Uhr für ACME.", TODAY)
    assert (draft["date"], draft["start"], draft["end"]) == ("", "08:00", "09:00")


@pytest.mark.parametrize(
    ("day", "start", "end"),
    [
        ("2026-03-29", "02:30", "03:30"),
        ("2026-10-25", "02:30", "03:30"),
        ("2026-12-08", "12:00", "11:00"),
        ("2026-12-08", "8:00", "11:00"),
    ],
)
def test_booking_rejects_nonexistent_ambiguous_or_invalid_times(day, start, end):
    with pytest.raises(ValueError):
        booking_times(day, start, end, ZoneInfo("Europe/Berlin"))
