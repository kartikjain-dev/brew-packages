#!/usr/bin/env bash
# Database test for brew-migrate. DATABASE_URL must point at a throwaway
# Postgres: it creates tables and brew_meta there.
#
#   DATABASE_URL=postgres://… supabase/migrate/test-brew-migrate.sh
set -euo pipefail
: "${DATABASE_URL:?set DATABASE_URL to a throwaway database}"
run="$(cd "$(dirname "$0")" && pwd)/brew-migrate"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }
sql() { psql "$DATABASE_URL" -X -Atc "$1"; }
# Runs brew-migrate, which must fail with the given exit status ('any' = non-zero).
refused() {
  local want=$1 got=0; shift
  "$run" "$@" >"$tmp/out" 2>&1 || got=$?
  [[ $got -ne 0 ]] || fail "accepted: $*"
  [[ $want == any || $got -eq $want ]] || { cat "$tmp/out" >&2; fail "exit $got, wanted $want: $*"; }
}

# A directory with spaces, quotes, a backslash, a colon, a dollar sign and a
# backtick.
dir="$tmp/Brew Labs/it's a \\n \"test\" :x \$y \`z"
mkdir -p "$dir"
echo "create table public.bm_spaced (n int); insert into public.bm_spaced values (1);" >"$dir/0001_spaced.sql"

(cd "$tmp" && "$run" "us98=$dir") >"$tmp/out"
grep -q 'applying     us98/0001_spaced.sql' "$tmp/out" || fail "not applied"
[[ $(sql 'select count(*) from public.bm_spaced') == 1 ]] || fail "not applied exactly once"
want=$(shasum -a 256 <"$dir/0001_spaced.sql" 2>/dev/null || sha256sum <"$dir/0001_spaced.sql")
have=$(sql "select checksum from brew_meta.applied where component = 'us98' and file = '0001_spaced.sql'")
[[ $have =~ ^[0-9a-f]{64}$ && $have == "${want%% *}" ]] || fail "ledger checksum differs: $have"
ok "a path with spaces and quotes applies once, with its checksum"

"$run" "us98=$dir" >"$tmp/out"
grep -q 'up to date   us98/0001_spaced.sql' "$tmp/out" || fail "re-run was not a no-op"
[[ $(sql 'select count(*) from public.bm_spaced') == 1 ]] || fail "re-run applied it again"
ok "re-run is a no-op"

echo "-- edited" >>"$dir/0001_spaced.sql"
refused any "us98=$dir"
grep -q 'changed after it was applied' "$tmp/out" || fail "wrong error for an edited file"
ok "an edited file is refused"

mkdir -p "$tmp/roll back"
echo "create table public.bm_rollback (n int); select 1/0;" >"$tmp/roll back/0001_boom.sql"
refused any "us98boom=$tmp/roll back"
grep -q 'division by zero' "$tmp/out" || { cat "$tmp/out" >&2; fail "failed for another reason"; }
[[ $(sql "select to_regclass('public.bm_rollback') is null") == t ]] || fail "table survived a failed file"
[[ $(sql "select count(*) from brew_meta.applied where component = 'us98boom'") == 0 ]] || fail "ledger row survived"
ok "a failing file leaves neither its table nor a ledger row"

# Names with spaces and punctuation, and relative directories that start with
# ~ or -, apply.
mkdir -p "$tmp/~home" "$tmp/-dash"
echo "create table public.bm_tilde (n int);" >"$tmp/~home/0001 add+index (rls).sql"
echo "create table public.bm_dash (n int);" >"$tmp/-dash/0001_café@x.sql"
(cd "$tmp" && "$run" "my app=~home" "us98dash=-dash") >"$tmp/out" || { cat "$tmp/out" >&2; fail "refused a usable name"; }
[[ $(sql "select to_regclass('public.bm_tilde') is not null and to_regclass('public.bm_dash') is not null") == t ]] ||
  fail "not applied"
ok "names with spaces and punctuation, and ~ or - directories, apply"

# Refused names must stop the run before anything is written, even for good
# files that sort first.
for bad in "0002'quote.sql" '0002\back.sql' '0002$x.sql' '0002%.sql'; do
  d="$tmp/bad"; rm -rf "$d"; mkdir -p "$d"
  echo "create table public.bm_bad (n int);" >"$d/0001_good.sql"
  echo "select 1;" >"$d/$bad"
  refused 65 "us98bad=$d"
  [[ $(sql "select to_regclass('public.bm_bad') is null") == t ]] || fail "wrote before refusing $bad"
done
ok "unsupported file names are refused before any write"

refused 65 "x'y=$dir"
refused 65 "=$dir"
refused 65 "us98=$tmp/line
break"
ok "unsupported component names and paths are refused"
echo "brew-migrate: all tests passed"
