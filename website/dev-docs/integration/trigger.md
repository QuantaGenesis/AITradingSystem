---
id: trigger
title: Trigger Integration Guide
sidebar_position: 1
---

# Trigger Integration Guide

A trigger monitors an external data source and sends market signals to the backend.

## Connection

```text
ws://localhost:8000/ws/events?trigger_token=<YOUR_TOKEN>
```

The connection ACK includes the trigger config and connected trading groups.

```json
{
  "kind": "ack",
  "ok": true,
  "message": "connected",
  "client_id": "trigger:social_twitter:<connection-id>",
  "subscriptions": ["__trigger_config__", "social_twitter"],
  "config": {
    "name": "social_twitter",
    "provider_name": "openrouter",
    "model_name": "openai/gpt-4o-mini",
    "trading_groups": []
  }
}
```

## Sending Signals

```json
{
  "kind": "event",
  "category": "signal",
  "priority": 7,
  "targets": ["trade_crypto_btcusdt_15m"],
  "title": "BTC dump after CPI data",
  "payload": {
    "signal_type": "immediate",
    "sentiment": "bearish",
    "action_window": "now",
    "analysis": "CPI higher than expected at 3.5%. BTC dropped 2.4% in 15 minutes.",
    "affected_symbols": ["BTCUSDT"]
  },
  "tags": ["btc", "cpi", "macro"],
  "trace": {
    "correlation_id": "source-run-id",
    "causation_id": "source-item-id"
  }
}
```

The `payload` field is a JSON object. Do not send a JSON string.

:::warning
Triggers are not allowed to send `category: "decision"` events. Attempting to do so returns `forbidden_event`.
:::

## Watching for Awaited News

Trading groups can wait for a news event. A trigger that connects with the header `X-Monitor-Protocol: 1` receives the open conditions as `config.news_monitors` in the ACK, and again in a `config_update` titled `news_monitors_changed`.

```json
{
  "monitor_id": "uuid",
  "condition_id": "c1",
  "event": "The Federal Reserve announces its rate decision",
  "symbol": "BTCUSDT",
  "published_after": "2027-01-02T18:20:00+00:00",
  "expires_at": "2027-01-03T18:50:00+00:00",
  "known_urls": ["https://news.example/preview"]
}
```

Skip articles published before `published_after` and those in `known_urls`. Report a match with a [`monitor_match` frame](../architecture/websocket-protocol.md#event-monitor-frames). Send the article as a normal signal too. The gateway leaves out the groups that already received it through their monitor.

## Sending Logs

```json
{
  "kind": "log",
  "level": "info",
  "code": "TRIGGER_HEARTBEAT",
  "message": "Twitter monitor processed 1500 tweets in the last 5 minutes.",
  "detail": {}
}
```

Do not send `source` or `source_id`; the gateway injects source identity from the trigger token.

Send errors here too. The system log [counts repeats](../architecture/websocket-protocol.md#log-frame) in one row.

