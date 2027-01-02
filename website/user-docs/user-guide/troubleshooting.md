---
id: troubleshooting
title: Troubleshooting
sidebar_position: 8
---

# Troubleshooting

## No orders appearing

1. Check that the trade account is **bound** to the trading group.
2. Confirm the account **Mode** — in Simulated mode, orders are emulated; check the discussions panel to see if decisions are being made.
3. Open **Errors** and filter by the group's name as the source. Its warnings are under the level **Warnings**.

## Account deletion is blocked

Accounts with existing order history cannot be hard-deleted (audit protection). Unbind the account from all trading groups first, then delete.

## Execution fails with credential error

Inspect the system log entry — the `code` and `detail` fields contain the exchange's error message. Common causes:
- API key permissions too restrictive (requires futures trading permission)
- Wrong API endpoint (testnet key used in live mode or vice versa)
- Signature mismatch — check system clock synchronization

## Trigger shows Offline

The trigger's status is based on whether it has sent any event or system message in the last 5 minutes. Possible causes:
- The trigger service process stopped. The page **Errors** shows what it reported before. What happens without a connection to the backend, such as a wrong token at the start, is only in the log of its container
- The trigger is running but sending no events (all articles filtered out as low priority)
- WebSocket connection lost — the trigger should auto-reconnect with exponential backoff

## Backend won't start — AUTH_SECRET error

```
RuntimeError: AUTH_SECRET is not configured or is set to an insecure placeholder value.
```

Generate a proper secret and update your `.env`:

```bash
python3 -c "import secrets; print(secrets.token_hex(32))"
```

Do this only on a new installation. If the backend already ran with another `AUTH_SECRET`, restore that value: it also encrypts the saved API keys.

## "Cannot unlock ... key. Restore AUTH_SECRET or replace the key."

`AUTH_SECRET` differs from the one that the key was saved with. Until this is fixed, open trades are not synced, and agents and triggers with a saved key cannot connect.

- **You still have the old value**: put it back into `.env` and restart the backend.
- **The old value is lost**: enter the keys again in **Trade Ops → Trading Accounts**, **Config → LLM profiles** and **Decision models**, and for every agent and trigger that has its own key. For an exchange account, enter the key, the secret and the passphrase (OKX) in one step, without other changes. Use keys of the same exchange account if it still has open trades.

## Two triggers with the same token

Only **one active WebSocket session** is allowed per token. If a second instance tries to connect, it will be rejected with code `1008`. Check for accidentally duplicated `.env` files across trigger instances.

## Safe rollout order

Always follow: **Simulated → Sandbox → Live**

Never go directly to Live mode. Use Simulated to validate the full decision flow, Sandbox to validate exchange connectivity, and only then enable Live.
