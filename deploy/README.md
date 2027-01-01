# Deploy AITradingSystem with a self-hosted GitHub Actions runner

A release starts when you push a new stable version tag to **one service repository**. The runner builds and tests that commit on the VPS, checks that the tag is still the highest version in that repository, then updates just that service. Pushing `main` alone leaves the running application unchanged.

| Starting point | What to do |
| --- | --- |
| New VPS and empty database | Follow steps 1–7 in order. Release the backend first. |
| Runner and database already installed | Upload `check-deployment.sh`, run `bash ~/deploy/check-deployment.sh database`, then continue at [step 5](#5-check-the-service-workflows). |
| Both services already running | Go to [step 6](#6-publish-a-release) for the next release or [step 7](#7-verify-the-running-release) to inspect the current deployment. |
| Replacing a VPS and keeping data | Read [Move to another VPS](#move-to-another-vps) **before** initializing the new database. |

## What goes where

| File in this directory | Where to use it | Purpose |
| --- | --- | --- |
| [setup-runner.sh](setup-runner.sh) | VPS | Download and verify the runner, register it with the organization, and install its systemd service. |
| [init-db.sh](init-db.sh) | VPS | Create the stack files and secrets, start PostgreSQL 17, and enable and test pgvector. Both Compose files are embedded. |
| [check-deployment.sh](check-deployment.sh) | VPS | Check the database, API, frontend, and proxy without changing the deployment. |
| [workflows/backend.yml](workflows/backend.yml) | `AITradingSystem-backend/.github/workflows/deploy.yml` | Run backend tests and database migrations in isolation, then deploy the API. |
| [workflows/frontend.yml](workflows/frontend.yml) | `AITradingSystem-frontend-new/.github/workflows/deploy.yml` | Build Next.js, smoke-test the login page, then deploy and check the API proxy. |

The YAML files here are reference copies. GitHub runs the workflows in the two **private service repositories**. This repository holds the installation kit. The analyzer and trading-group workers have separate lifecycles.

The setup uses one Linux account on one VPS. The **runner** receives jobs from GitHub, the **stack** stores configuration, and Docker holds the data. Keep the stack outside the runner checkout directory.

```text
$HOME/
├── deploy/                         # Upload the three scripts here
├── actions-runner/                 # Runner installation and systemd helper
│   └── _work/                      # Disposable GitHub checkouts
└── aitrading/AITradingSystem/       # Persistent stack configuration
    ├── .env                        # Private, generated on the VPS
    ├── docker-compose.yml
    └── docker-compose.override.yml
```

## 1. Prepare the VPS

Use a trusted, non-root Linux account with sudo access on Ubuntu or Debian with systemd. Run the scripts as that account. Running them through `sudo bash` can place files in the wrong home directory. Linux x64 is the reference platform. The runner installer also recognizes ARM64, where service image dependencies need separate verification.

Install the command-line prerequisites on the VPS.

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl git jq openssl tar gzip coreutils util-linux
```

Install Docker Engine, Buildx, and the Compose plugin using Docker's instructions for [Ubuntu](https://docs.docker.com/engine/install/ubuntu/) or [Debian](https://docs.docker.com/engine/install/debian/). If the account needs Docker access, use the following commands and reconnect over SSH for the new group membership to take effect.

```bash
sudo systemctl enable --now docker
sudo usermod -aG docker "$(id -un)"
```

**Treat the runner as a production administrator.** Membership in the [Docker group grants root-level privileges](https://docs.docker.com/engine/install/linux-postinstall/). Limit repository write access, review workflow changes, restrict who can create, update, or delete `v*` tags, and keep untrusted pull requests off this runner. A tag can point to any commit containing a workflow. The workflows do not enforce ancestry from `main`.

Verify the tools as the deployment account.

```bash
id
git --version
curl --version
docker info >/dev/null
docker buildx version
docker compose version
df -h /
docker system df
```

Use Git 2.31+ for `--config-env`, curl 7.71+ for `--retry-all-errors` and Compose 2.24.4+ for [`!override`](https://docs.docker.com/reference/compose-file/merge/#replace-value). This feature replaces the base port mappings on a shared VPS. Allow outbound HTTPS to GitHub, image registries, and the package registries used by the builds. The workflow runs locally on the VPS and needs no SSH key stored in GitHub.

### Upload the scripts

Use SFTP to upload the three `.sh` files to `~/deploy/`. You can also run the following from the **workstation**, in the root of this repository. Replace `deploy-user@vps.example.com` with your SSH destination.

```bash
VPS=deploy-user@vps.example.com
ssh "$VPS" 'mkdir -p "$HOME/deploy"'
scp deploy/*.sh "$VPS:deploy/"
```

Each script runs directly on the VPS with `bash`. To prepare only the database, upload just `init-db.sh`. You can run it from any directory. Keep the files in Unix line-ending format.

## 2. Choose the stack directory

**Default setup** — leave `AITRADING_STACK_DIR` unset. Both service workflows and the VPS scripts use `$HOME/aitrading/AITradingSystem`, where `$HOME` belongs to the Linux account running the job. A different username on a new VPS requires no YAML edits.

**Custom setup** — for example, to keep the stack under `/srv`, run the following on the VPS for a new directory.

```bash
sudo install -d -m 700 -o "$(id -un)" -g "$(id -gn)" /srv/aitrading/AITradingSystem
export AITRADING_STACK_DIR=/srv/aitrading/AITradingSystem
```

Repeat the export in each new SSH session that runs the scripts. In **both** service repositories, go to **Settings → Secrets and variables → Actions → Variables → New repository variable**. Set [`AITRADING_STACK_DIR`](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-variables) to exactly `/srv/aitrading/AITradingSystem`. Use an absolute path. GitHub variable values containing literal `~` or `$HOME` will not expand in these workflows. An SSH shell export alone does not configure a systemd job.

## 3. Initialize PostgreSQL and pgvector

On the VPS, run the standalone installer and verify the result.

```bash
bash "$HOME/deploy/init-db.sh"
bash "$HOME/deploy/check-deployment.sh" database
```

Expect a healthy `aitrading-db`, a pgvector version, and distance `0` between identical test vectors. At this stage the two application containers can still be absent.

| Resource | Value |
| --- | --- |
| Compose project and network | `aitrading` and `aitrading_default` |
| PostgreSQL image | `pgvector/pgvector:pg17-trixie` |
| Database | `aitrading` on `database:5432` inside the Docker network |
| Database volume | `aitrading_postgres_data_ai` |
| Backend storage | `aitrading_backend_data` mounted at `/app/data` |
| Backend | `aitrading-backend` on `127.0.0.1:8889` → container port `8000` |
| Frontend | `aitrading-frontend` on `127.0.0.1:3333` → container port `3000` |

PostgreSQL has no published host port. Another PostgreSQL instance can continue to use host port 5432. Always use **both** generated Compose files together for this stack. The source checkout paths in the base file are replaced by the workflow at build time. No application clone is needed in the stack directory.

### Protect the configuration

The installer creates `.env` with mode `600` and random `POSTGRES_PASSWORD`, `AUTH_SECRET`, and `ADMIN_PASSWORD` values. Save a protected copy in your backup system, apart from the database backups: `AUTH_SECRET` unlocks the saved exchange and LLM keys, and without it they have to be entered again. Retrieve the initial credentials from the file in a private editor on the VPS. Never paste the file, the runner token, or expanded Compose configuration into an issue or CI log.

```bash
STACK_DIR="${AITRADING_STACK_DIR:-$HOME/aitrading/AITradingSystem}"
cd "$STACK_DIR"
ls -l .env
docker compose -p aitrading config --quiet
docker compose -p aitrading ps
```

- The initial login uses `ADMIN_USERNAME=admin` and the generated `ADMIN_PASSWORD`. Set your own credentials before the first backend release if desired.
- Use `FRONTEND_PORT` and `AITRADING_BACKEND_PORT` to avoid host port conflicts. Adjust `CORS_ORIGINS` to the actual browser origins, including scheme and port. Keep the database password URL-safe because it appears inside `DATABASE_URL`.
- The default frontend forwards `/api` and `/ws` to `http://backend:8000` on the Docker network. Leave `NEXT_PUBLIC_API_URL` and `NEXT_PUBLIC_WS_URL` empty for this setup. Public Next.js values are built into the frontend. Never put secrets there. Release a new frontend build after changing them.
- Re-running `init-db.sh` keeps the existing `.env` and refuses to overwrite different Compose settings. If the database volume exists and `.env` is missing, restore the original file. Editing `POSTGRES_PASSWORD` alone does not change the password in an initialized database.
- Keep the Compose project name `aitrading`. The workflows, network, and volumes use that name. Do not run `docker compose down -v` on a stack whose data you need.

## 4. Register the organization runner

### On GitHub

1. Open **QuantaGenesis → Settings → Actions → Runner groups** as an organization administrator. [Create or edit the group](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/manage-access) named exactly `AITradingSystem`.
2. Choose **Selected repositories** and grant access only to `AITradingSystem-backend` and `AITradingSystem-frontend-new`. Keep public repository access disabled. If the group restricts workflows, ensure both deployment workflows can run from the intended release tags.
3. Keep one eligible production runner in the group. A second eligible VPS can pick up a release intended for the first one.
4. Go to **Settings → Actions → Runners → New self-hosted runner → Linux**. Get the temporary [organization registration token](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/add-runners) from the generated configuration command. It expires after one hour. Copy only the token value.

### On the VPS

```bash
bash "$HOME/deploy/setup-runner.sh"
```

The installer uses organization `QuantaGenesis`, group `AITradingSystem`, runner name `AITradingSystem`, and work directory `_work` by default. Set `AITRADING_GITHUB_ORG` or `AITRADING_RUNNER_NAME` in the shell before running it to use a different organization or a unique machine name. The workflow selects the **group** and the **Linux label**. The runner name can change.

On a fresh install the script downloads the current GitHub Actions runner and verifies the SHA-256 digest published for that release. Paste the registration token at the hidden prompt. The script uses `sudo` for the [systemd service](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/configure-the-application) only. If you already registered a runner in `~/actions-runner` with the matching organization and group, it reuses that registration. Do not start a second copy with `./run.sh`.

Verify the service and GitHub connection.

```bash
cd "$HOME/actions-runner"
sudo ./svc.sh status
sudo journalctl -u "$(cat .service)" -n 30 --no-pager
```

Look for `active (running)` and `Listening for Jobs`, then confirm **Idle** in GitHub when no job is running. No additional runner label, permanent personal access token, deploy key, or passwordless sudo rule is required by the workflows.

## 5. Check the service workflows

On the **workstation**, confirm each private service repository already contains `.github/workflows/deploy.yml`. Skip the copy and commit steps if the workflows are already present. When the real workflows change, review the differences before refreshing the copies here.

For new repositories, start from the directory containing the three sibling checkouts. The following commands preserve any existing workflow.

```bash
mkdir -p AITradingSystem-backend/.github/workflows AITradingSystem-frontend-new/.github/workflows
cp -n AITradingSystem/deploy/workflows/backend.yml AITradingSystem-backend/.github/workflows/deploy.yml
cp -n AITradingSystem/deploy/workflows/frontend.yml AITradingSystem-frontend-new/.github/workflows/deploy.yml
diff -u AITradingSystem/deploy/workflows/backend.yml AITradingSystem-backend/.github/workflows/deploy.yml
diff -u AITradingSystem/deploy/workflows/frontend.yml AITradingSystem-frontend-new/.github/workflows/deploy.yml
```

If you just added a workflow, run the following inside **that service repository** on `main`. Review staged changes first. Use your normal pull request process if branch protection requires it.

```bash
git status --short --branch
git add .github/workflows/deploy.yml
git diff --cached
git commit -m "Deploy stable release tags using the AITradingSystem runner"
git push origin main
```

Confirm that GitHub Actions is enabled in both repositories and the pinned `actions/checkout` action is allowed. Each workflow requests `contents: read` and uses the job's temporary GitHub token to inspect remote tags. The commit you tag must include its own deployment workflow.

## 6. Publish a release

**First boot** — release the backend, wait for the successful deployment, and run the backend check. Then release the frontend. Its final check needs the live backend. For later updates release only the changed service, keeping API and database compatibility in mind.

In the **workstation checkout of the service you are releasing**, review the commit and list remote stable tags. These examples assume the reviewed changes have already landed on `origin/main`.

```bash
git status --short --branch
git fetch origin main --tags
git log -1 --oneline origin/main
git ls-remote --tags --refs origin 'refs/tags/v*' \
  | awk '$2 ~ /^refs\/tags\/v[0-9]+\.[0-9]+\.[0-9]+$/ {print $2}' | sort -V | tail -5
```

Choose a **new, higher** version for this repository. For example, if the latest version is `v1.0.0`, use `v1.0.1`. Push only that tag.

```bash
TAG=v1.0.1
git tag -a "$TAG" origin/main -m "Release $TAG" &&
  git push origin "refs/tags/$TAG"
```

Open **GitHub → service repository → Actions → Deploy backend …** or **Deploy frontend …**. Read the final step as well as the job status. The repositories have independent versions and can both use the same tag name.

| Event | Result |
| --- | --- |
| Push to `main` without a new tag | No deployment. |
| Create `v1.10.0` when the previous highest version is `v1.9.9` | The new version can deploy after its checks pass. |
| Create an older stable tag, or a newer release arrives during a build | Build and tests may run. The final step skips an outdated tag and can still be green. |
| Push `v1.2.3-rc.1`, `1.2.3`, or `latest` | No matching stable release workflow. |
| Delete an existing tag or move its reference | The deployment job requires a newly created tag. Keep release tags immutable. |

### What the runner does

1. Checks out the tagged commit into `_work`. A temporary Compose override sets the build context to that checkout and records the release version and commit as image labels.
2. Builds a local image such as `aitrading-backend:v1.0.1`. The backend runs Alembic and unit tests against a disposable PostgreSQL container with temporary storage. The frontend runs a separate candidate container and checks `/login`.
3. Takes the shared `.deploy.lock` and compares the remote tag version and commit against the checkout. A higher tag blocks an older release even if the higher version's build later fails.
4. Marks the selected image `:latest` locally and runs Compose with `--no-deps --no-build --pull never` for that service. The backend runs `alembic upgrade head` against production at startup. Take a backup before schema changes.
5. Checks the live backend or frontend and API proxy. A failed check after replacement requires investigation. There is no automatic rollback of the application or database.

## 7. Verify the running release

Run these commands on the **VPS** at the corresponding milestones.

```bash
# After the first backend release
bash "$HOME/deploy/check-deployment.sh" backend

# After the frontend release, or for a routine check of the full stack
bash "$HOME/deploy/check-deployment.sh" all
```

The full check validates PostgreSQL credentials and pgvector, reads the live container version and revision labels, checks `/health` for `{"status":"ok"}`, and expects HTTP 200 on `/login`. **HTTP 401 on `/api/auth/me` is expected** for this anonymous request. It verifies that the frontend proxy can reach the protected API. Compare the displayed version and revision with the release you intended to deploy.

To open the private dashboard, start a tunnel from the **workstation** and leave it running.

```bash
ssh -N -L 3333:127.0.0.1:3333 deploy-user@vps.example.com
```

Open [http://127.0.0.1:3333/login](http://127.0.0.1:3333/login). Adjust the remote port if you changed `FRONTEND_PORT`. For a public domain, put an HTTPS reverse proxy in front of the loopback frontend, support WebSocket upgrades on `/ws`, and update `CORS_ORIGINS` before releasing the backend. Keep PostgreSQL private.

## Troubleshooting

Run these commands on the VPS. Inspect output privately and remove sensitive values before sharing logs.

```bash
cd "${AITRADING_STACK_DIR:-$HOME/aitrading/AITradingSystem}"
docker compose -p aitrading ps -a
docker compose -p aitrading logs --tail=80 database backend frontend
docker system df
df -h /
sudo journalctl -u "$(cat "$HOME/actions-runner/.service")" -n 60 --no-pager
```

| Symptom | Check or action |
| --- | --- |
| No run appeared | Confirm the tag was newly pushed to the correct service repository, matches `vX.Y.Z`, and points at a commit containing the workflow. |
| Waiting for a runner | Check GitHub **Idle**, group name `AITradingSystem`, Linux label, repository access, and network connectivity. One runner processes one job at a time. |
| Setup reports missing dependencies | Inspect the runner's message. If required, run `sudo ./bin/installdependencies.sh` inside `~/actions-runner`, then retry the installer. For an expired token, generate a new organization token. |
| Docker permission denied | Check `id` and `docker info` as the service account. After changing groups, reconnect and restart the idle runner using `sudo ./svc.sh stop` then `sudo ./svc.sh start` inside `~/actions-runner`. |
| Missing files or invalid Compose configuration | Check the systemd service account, stack path, permissions, and the Actions variable in both repositories. Verify Compose supports `!override`. |
| First backend build seems slow | Watch the build step. Downloading machine learning dependencies and exporting large image layers can take several minutes. Check free disk and Docker usage before retrying. The backend job timeout is 90 minutes and the frontend timeout is 45 minutes. |
| Frontend reports `service "backend" is not running` | Release the backend, verify `check-deployment.sh backend`, then re-run the frontend job if its tag is still current. |
| A green run did not change the live version | Look for `Skipping …` in the last step. Check the highest remote stable tag, then compare the live labels with your intended commit. |
| API or frontend check failed after replacement | Inspect the affected service logs, migration output, port bindings and proxy settings. The new container may already be live. Verify the running labels before choosing recovery steps. |

### Retry or recover a release

For a temporary problem, correct the cause, then use **Actions → workflow run → Re-run failed jobs** if the original tag is still the highest release and points to the same commit. GitHub allows [re-runs within 30 days](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs) of the initial run.

For a code regression, review the last working commit and its compatibility with the current database schema. Publish the correction or tag a compatible known-good commit with a **new higher version**. In step 6, replace `origin/main` in `git tag -a` with that reviewed commit SHA if needed. An older tag will be skipped. Replacing the application image cannot undo a migration. Plan database recovery separately and validate backups before making destructive changes.

## Move to another VPS

Use a maintenance window. A runner registration, a Docker volume, and a Git tag each serve a different purpose. Registering a new runner transfers no application data.

1. Prepare the new host using steps 1–2. Pause releases. Wait for jobs to finish, then pause external workers and order execution. The block below disables the old runner and stops the old application containers. It keeps the database running for the dump.
2. Back up the database and the original `.env` on the **old VPS**. The following block uses a private directory and verifies that the dump's table of contents can be read. Check the command exit status before proceeding.

```bash
(
  set -euo pipefail
  umask 077
  cd "${AITRADING_STACK_DIR:-$HOME/aitrading/AITradingSystem}"
  sudo systemctl disable --now "$(cat "$HOME/actions-runner/.service")"
  docker compose -p aitrading stop frontend backend
  backup=$(mktemp -d "$HOME/aitrading-backup.XXXXXXXX")
  cp .env "$backup/.env"
  docker compose -p aitrading exec -T database pg_dump -U postgres -d aitrading -Fc > "$backup/aitrading.dump"
  docker compose -p aitrading exec -T database pg_restore --list < "$backup/aitrading.dump" >/dev/null
  printf 'Protected backup directory: %s\n' "$backup"
)
```

3. Transfer the backup files over a secure connection to a fresh `~/restore/` directory on the **new VPS**, including the hidden `.env` file. Protect the directory with mode `700` and files with mode `600`. Compare any customized Compose settings. The dump covers PostgreSQL only. Inspect `aitrading_backend_data` separately for required files such as local models or caches. For example, run the following from the **workstation** with the actual hosts and backup directory name.

```bash
OLD=deploy-user@old-vps.example.com
NEW=ubuntu@new-vps.example.com
BACKUP=aitrading-backup.XXXXXXXX
ssh "$NEW" 'mkdir -m 700 "$HOME/restore"' &&
  scp -3 "$OLD:$BACKUP/.env" "$OLD:$BACKUP/aitrading.dump" "$NEW:restore/" &&
  ssh "$NEW" 'chmod 600 "$HOME/restore/.env" "$HOME/restore/aitrading.dump"'
```

4. On a **fresh destination** with no application data, install the saved secrets before initializing PostgreSQL. Restore the dump before any backend deployment. Use a trusted dump and [review the PostgreSQL restore options](https://www.postgresql.org/docs/17/app-pgrestore.html) when changing major versions.

```bash
(
  set -euo pipefail
  stack="${AITRADING_STACK_DIR:-$HOME/aitrading/AITradingSystem}"
  test -s "$HOME/restore/aitrading.dump"
  test -s "$HOME/restore/.env"
  test ! -e "$stack/.env"
  volumes=$(docker volume ls --format '{{.Name}}')
  if grep -Fxq aitrading_postgres_data_ai <<< "$volumes"; then
    echo "Existing database volume found. Stop and inspect the destination." >&2
    exit 1
  fi
  mkdir -p -m 700 "$stack"
  install -m 600 "$HOME/restore/.env" "$stack/.env"
  bash "$HOME/deploy/init-db.sh"
  cd "$stack"
  docker compose -p aitrading exec -T database pg_restore \
    -U postgres -d aitrading --single-transaction --exit-on-error --no-owner --no-privileges \
    < "$HOME/restore/aitrading.dump"
  bash "$HOME/deploy/check-deployment.sh" database
)
```

5. Confirm the restored application data. Keep the old runner offline. Register the new machine with a unique name, for example `AITRADING_RUNNER_NAME=aitrading-new bash ~/deploy/setup-runner.sh`. Update or remove both repositories' `AITRADING_STACK_DIR` variables as appropriate.
6. Check the workflow copies and redeploy the backend first, then the frontend. Re-run eligible latest tags or create new higher versions. Existing tags do not fire automatically on a new runner.
7. Verify the release labels, login, application data, and proxy. Switch traffic to the new host, then resume workers and order execution on only one installation. Retain a protected backup and retire the old runner from GitHub after validation.

## Maintaining this kit

The workflow copies do not sync automatically. Run the comparisons in step 5 after changing either service workflow. When the root `docker-compose.yml` changes, review the embedded stack in `init-db.sh` and the VPS override together. Apply reviewed changes to existing servers deliberately. A service release updates its image and leaves the stack configuration and database volume in place.
