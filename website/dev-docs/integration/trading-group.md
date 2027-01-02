---
id: trading-group
title: Trading Group Integration Guide
sidebar_position: 2
---

# Trading Group Integration Guide

A trading group service connects to the backend, receives trigger signals, runs analysis, and sends trade decisions.

## Connection

```text
ws://localhost:8000/ws/events?trading_group_token=<YOUR_TOKEN>
```

The first message is an ACK with group config:

```json
{
  "kind": "ack",
  "ok": true,
  "message": "connected",
  "client_id": "trading_group:<group-id>:<connection-id>",
  "subscriptions": ["trade_crypto_btcusdt_15m"],
  "config": {
    "group_id": "uuid",
    "group_name": "trade_crypto_btcusdt_15m",
    "exchange": "bybit",
    "market_type": "crypto",
    "symbol": "BTCUSDT",
    "interval": "15m",
    "leverage": 10,
    "margin_usdt": 100.0,
    "members": []
  }
}
```

## Receiving Signals

The gateway forwards signals whose `targets` include your group name.

```json
{
  "kind": "event",
  "category": "signal",
  "id": "trigger-event-uuid",
  "source": "social_monitor_twitter",
  "priority": 7,
  "targets": ["trade_crypto_btcusdt_15m"],
  "title": "BTC dumps after CPI data",
  "payload": {
    "signal_type": "immediate",
    "analysis": "CPI higher than expected...",
    "affected_symbols": ["BTCUSDT"]
  },
  "tags": ["btc", "cpi"],
  "trace": {
    "correlation_id": "signal-run-id"
  },
  "open_positions": [
    {"symbol": "BTCUSDT", "side": "buy", "size": 0.01, "entry_price": 61500.0, "unrealized_pnl": 5.0}
  ]
}
```

A `size` of 0 means the entry order has not filled yet. The gateway leaves `open_positions` out when it cannot read them, so a missing list does not mean there are no positions.

A signal can wait while your group handles an earlier one. Read the list again before you start on it:

```bash
curl -H "Authorization: Bearer <YOUR_TOKEN>" http://localhost:8000/api/agent/positions
```

## Sending Trade Decisions

Send a `decision` event. `payload` must be an object, not a JSON string.

```json
{
  "kind": "event",
  "category": "decision",
  "priority": 7,
  "title": "[trade_crypto_btcusdt_15m] SHORT BTCUSDT @ 62000.0",
  "payload": {
    "symbol": "BTCUSDT",
    "trade_account_id": "uuid-or-null",
    "action": "SHORT",
    "confidence_pct": 75,
    "reasoning": "Momentum confirmed by team analysis.",
    "entry": 62000.0,
    "stop_loss": 63000.0,
    "take_profit": 60000.0,
    "margin_usdt": 100.0
  },
  "tags": ["trade_execution", "decision_made", "trade_crypto_btcusdt_15m"],
  "trace": {
    "correlation_id": "signal-run-id",
    "causation_id": "trigger-event-uuid",
    "trigger_event_id": "trigger-event-uuid",
    "decision_id": "decision-uuid"
  }
}
```

Important rules:

- Do not send `source` or `source_id`; the server injects identity from your token.
- Do not send `targets`; the gateway routes decisions to execution internally.
- Do not send `side`, `qty`, `order_type`, or `price`; execution derives/fills those fields.
- `entry`, `stop_loss`, and `take_profit` must be positive JSON numbers such as `62000.0`. Legacy quoted plain decimals are accepted only for compatibility and are stored as numbers.

## Sending Discussion Logs

```json
{
  "kind": "log",
  "level": "info",
  "code": "TRADING_GROUP_DISCUSSION_LOG",
  "message": "discussion completed",
  "detail": {
    "group_id": "uuid",
    "member_opinions": [],
    "decision": {}
  },
  "trace": {
    "correlation_id": "signal-run-id",
    "decision_id": "decision-uuid"
  }
}
```

The backend persists `TRADING_GROUP_DISCUSSION_LOG` details to the `trading_group_discussions` table.

Work done after the decision, such as graph edits, goes in a second log with the code `TRADING_GROUP_DISCUSSION_REVIEW`. Its `detail` holds `group_id`, `decision_id`, `correlation_id` and `member_opinions`. The backend adds these opinions to the stored discussion.

## Waiting for an Event

Instead of ending a signal with `MONITOR`, a group can ask the system to wake it at a price, after a news event or when a time limit ends. See [Event Monitor Frames](../architecture/websocket-protocol.md#event-monitor-frames) for the messages.

1. Connect with the header `X-Monitor-Protocol: 1`.
2. Before a discussion, read `GET /api/agent/monitors`. It returns the rules (`limits`), the `open` monitors and the last `closed` ones. `limits.price` and `limits.news` say what can be watched now.
3. Send the `MONITOR` decision with a `monitor`.
4. On a `monitor_alert`, call `POST /api/agent/monitors/<id>/start` when your group is ready to continue. It returns the original signal, the earlier decision, your stored `context` and what happened. Status `409` means that the monitor is closed, so drop the alert.
5. Send the decision with `trace.monitor_id`. The new opinions and the order go into the same discussion.

Both endpoints use your token as a Bearer token.

## Minimal Python Sender

```python
import asyncio
import json
import uuid
import websockets

TOKEN = "your_trading_group_token_here"
WS_URL = f"ws://localhost:8000/ws/events?trading_group_token={TOKEN}"
SYMBOL = "BTCUSDT"

async def send_decision():
    async with websockets.connect(WS_URL) as ws:
        ack = json.loads(await ws.recv())
        print("connected:", ack["client_id"])

        decision = {
            "kind": "event",
            "category": "decision",
            "priority": 10,
            "title": f"[Direct Strategy] BUY {SYMBOL} @ 62000.0",
            "payload": {
                "symbol": SYMBOL,
                "trade_account_id": None,
                "action": "BUY",
                "confidence_pct": 75,
                "reasoning": "Direct algorithmic signal.",
                "entry": 62000.0,
                "stop_loss": 61000.0,
                "take_profit": 64000.0,
                "margin_usdt": 50.0,
            },
            "trace": {
                "correlation_id": f"direct-{uuid.uuid4()}",
                "decision_id": str(uuid.uuid4()),
            },
        }

        await ws.send(json.dumps(decision))
        print(await ws.recv())

asyncio.run(send_decision())
```
