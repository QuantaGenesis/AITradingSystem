---
id: triggers
title: Triggers
sidebar_position: 3
---

# Triggers

A **trigger** is a standalone service that monitors a data source and publishes market signals to the platform when it detects something worth trading.

---

## What triggers do

```
Data source (news, market data, social)
        │
        ▼
  Trigger service  ──── WebSocket ────►  Backend Gateway
                                              │
                                              ▼
                                       Trading Group(s)
```

The trigger authenticates with a token, subscribes to the gateway, and sends `event` messages whenever it detects a significant signal. It never places orders directly.

---

## Creating a trigger

1. Go to **Triggers** in the sidebar.
2. Click **Add Trigger**.
3. Enter a name (e.g. `news_crypto_coindesk`). The name becomes the trigger's identity across the platform.
4. Select an [LLM profile](./trading-groups.md#configure-an-llm-profile) and a model. Leave the key and URL overrides empty to inherit the profile. You can also select the environment defaults.
5. Save. The backend generates a unique **token** — copy it immediately.

---

## Connecting a trigger service

Each trigger is a standalone process (like the news analyzer) that runs outside Docker Compose. To deploy and run:

1. Clone the trigger repository:
   ```bash
   git clone https://github.com/QuantaGenesis/AITradingSystem-analyzer.git
   cd AITradingSystem-analyzer
   ```
2. Copy the environment configuration file:
   ```bash
   cp .env.example .env
   ```
3. Open `.env` and set the required variables:
   - **`EVENT_WS_TRIGGER_TOKEN`**: Paste your copied trigger token.
   - **`EVENT_WS_URL`**: Point to the gateway event server (default: `ws://localhost:8000/ws/events`).
   - Also configure the LLM settings. The default news source `rss` needs no key.
4. Synchronize dependencies using `uv` and start the trigger service:
   ```bash
   uv sync
   python3 run.py
   ```

Once started, the trigger service will connect to the gateway. Its status in the dashboard will change to **🟢 Online** once it successfully establishes a connection.

---

## How the news analyzer works

Every 3 minutes the analyzer asks its news sources: crypto newspapers, central banks, US statistics, regulators and world news. It sends only the few articles that can move the price of what your groups trade.

1. Old, known and unrelated articles are dropped. This uses no tokens.
2. The model compares all new titles in one short call. It rates their impact from 1 to 10 and recognizes the same event in different newspapers.
3. Articles with an impact of 6 or more are read in full and analyzed. Each one becomes a signal for the groups it concerns.

Without an online trading group the analyzer uses no tokens. After a restart it still knows which articles it has handled.

| Variable in `.env` | Default | Effect |
|---|---|---|
| `NEWS_MIN_IMPACT` | `6` | `5` gives more signals and more discussions, `7` only major events |
| `NEWS_MAX_AGE_MINUTES` | `360` | Older articles are ignored |
| `RSS_FEEDS` | built-in list | Your own list of feeds, as a JSON array |
| `NEWS_PROVIDERS` | `["rss"]` | Add `alpaca` for news that arrive at once. It needs a key |

If the analyzer runs in a container, set `NEWS_CACHE_DIR` to a folder on a volume. Check the terms of a news site before you add it.

---

## Trigger status

| Status | Meaning |
|---|---|
| 🟢 Online | Connected and recently active |
| 🔴 Offline | Not connected or no recent activity |

---

## Security: one session per token

Each trigger token allows **exactly one active WebSocket connection** at a time. If the same token tries to connect while already active, the new connection is rejected with code `1008`. This prevents duplicate signals from the same trigger.

---

## Reference implementations

| Name | Description |
|---|---|
| `AITradingSystem-analyzer` | Analyzes news through LiteLLM and publishes structured events |

See the [Trigger Integration Guide](/dev-guide/integration/trigger) to build your own.
