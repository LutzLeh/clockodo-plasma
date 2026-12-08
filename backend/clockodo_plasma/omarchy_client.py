# SPDX-License-Identifier: MPL-2.0
"""Pass one JSON request from Quickshell to the Clockodo session service."""

import asyncio
import json
import sys

from dbus_fast import Message, MessageType
from dbus_fast.aio import MessageBus
from dbus_fast.errors import DBusError

from . import DBUS_INTERFACE, DBUS_NAME, DBUS_PATH

METHODS = {
    "GetState": 0,
    "ListContexts": 0,
    "Refresh": 0,
    "Start": 1,
    "CreateTimeEntry": 1,
    "Stop": 1,
    "Switch": 2,
    "SetCredentials": 2,
    "SetSettings": 1,
    "Unlock": 0,
}
MAX_REQUEST = 8192
MAX_REPLY = 2_000_000


async def call(method: str, arguments: list[str]) -> dict:
    bus = await MessageBus().connect()
    try:
        reply = await bus.call(
            Message(
                destination=DBUS_NAME,
                path=DBUS_PATH,
                interface=DBUS_INTERFACE,
                member=method,
                signature="s" * len(arguments),
                body=arguments,
            )
        )
        if reply is None or reply.message_type != MessageType.METHOD_RETURN:
            return {"transport_error": True}
        if not reply.body:
            return {"ok": True}
        raw = reply.body[0]
        if not isinstance(raw, str) or len(raw.encode()) > MAX_REPLY:
            return {"transport_error": True}
        result = json.loads(raw)
        return result if isinstance(result, dict) else {"transport_error": True}
    finally:
        bus.disconnect()


def main() -> None:
    try:
        line = sys.stdin.buffer.readline(MAX_REQUEST + 1)
        if len(line) > MAX_REQUEST:
            raise ValueError
        method, arguments = json.loads(line)
        if (
            not isinstance(method, str)
            or method not in METHODS
            or not isinstance(arguments, list)
            or len(arguments) != METHODS[method]
            or not all(isinstance(value, str) for value in arguments)
        ):
            raise ValueError
        result = asyncio.run(asyncio.wait_for(call(method, arguments), timeout=45))
    except (DBusError, OSError, TypeError, ValueError, TimeoutError, EOFError):
        # A transport failure may have happened after a booking was sent.
        # Never retry here, and keep request payloads out of output and logs.
        result = {"transport_error": True}
    print(json.dumps(result, ensure_ascii=True))


if __name__ == "__main__":
    main()
