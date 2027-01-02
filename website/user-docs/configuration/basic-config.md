---
id: basic-config
title: Basic Configuration
sidebar_position: 1
---

# Basic Configuration

Before creating triggers or trading groups, fill in the **Config** page of the dashboard. Its tabs follow the recommended order: **Symbols & intervals**, **LLM profiles**, **Decision models**, **Skills**.

Agents are configured inside each trading group, under **Groups → Agents**. Config holds only what several groups and triggers share.

---

## Symbols & intervals

### Symbols

A **symbol** is a specific tradeable instrument. Examples: `BTCUSDT`, `ETHUSDT`, `SOLUSDT`.

### Intervals

An **interval** sets the primary timeframe for the trading group's analysis. Examples: `1m`, `5m`, `15m`, `1h`, `4h`, `1d`.

### Exchanges

Exchanges are not configured here. A trading group and a trade account each select one from the list that the system supports: Binance, BingX, Bybit, MEXC and OKX.

---

## LLM profiles

An **LLM profile** is a connection to an LLM provider: its API format, base URL, key and models. Each agent selects a provider and a model from this list. See [Configure an LLM profile](../user-guide/trading-groups#configure-an-llm-profile) for the steps.

---

## Decision models

**Optional.** A decision model answers short market reads for a trading group and evaluates news for a trigger. Add the provider here, then select the model in **Groups → Overview** or **Triggers**.

---

## Skills

**Optional.** A **skill** is a shared Markdown instruction that several agents can use. Create or import it, save a draft and publish it. Only published skills can be assigned to an agent.

---

## Recommended setup order

1. In **Symbols & intervals**, add the symbols and intervals you trade.
2. In **LLM profiles**, add at least one provider. You need its API key.
3. Add decision models and skills if you want to use them.
4. Create triggers and trading groups. Every trading group needs a `group_leader` agent. See [Agents and roles](../user-guide/trading-groups#agents-and-roles).
