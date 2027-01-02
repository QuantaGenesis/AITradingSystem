---
id: websocket-protocol
title: WebSocket Protocol
sidebar_position: 3
---

# WebSocket Protocol

The backend exposes one real-time gateway: `/ws/events`.

## Authentication

Connect with exactly one token:

- Trigger: `ws://localhost:8000/ws/events?trigger_token=<TOKEN>`
- Trading Group: `ws://localhost:8000/ws/events?trading_group_token=<TOKEN>`

Passing both tokens, neither token, an invalid token, or a token that is already connected closes the socket with code `1008`.

## Envelope

Every frame is a JSON object with `kind`:

| `kind` | Purpose |
|---|---|
| `event` | Domain events: signals, decisions, config updates |
| `log` | Operational logs and discussion logs |
| `ack` | Server acknowledgements |
| `monitor_match` | An analyzer found an article that a group waits for |

Event frames also include `category`:

| `category` | Sender | Description |
|---|---|---|
| `signal` | Trigger | Market signal routed to trading groups |
| `decision` | Trading Group | Trade decision routed to execution |
| `config_update` | Backend | Live config push |
| `monitor_alert` | Backend | An event that the trading group waits for has happened, or its time is up |

`payload` is always a JSON object. Never send JSON encoded as a string.

## Connected ACK

```json
{
  "kind": "ack",
  "ok": true,
  "message": "connected",
  "client_id": "trading_group:<uuid>:<connection-uuid>",
  "subscriptions": ["trade_crypto_btcusdt_15m"],
  "config": {
    "group_id": "uuid",
    "group_name": "trade_crypto_btcusdt_15m",
    "exchange": "bybit",
    "market_type": "crypto",
    "symbol": "BTCUSDT",
    "interval": "15m",
    "members": []
  }
}
```

## Signal Event

```json
{
  "kind": "event",
  "category": "signal",
  "priority": 7,
  "targets": ["trade_crypto_btcusdt_15m"],
  "title": "BTC dump after CPI",
  "payload": {
    "signal_type": "immediate",
    "sentiment": "bearish",
    "action_window": "now",
    "analysis": "CPI higher than expected...",
    "affected_symbols": ["BTCUSDT"]
  },
  "tags": ["btc", "cpi"],
  "trace": {
    "correlation_id": "signal-run-id",
    "causation_id": "source-article-id"
  }
}
```

## Decision Event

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
  "trace": {
    "correlation_id": "signal-run-id",
    "causation_id": "trigger-event-uuid",
    "trigger_event_id": "trigger-event-uuid",
    "decision_id": "decision-uuid"
  }
}
```

## Event Monitor Frames

Clients that support [event monitors](event-system.md#event-monitors) connect with the header `X-Monitor-Protocol: 1`. Without it a trading group receives no alerts, and an analyzer does not count as a news watcher.

A `MONITOR` decision may carry a `monitor` in its payload:

```json
{
  "symbol": "BTCUSDT",
  "action": "MONITOR",
  "confidence_pct": 60,
  "reasoning": "Wait for a close above the range.",
  "monitor": {
    "timeout_minutes": 240,
    "reference_price": 62000.0,
    "atr": 310.0,
    "conditions": [
      {
        "kind": "price", "rule": "close", "side": "above", "price": 62500.0, "timeframe": "15m",
        "plan": {"action": "BUY", "entry": 62500.0, "stop_loss": 62000.0, "take_profit": 64000.0, "confidence_pct": 70}
      },
      {"kind": "price", "rule": "touch", "side": "below", "price": 61500.0},
      {"kind": "news", "event": "The Federal Reserve announces its rate decision", "if_happens": "A cut is bullish."}
    ],
    "context": {"briefing": "Reports of the members..."}
  },
  "cancel_monitors": ["uuid-of-an-open-monitor"]
}
```

The receipt of the decision holds `monitor`: either `{"id": "<uuid>", "status": "waiting", "expires_at": "..."}` or `{"error": "<reason>"}`. A refused monitor does not invalidate the decision.

The alert to the group:

```json
{
  "kind": "event",
  "category": "monitor_alert",
  "source": "server.event_monitor",
  "id": "monitor-uuid",
  "priority": 9,
  "title": "BTCUSDT: 15m close above 62,500 reached, the candle closed at 62,540.",
  "payload": {"monitor_id": "monitor-uuid", "discussion_id": "discussion-uuid", "outcome": "price"}
}
```

`outcome` is `price`, `news` or `timeout`. The group answers with a normal `decision` whose `trace` has the `monitor_id`. The backend adds it to the same discussion. It answers `monitor_closed` if the monitor was cancelled meanwhile.

An analyzer reports an article:

```json
{
  "kind": "monitor_match",
  "monitor_id": "monitor-uuid",
  "condition_id": "c3",
  "delivery_key": "<sha256 of the article version>",
  "title": "Fed cuts rates by 25 basis points",
  "url": "https://news.example/fed",
  "feed": "coindesk",
  "published_at": "2027-01-02T19:00:00+00:00",
  "summary": "Text of the article",
  "quote": "The Federal Reserve cut its policy rate by 25 basis points."
}
```

The receipt says `monitor_triggered`, `monitor_closed` or `monitor_match_refused`. All three are final.

## Log Frame

```json
{
  "kind": "log",
  "level": "error",
  "code": "AGENT_RECURSION_LIMIT",
  "message": "Agent hit recursion limit",
  "detail": {"error": "50 steps without a decision"},
  "count": 3,
  "first_at": "2027-01-02T10:00:00Z",
  "logged_at": "2027-01-02T10:04:00Z"
}
```

`count`, `first_at` and `logged_at` are optional. Use them to send repeats as one frame.

Warnings, errors and critical logs with the same source, level, code and cause share a row in `system_logs`, which counts them. The cause is the `message` with the `error`, `errors`, `reason`, `termination_reason` and `exception` of the `detail`. IDs, times and numbers in it are ignored, except for error codes. Put other context in different keys of `detail`. After 20 different causes for one source, level and code within an hour, the others share one row. Info logs share a row only if they are identical.

## Server ACKs

- Event accepted: `{"kind":"ack","ok":true,"message":"accepted","id":"<uuid>","dispatched_clients":1}`
- Log saved: `{"kind":"ack","ok":true,"message":"logged"}`
- Validation error: `{"kind":"ack","ok":false,"message":"validation_error","detail":[...]}`
