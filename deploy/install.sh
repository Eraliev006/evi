#!/usr/bin/env bash
set -euo pipefail
umask 077
archive=${1:?expected archive}
sha=${2:?expected release SHA}
digest=${3:?expected SHA-256 from the successful main workflow}
if [[ ! $sha =~ ^[a-f0-9]{40}$ || ! $digest =~ ^[a-f0-9]{64}$ || ${4:-} != --schema-compatible ]]; then
    echo "Check the revision, database backups and migration compatibility first." >&2
    exit 2
fi

root="$HOME/.local/share/evi"
mkdir -p "$root/releases"
exec 9>"$root/install.lock"
flock -n 9 || { echo "Deployment already running" >&2; exit 1; }
[[ $(node -p 'process.versions.node.split(".")[0]') == 26 ]]
[[ $(pnpm --version) == 11.24.0 ]]
for service in auth server; do
    test -r "$HOME/.config/evi/$service.env"
done
previous=""
if [[ -L $root/current ]]; then
    previous=$(readlink "$root/current")
    [[ $previous == "$root/releases/"* && -d $previous ]]
elif [[ -e $root/current ]]; then
    echo "Expected current to be a symlink" >&2
    exit 1
fi

stage=$(mktemp -d "$root/releases/$sha.XXXXXXXX")
switched=false
activate() {
    ln -s "$1" "$stage/link"
    node -e 'require("node:fs").renameSync(process.argv[1], process.argv[2])' "$stage/link" "$root/current"
}
cleanup() {
    status=$?
    trap - EXIT
    if [[ $switched == true && $status != 0 ]]; then
        echo "Deployment failed. Rolling back application files." >&2
        if [[ -n $previous ]]; then
            activate "$previous"
            systemctl --user restart evi@auth evi@server
        else
            systemctl --user stop evi@server evi@auth
            unlink "$root/current"
        fi
    fi
    if [[ $status != 0 ]]; then rm -rf -- "$stage"; fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
cp "$archive" "$stage/source.tar.gz"
cd "$stage"
echo "$digest  source.tar.gz" | sha256sum --check -
# git get-tar-commit-id only reads the header. Drain the remaining input under pipefail.
actual=$(gzip -dc source.tar.gz | { git get-tar-commit-id; cat >/dev/null; })
[[ $actual == "$sha" ]]
tar -xzf source.tar.gz
rm source.tar.gz
pnpm install --frozen-lockfile
pnpm -r typecheck
for service in auth server; do
    (
        cd "apps/$service"
        env -u DATABASE_URL node --env-file="$HOME/.config/evi/$service.env" -e '
            if (!process.env.DATABASE_URL) throw Error("Missing DATABASE_URL");
            require("node:child_process").execFileSync("pnpm", ["db:migrate"], {stdio: "inherit"});
        '
    )
done
activate "$stage"
switched=true
systemctl --user restart evi@auth evi@server
for attempt in {1..15}; do
    if systemctl --user is-active --quiet evi@auth && systemctl --user is-active --quiet evi@server &&
        [[ $(curl -s -o /dev/null --max-time 3 -w '%{http_code}' http://127.0.0.1:8081/auth/session) == 401 ]] &&
        curl -fsS --max-time 5 http://127.0.0.1:8080/models |
        node -e 'const m=JSON.parse(require("fs").readFileSync(0,"utf8")); process.exit(m.models.some(x=>x.id===m.defaultModel)?0:1)' 2>/dev/null
    then
        echo "Running $sha. Previous release: ${previous:-none}"
        exit 0
    fi
    sleep 2
done
echo "Auth or model readiness failed" >&2
exit 1
