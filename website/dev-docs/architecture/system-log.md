---
id: system-log
title: System Log
sidebar_position: 5
---

# System Log

Problems of all services end in one table, `system_logs`. Write normal log calls in the code. They are collected.

| Service | Collected by | Way to the table |
|---|---|---|
| Backend | `app/core/logs.py` | In memory, written every 2 seconds |
| Agent | `vendor/log_forwarder.py` | Log frames every 2 seconds, or after the reconnect |
| Analyzer | `event/log_forwarder.py` | The same |
| Dashboard | `lib/report-error.ts` | `POST /api/system-logs/browser`, for a signed-in admin |

Collected are levels from `warning` up, from loguru and from the standard `logging` module. This includes libraries, failed background tasks and threads, and requests that crash or answer with HTTP 5xx. Inside an `except` block the error and its traceback are added, even if the call has only a text. An `error` without an exception gets the last 15 calls that led to it.

`LOG_LEVEL` sets only what the console shows. It is `INFO` by default in all three services, and the table gets every problem with any value.

## Writing a log

```python
logger.warning("No candle for {}: {}", symbol, exc)

# With a fixed code and the context of this case
logger.bind(code="TRADE_DECISION_REJECTED_BY_BACKEND", detail={"event_id": event_id}).error("...")
```

- Keep the message the same for the same problem, and put titles, IDs and prices in `detail`.
- Without a code the log gets `module.function`.
- In the backend, log a step of a database transaction with `system_log_service.write(db, ...)`. An info row appears only if the transaction commits. A problem is kept after a rollback too.
- Use `logger.bind(stored=True)` in the backend for a line that must not enter the table.

## Repeats, limits and secrets

- A problem has a fingerprint of its source, level, code and cause. A repeat raises `count` and updates `last_seen_at`, the message and the detail. `created_at` stays the first time. See the [log frame](websocket-protocol.md#log-frame) for what belongs to the cause.
- After 20 different causes for one source, level and code within an hour, the others share one row.
- Each level keeps its newest `SYSTEM_LOG_MAX_ROWS_PER_LEVEL` rows. Older ones are deleted every 10 minutes, or after 500 writes.
- A message has at most 4,000 characters, a traceback 30,000 and a whole detail 40,000. The middle of a longer text is left out.
- While the database is away, up to 1,000 different logs wait in the backend. A worker keeps 200 while it is offline. If more arrive, `LOG_LINES_DROPPED` reports how many were lost.
- Keys, tokens and passwords are replaced before a log is stored. Agents and analyzers also remove the exact values of their own keys before sending.

## What is not in the table

Some problems happen before a service can reach the table: a backend that cannot start its database migration, or a worker with a wrong token. They are in the log of the container.
