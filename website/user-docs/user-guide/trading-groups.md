---
id: trading-groups
title: Trading Groups
sidebar_position: 4
---

# Trading Groups

A **trading group** represents the core logical unit that manages strategy execution and risk management for a specific market symbol. 

AITradingSystem offers **two flexible ways** to deploy and use a trading group, catering to both AI-agent workflows and traditional quantitative algorithmic strategies:

### 1. AI-Driven (Multi-Agent Team)
- **How it works**: Connects via WebSocket, listens for signal events pushed by Trigger services, orchestrates a structured group discussion among configured AI agents (e.g. Technical Analyst, News Analyst, Risk Analyst, and Group Leader), and makes a final trade decision.
- **Best for**: Qualitative analysis, sentiment analysis, multi-dimensional market reviews, and reasoning-based strategies using LLMs.

### 2. Direct/Algorithmic Strategy (No LLM Required)
- **How it works**: Connects via WebSocket using the trading group token. It implements a local programmatic strategy (such as RSI, MACD, or Bollinger Bands) by subscribing directly to market data feeds or receiving external signals. When its conditions are met, it sends a correctly formatted trade decision event directly to the platform.
- **Best for**: Traditional high-frequency, logic-driven, or indicator-based strategies. This mode completely bypasses triggers and LLM discussion overhead, minimizing latency and API costs.

---

## Configure an LLM profile

1. Open **Config → LLM profiles → Add provider**. Choose a descriptive name such as `Research gateway`.
2. Select **OpenAI compatible** for Chat Completions or **Anthropic Messages**. For FastAIGateway, choose the format you want the agent to send to the gateway.
3. Enter the **Base URL** and the gateway or provider **API key**. Use an API base such as `https://gateway.example/v1`. Leave off the operation path such as `/models` or `/chat/completions`. A bare host defaults to `/v1`.
4. Click **Save & sync**. Expand **Models** to filter the catalog or add an ID manually. Use the exact ID accepted by the gateway, including any namespace. **Sync models** adds new IDs and preserves existing assignments.
5. In **Groups → Agents**, select the provider and model. Leave **Connection overrides** empty to inherit the profile. For a different base URL, enter a separate key if the endpoint requires one.

The agent loads settings when it connects. Editing a profile sends a private update to connected groups and triggers. Leaving the key field empty when editing keeps the saved key. To change the base URL, replace the key or select **Remove saved key**.

If discovery fails, the saved profile stays available. Check that the backend can reach the gateway and that its key can list models. For a private or HTTP gateway, add the exact origin to the backend's `LLM_ALLOWED_ORIGINS`, for example `http://fastgateway:8080`. The agent must also be able to reach this address. For providers without a model catalog, turn off **Sync models after saving**.

Existing **LiteLLM by name** providers continue using the old environment defaults. Profiles with an explicit API format use only the keys assigned in the dashboard.

---

## Creating a trading group

1. Go to **Trading Groups**.
2. Click **Add Group** and fill in:
   - **Exchange** — one of the supported exchanges. Agents read prices from it
   - **Symbol** — e.g. `BTCUSDT`
   - **Interval** — e.g. `15m`
   - **Leverage** — multiplier applied to the group's margin
   - **Margin (USDT)** — default capital per trade
   - **Position Mode** — `oneway` or `hedge`
3. Under the **Trade Account** section of the group settings, select an account from the list and click **Bind**. Only accounts on the exchange of the group are listed.
4. Open **Agents** and add each agent with its role, provider, model, system prompt, tools and skills.
5. Ensure one agent has the `group_leader` role.
6. Save and copy the auto-generated **token** immediately.

---

## Agents and roles

| Role | Purpose |
|---|---|
| `group_leader` | **Required.** Makes the final decision after consulting all other members. |
| `technical_analyst` | Analyzes price charts and technical indicators |
| `news_analyst` | Interprets the news payload from the trigger event |
| `risk_analyst` | Evaluates risk-reward, leverage, and position sizing |
| `experience_retriever` | Retrieves relevant past trade lessons (future capability) |

Each agent can use a different LLM provider and model. The group leader typically uses your most capable model.

Each agent has its own **system prompt**, **tools** and **skills**. Set them in **Groups → Agents** when you add or edit the agent. Write the prompt yourself or start from a template. Turn on the **Update graph** tool for agents that may change the graph. A role is only a name and a code, so changing one agent never affects another. Saved changes reach a connected group automatically and apply from the next discussion.

---

## Discussion flow

When a trigger event arrives:

```
Receive event
     │
     ▼
Fetch market data (candles from the exchange of the group)
     │
     ▼
All non-leader members analyze in parallel (LLM calls)
     │
     ▼
Leader synthesizes opinions + makes final decision
     │
     ▼
Send decision back to backend (post_trade event)
     │
     ▼
Execution engine places order (if account is bound)
```

---

## Waiting for an event

Sometimes the leader likes an idea but misses one thing, such as a close above resistance or a central bank decision. It can then answer **MONITOR** and say what it waits for:

- **A price.** The system follows the 1m candles of the group's exchange. Bybit, OKX and Binance are supported.
- **A news event.** The analyzers compare new articles with it.
- **A time limit.** The group is also woken when the time is up, and then it must decide.

When the event happens, the group continues the same discussion with its earlier reports and its plan. New opinions and the order appear under the marker **Discussion continues**.

- A discussion waits for one event at a time and at most twice. A group has at most three open events, and it still handles other signals meanwhile.
- **Trading Groups → Discussions** lists what the group waits for, with the time left. Administrators can press **Stop waiting**.
- On the **Topology** page, click **Market monitor** to see the price streams and every open event.
- When the group opens a position, its waits for prices end. Waits for news stay.

The agent and the analyzer must run a version that supports this. Waiting for news needs at least one connected analyzer.

---

## Test Event

Use the **Test Event** button to fire a simulated trigger event directly from the dashboard. This is the fastest way to validate your group setup without running a real trigger service.

Select a preset (immediate / macro / market shock) and observe:
- Discussion logs for each member
- The leader's final decision
- Whether the execution hook fires (in Simulated mode)

---

## Connecting a trading group service

Like triggers, trading group services run as standalone Python worker processes. To deploy and run:

1. Clone the trading group repository:
   ```bash
   git clone https://github.com/QuantaGenesis/AITradingSystem-tradinggroup.git
   cd AITradingSystem-tradinggroup
   ```
2. Copy the environment configuration file:
   ```bash
   cp .env.example .env
   ```
3. Open `.env` and set the required variables:
   - **`TRADING_GROUP_TOKEN`**: Paste your copied trading group token.
   - **`EVENT_WS_URL`**: Point to the gateway event server (default: `ws://localhost:8000/ws/events`).
   - Also configure any provider API keys, model fallbacks, or tools.
4. Synchronize dependencies using `uv` and start the agent service:
   ```bash
   uv sync
   python3 run.py
   ```

See the [Trading Group Integration Guide](/dev-guide/integration/trading-group) for the full protocol.
