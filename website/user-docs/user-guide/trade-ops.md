---
id: trade-ops
title: Trade Ops
sidebar_position: 7
---

# Trade Ops

The Trade Ops section is where you manage execution accounts, view order history, and monitor system logs.

---

## Trade Accounts

Manage the exchange API keys that allow the system to place real orders.
See the [Trade Accounts](../configuration/trading-accounts) configuration guide for details on setting up and binding accounts.

---

## Order History

View a consolidated list of all orders placed by the system across all trading groups.
You can filter by group, status, and time range.

---

## System Logs

The steps of each trade and the problems of the whole system. This is the primary place to look when troubleshooting issues with execution, trigger connectivity, or trading group discussions.

You can filter by:
- **Level**: `info`, `warning`, `error`, `critical`
- **Source**: Which component generated the log
- **Code**: The specific event code (e.g., `DECISION_MADE`, `ORDER_FILLED`)

The **Errors** page in the menu lists only problems.

- **What is collected**: every warning and error of the backend, the agents, the analyzers and the dashboard of a signed-in admin. An agent or analyzer that loses its connection sends its logs after the reconnect.
- **Repeats**: a warning or error that happens again stays one row. **Times** counts it. The time and the details are from the last occurrence, and the details also show when it happened first. Two errors are the same if they differ only in IDs, times, prices and similar numbers. An error code or HTTP status makes a difference.
- **Stack trace**: **View** shows where an error happened, call by call.
- **Limit**: the system stores the newest 5,000 rows of each level. **Rows per page** only changes how many of them one page shows. See `SYSTEM_LOG_MAX_ROWS_PER_LEVEL` in the [environment variables](../installation/environment.md).
- **Keys**: API keys, secrets, tokens and passwords are replaced by `***`.
