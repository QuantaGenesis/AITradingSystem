---
id: backlog
title: Backlog & Pending Features
sidebar_position: 4
---

# Backlog & Pending Features

The following architectural features are designed but not yet implemented in the current runtime:

## Experience System (pgvector)
The database schema supports `experiences` utilizing the `pgvector` extension. However, the runtime pipeline to extract lessons from closed trades via an LLM and the retrieval augmented generation (RAG) loop to inject them into the `experience_retriever` role are currently pending.

## Real-time Exchange User Streams
The Execution Engine currently relies on polling to synchronize order and position state (`ORDER_SYNC_INTERVAL_S`). A real-time WebSocket user data stream from exchanges (e.g., Binance User Data Stream) is needed to reduce latency when positions are manually closed outside the system.

## Scheduled Events
The `events` schema supports `trigger_at`, but no scheduler evaluates it yet. Waiting for a price or a news event is available through [event monitors](../architecture/event-system.md#event-monitors), which are stored in their own table and not in `events.condition`.

## Multi-Exchange Hedging
The position manager logic is currently optimized for single-exchange linear futures (`oneway` mode). Full support for `hedge` mode and cross-exchange arbitrage routing is pending further development of the Risk Manager module.
