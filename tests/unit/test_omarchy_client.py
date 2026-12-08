# SPDX-License-Identifier: MPL-2.0
"""The bridge passes approved calls through once and keeps credentials out of output."""

import io
import json
import sys

import pytest

from clockodo_plasma import omarchy_client


@pytest.mark.parametrize(
    "payload",
    [b'["Unknown", []]', b'["Stop", [123]]', b'["SetCredentials", ["incomplete"]]', b"x" * 8193],
)
def test_invalid_calls_never_reach_the_daemon(payload, monkeypatch, capsys):
    async def called(*args):
        pytest.fail("Invalid method or arguments reached D-Bus")

    monkeypatch.setattr(omarchy_client, "call", called)
    monkeypatch.setattr(sys, "stdin", io.TextIOWrapper(io.BytesIO(payload)))
    omarchy_client.main()
    assert json.loads(capsys.readouterr().out) == {"transport_error": True}


def test_credential_failure_does_not_repeat_or_echo_secret(monkeypatch, capsys):
    attempts = []

    async def called(method, arguments):
        attempts.append((method, arguments))
        raise TimeoutError(arguments[-1])

    monkeypatch.setattr(omarchy_client, "call", called)
    monkeypatch.setattr(
        sys,
        "stdin",
        io.TextIOWrapper(io.BytesIO(b'["SetCredentials", ["user@example.test", "secret"]]\n')),
    )
    omarchy_client.main()
    output = capsys.readouterr()
    assert attempts == [("SetCredentials", ["user@example.test", "secret"])]
    assert json.loads(output.out) == {"transport_error": True}
    assert "secret" not in output.out + output.err
