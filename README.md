# AITradingSystem

<div align="center">
  <p><strong>Event-driven AI trading platform — from market signals to decisions to execution.</strong></p>
</div>

AITradingSystem is a self-hosted platform that connects market triggers to multi-agent AI trading groups, producing reasoned decisions and executing orders on your own infrastructure.

## 📖 Documentation

**[Read the full documentation →](https://docs.quantagenesis.space)**

The documentation covers:
- Complete installation and configuration guides
- Dashboard and trading group walkthroughs
- Developer integration guides for building custom triggers

For tag-based releases on a VPS, follow the [self-hosted GitHub Actions deployment guide](deploy/README.md). It includes scripts for runner registration, PostgreSQL with pgvector, and deployment checks.

## ⚡ Quick Start

Get the system running via Docker Compose in under 5 minutes.

### 1. Clone and Configure

```bash
git clone https://github.com/your-org/AITradingSystem.git
cd AITradingSystem
cp .env.example .env
```

Edit `.env` and set the required variables:
```dotenv
POSTGRES_PASSWORD=your_secure_password
AUTH_SECRET=your_32_char_hex_secret
ADMIN_PASSWORD=your_admin_password
```

### 2. Start the Stack

```bash
docker compose up -d
```

### 3. Open Dashboard

Navigate to `http://localhost:3333` and log in with the `admin` account.

## Live system topology

Sign in as admin and open **Topology** at `/topology` or follow the link from **Help**. The map refreshes every five seconds while visible. Use the list on small screens, search by name, symbol, role or model, and select any node to inspect details. **Graph** remains the shared research graph.

| Indicator | Meaning |
| --- | --- |
| Connected / Offline | The backend has an authenticated event WebSocket for that analyzer (trigger) or trading group, or the socket is absent. Quiet workers stay online. |
| Recent signal | The gateway accepted a signal or successfully wrote it to a group socket in the past ten seconds. Select an analyzer to see the recipients of its last signal. A successful write does not confirm a discussion or trade. |
| Account binding | A group uses that Trade Ops account. The link survives a disconnect. An account may serve multiple symbols. Analysis-only groups have no execution account by design. |
| Trading group | The symbol and interval describe the configured instrument. Trading groups also show leverage and the configured margin in USDT. Analysis-only groups omit execution settings. |
| Trade Ops | Enabled and Disabled reflect account activation. Position mode is Hedge or One-way. Margin mode is Isolated or Cross. These are saved settings. The map makes no exchange requests. |
| Experiences | This backend service shows its enable switch, profile, model and extraction schedule. Running means the schedule is active. Needs model means that extraction is waiting for a configured model. |
| Stale | The last refresh failed. The view preserves the previous snapshot and retries automatically. |

In **Experiences**, select a provider and model from **Config → LLM profiles**, use the On/Off switch and choose **Save changes**. The backend applies the settings immediately. When enabled without a model, agents can search saved experiences. Switching off pauses both agent search and automatic extraction while retaining the assignment, history and admin export. The first save with a shared model replaces any previous manual connection settings.

**Upgrade** the backend and dashboard together. Run `alembic upgrade head` in the backend before starting it. The container already does this. Upgrade and restart the analyzer and trading group workers to display the applied analyzer models and latest member activity. Older workers still show connectivity and saved configuration. No token changes are needed.

Total uptime sums observed connection intervals from this upgrade onward. It excludes offline gaps. A hard backend crash can lose the time since the latest successful 30-second checkpoint. The standard deployment uses one backend process for the event router and live presence.

## Analysis groups and the shared graph

Upgrade the backend, dashboard and both harnesses together. Run `alembic upgrade head` in the backend environment before starting the upgraded services.

1. In **Config → Skills**, create or import shared Markdown instructions, save a draft and publish it. Skills are optional.
2. In **Groups**, select **Analysis only**, choose the exchange, symbol and interval, then create the group. Open **Agents** and add each agent with its role, model, system prompt, tools and skills. Start the prompt from a template or write your own. Turn on the **Update graph** tool for agents that maintain findings and relationships. Connect the agent-tradinggroup harness using the group's token. Saved changes reach a connected group automatically and apply from the next discussion.
3. In **Triggers**, enable graph access for the analyzer and connect it with that trigger's token. News signals start group discussions.
4. Add instruments in **Config → Symbols & intervals**. Each symbol gets one asset in **Graph**. Removing a symbol removes its asset and incident relationships. Other nodes and their relationships stay available for research.
5. Open **Graph** to inspect events, assets, factors and their directed relationships. A relationship can include evidence and a signed impact weight. Each change records its author. If another writer has updated the graph, reopen the item at the latest revision before saving.

## Skill library rollout

Upgrade the backend database, Dashboard and group agents together. The migration imports the two bundled skills. Import custom local Markdown files under their original names and check each agent's applied revision in Topology before changing assignments. The agent needs HTTP access to `/api/agent/` on the same host as its WebSocket connection. Test the rollout with an analysis group first.

Publishing takes effect between discussions. Pausing revokes access while preserving assignments. Deleting also removes assignments. Restoring creates an unassigned draft. Agents reconcile on reconnect, and the backend rejects executable decisions made before a revocation.

## 🧱 Architecture

The platform runs as a set of independent standalone services connected to a central FastAPI backend over WebSocket:

- **Orchestrator Backend**: Validates, persists, and routes events.
- **Trigger Services**: Monitor external data (news, market, social) and publish signals.
- **Trading Group Services**: Run a multi-agent AI discussion on incoming signals and send trade decisions.
- **Execution Engine**: Translates decisions into real orders on Binance, BingX, Bybit, MEXC or OKX.

## 📄 License

This project is open-source. See the LICENSE file for details.
