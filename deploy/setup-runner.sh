#!/usr/bin/env bash
# Run as the Linux account that owns the stack and has Docker access.
set -euo pipefail
umask 077

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

(( EUID != 0 )) || fail "Run as the deployment user without sudo."
[[ $(uname -s) == Linux ]] || fail "This installer requires Linux with systemd."
for tool in curl docker flock git jq openssl sha256sum sudo systemctl tar; do
  command -v "$tool" >/dev/null || fail "Install $tool first. See deploy/README.md."
done
docker info >/dev/null || fail "Check Docker access for $(id -un) and log in again after changing groups."
docker compose version
docker buildx version

org=${AITRADING_GITHUB_ORG:-QuantaGenesis}
group=AITradingSystem
name=${AITRADING_RUNNER_NAME:-AITradingSystem}
url="https://github.com/$org"
runner_dir="$HOME/actions-runner"
[[ $org =~ ^[A-Za-z0-9-]+$ ]] || fail "Use the GitHub organization name without a URL."
[[ $runner_dir != *[[:space:]]* ]] || fail "Use a home directory without spaces."

# Stage the download separately so a failed checksum leaves no partial install.
if [[ ! -x "$runner_dir/config.sh" ]]; then
  case $(uname -m) in
    x86_64) arch=x64 ;;
    aarch64) arch=arm64 ;;
    *) fail "Expected Linux x64 or ARM64." ;;
  esac
  mkdir -p "$runner_dir"
  [[ -z $(ls -A "$runner_dir") ]] || fail "Inspect the files in $runner_dir before installing."
  work_dir=$(mktemp -d "$HOME/.runner-install.XXXXXXXX")
  trap 'rm -rf -- "$work_dir"' EXIT
  cd "$work_dir"
  fetch=(curl --proto '=https' --fail --silent --show-error --location --retry 3 --connect-timeout 15)
  "${fetch[@]}" https://api.github.com/repos/actions/runner/releases/latest -o release.json
  version=$(jq -er '.tag_name | ltrimstr("v")' release.json)
  [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Unexpected runner version."
  file="actions-runner-linux-$arch-$version.tar.gz"
  digest=$(jq -r --arg file "$file" '.assets[] | select(.name == $file) | .digest' release.json)
  [[ $digest =~ ^sha256:[0-9a-f]{64}$ ]] || fail "GitHub did not supply a SHA-256 digest for $file."
  echo "Downloading $file"
  "${fetch[@]}" "https://github.com/actions/runner/releases/download/v$version/$file" -o "$file"
  printf '%s  %s\n' "${digest#sha256:}" "$file" | sha256sum --check -
  tar -xzf "$file" -C "$runner_dir"
fi

cd "$runner_dir"
if [[ ! -f .runner ]]; then
  echo "Registering $name in $org / $group. Use the organization registration token."
  read -r -s -p "Registration token (hidden): " token
  printf '\n'
  [[ -n $token ]] || fail "A fresh registration token is required."
  ACTIONS_RUNNER_INPUT_TOKEN="$token" ./config.sh --unattended \
    --url "$url" --runnergroup "$group" --name "$name" --work _work
  unset token
fi

# Check new and reused registrations before starting any service.
jq -e --arg url "$url" --arg group "$group" '
  with_entries(.key |= ascii_downcase) |
  ((.githuburl | rtrimstr("/") | ascii_downcase) == ($url | ascii_downcase)) and .poolname == $group
' .runner >/dev/null || fail "Check the existing registration in $runner_dir and GitHub before continuing."

if [[ ! -s .service ]]; then
  sudo ./svc.sh install "$(id -un)"
fi
unit=$(<.service)
if ! systemctl is-active --quiet "$unit"; then
  sudo ./svc.sh start
fi
sudo ./svc.sh status
echo "Confirm the runner is Idle in GitHub. To inspect the listener, run:"
printf 'sudo journalctl -u %s -n 30 --no-pager\n' "$unit"
