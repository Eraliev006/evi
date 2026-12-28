#!/usr/bin/env bash
set -euo pipefail

# Only the package and activation logic run for real. Never contact a host or a database.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home"
export PATH="$tmp/bin:$PATH"
mkdir -p "$tmp/bin" "$HOME/.config/evi"
for app in auth server; do
    echo "DATABASE_URL=postgres://localhost:1/${app}_test" > "$HOME/.config/evi/$app.env"
done
cat > "$tmp/bin/pnpm" <<'SHIM'
#!/usr/bin/env bash
case "$*" in
    --version) echo 11.24.0 ;;
    'install --frozen-lockfile') test -f pnpm-lock.yaml ;;
    '-r typecheck') test -f packages/contracts/src/index.ts ;;
    db:migrate) test -f drizzle.config.ts && [[ $DATABASE_URL == postgres://localhost:1/*_test ]] ;;
    *) exit 1 ;;
esac
SHIM
cat > "$tmp/bin/systemctl" <<'SHIM'
#!/usr/bin/env bash
echo "$*" >> "$HOME/events"
SHIM
cat > "$tmp/bin/curl" <<'SHIM'
#!/usr/bin/env bash
case "$*" in
    */auth/session) echo 401 ;;
    */models) echo "{\"models\":[{\"id\":\"local\"}],\"defaultModel\":\"${MODEL:-local}\"}" ;;
    *) exit 1 ;;
esac
SHIM
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/sleep"
chmod +x "$tmp/bin/"*
sha=$(git rev-parse HEAD)
archive="$tmp/evi.tar.gz"
bash deploy/package.sh "$sha" "$archive"
tar -tzf "$archive" > "$tmp/paths"
if grep -Eq '(^|/)(\.env|node_modules|\.git|knowledge|\.learning|\.private)(/|$)' "$tmp/paths"; then
    echo "Unexpected private file in package" >&2
    exit 1
fi
digest=$(sha256sum "$archive" | cut -d ' ' -f 1)
install_release() {
    bash deploy/install.sh "$archive" "$sha" "$1" --schema-compatible
}
current="$HOME/.local/share/evi/current"
if install_release "$(printf '%064d' 0)"; then exit 1; fi
[[ ! -e $current && ! -f $HOME/events ]]
install_release "$digest"
previous=$(readlink "$current")
[[ -f $previous/apps/server/src/main.ts ]]
export MODEL=missing
if install_release "$digest"; then exit 1; fi
[[ $(readlink "$current") == "$previous" ]]
[[ $(grep -c 'restart evi@auth evi@server' "$HOME/events") == 3 ]]
echo "Deployment rehearsal passed"
