#!/usr/bin/env python3
"""Send the release APK to Muhammad's Telegram group via MTProto session.
Secrets from env only: TELEGRAM_API_ID, TELEGRAM_API_HASH,
TELEGRAM_SESSION, TELEGRAM_CHAT_ID. Never printed."""
import asyncio
import os
import sys


async def main():
    from telethon import TelegramClient
    from telethon.sessions import StringSession

    api_id = int(os.environ["TELEGRAM_API_ID"])
    api_hash = os.environ["TELEGRAM_API_HASH"]
    session = os.environ["TELEGRAM_SESSION"]
    chat = os.environ["TELEGRAM_CHAT_ID"]
    try:
        chat = int(chat)
    except ValueError:
        pass
    apk, caption = sys.argv[1], sys.argv[2]
    async with TelegramClient(StringSession(session), api_id, api_hash) as client:
        msg = await client.send_file(chat, apk, caption=caption)
        print("TELEGRAM_SENT", msg.id)


if __name__ == "__main__":
    asyncio.run(main())
