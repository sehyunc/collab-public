#!/bin/bash
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "install-mac-personal.sh only supports macOS" >&2
  exit 1
fi

cd "$(dirname "$0")/.."

arch="$(uname -m)"
case "$arch" in
  arm64)
    package_arch="arm64"
    app_src="dist/mac-arm64/Collaborator.app"
    ;;
  x86_64)
    package_arch="x64"
    app_src="dist/mac/Collaborator.app"
    ;;
  *)
    echo "Unsupported macOS architecture: $arch" >&2
    exit 1
    ;;
esac

dest_app="/Applications/Collaborator.app"
backup_app="/Applications/Collaborator.app.backup-$(date +%Y%m%d-%H%M%S)"

git_commit="$(git rev-parse --short HEAD)"
git_branch="$(git branch --show-current)"
marker_json="$(mktemp)"

cleanup() {
  rm -f "$marker_json"
}
trap cleanup EXIT

cat >"$marker_json" <<EOF
{
  "personalBuild": true,
  "branch": "$git_branch",
  "commit": "$git_commit",
  "builtAt": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF

echo "Packaging Collaborator for $package_arch with updater disabled..."
COLLAB_DISABLE_UPDATER=1 bun ./scripts/package.mjs --no-sign --arch "$package_arch"

if [[ ! -d "$app_src" ]]; then
  echo "Built app not found: $app_src" >&2
  exit 1
fi

echo "Stopping running Collaborator processes..."
pkill -x Collaborator >/dev/null 2>&1 || true

if [[ -d "$dest_app" ]]; then
  echo "Backing up existing app to $backup_app"
  mv "$dest_app" "$backup_app"
fi

echo "Installing new app to $dest_app"
ditto "$app_src" "$dest_app"

echo "Stamping installed app as personal build"
ditto "$marker_json" "$dest_app/Contents/Resources/personal-build.json"

echo "Clearing quarantine flag if present"
xattr -dr com.apple.quarantine "$dest_app" >/dev/null 2>&1 || true

echo "Installed $dest_app"
echo "Source branch: $git_branch"
echo "Source commit: $git_commit"
echo "Backup app: $backup_app"
