# SPDX-License-Identifier: MPL-2.0
import json
from datetime import UTC, datetime
from unittest.mock import AsyncMock

import httpx
import pytest

from clockodo_plasma import api
from clockodo_plasma.api import ClockodoClient, Context

DRAFT = {
    "customers_id": 1,
    "projects_id": 5,
    "services_id": 10,
    "date": "2026-11-18",
    "start": "08:00",
    "end": "09:00",
    "text": "Diktierter Eintrag",
}


async def test_manual_entry_uses_completed_entry_api():
    def reply(request):
        assert request.method == "POST"
        assert request.url.path == "/api/v2/entries"
        assert json.loads(request.content) == {
            "customers_id": 1,
            "projects_id": 5,
            "services_id": 10,
            "time_since": "2026-11-18T08:00:00+00:00",
            "time_until": "2026-11-18T09:00:00+00:00",
        }
        return httpx.Response(200, json={"entry": {"id": 123}})

    client = ClockodoClient("test@example.org", "key", transport=httpx.MockTransport(reply))
    try:
        await client.create_time_entry(
            Context(1, 10, 5),
            datetime(2026, 11, 18, 8, tzinfo=UTC),
            datetime(2026, 11, 18, 9, tzinfo=UTC),
        )
    finally:
        await client.aclose()


async def test_valid_draft_produces_one_write(make_service, client):
    client.create_time_entry = AsyncMock()
    service = await make_service()
    result = await service.create_time_entry(DRAFT)
    assert result["ok"]
    client.create_time_entry.assert_awaited_once()
    assert not client.writes()
    assert not service.state.action_pending


async def test_unknown_outcome_is_reported_without_repeating_the_write(make_service, client):
    client.create_time_entry = AsyncMock(side_effect=api.WriteOutcomeUnknown())
    service = await make_service()
    result = await service.create_time_entry(DRAFT)
    assert result["outcome_unknown"] and not result["ok"]
    client.create_time_entry.assert_awaited_once()
    assert not service.state.action_pending


@pytest.mark.parametrize("changes", [{"date": "2030-01-01"}, {"projects_id": 6}, {"end": "08:00"}])
async def test_invalid_draft_is_rejected_before_network_write(changes, make_service, client):
    client.create_time_entry = AsyncMock()
    service = await make_service()
    result = await service.create_time_entry({**DRAFT, **changes})
    assert not result["ok"]
    client.create_time_entry.assert_not_awaited()
