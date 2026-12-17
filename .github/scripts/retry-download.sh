#!/bin/sh
# Runs one download for a workflow, at most three times (devops/ci-speed Plan C; the maintainer's "1. yes", 17 Dec 2026).
#
#   sh retry-download.sh <what it fetches> <command> [arguments...]
#
# FOR DOWNLOADS ONLY, NEVER FOR A TEST: what runs here is repeated, and a repeated test hides a flaky one. The command is
# repeated only when the last lines of its output name a download failure, seen when an Ubuntu server is out of step with
# the others or Docker Hub turns the runner away. Any other failure is red at once. Each repeat puts a warning on the run
# with the line that caused it, so no repeat is quiet. The exit code is the command's own.
# A new apt command usually reaches another server, so `apt-get update` and the install belong in one command here.
#
# POSIX sh: it also runs inside a bare ubuntu container. Tested by tests/unit/retry-download.tests.ps1.
set -u

if [ "$#" -lt 2 ]; then
  echo "usage: retry-download.sh <what it fetches> <command> [arguments...]" >&2
  exit 2
fi
what=$1
shift

outage='Failed to fetch|Unable to fetch some archives|Some index files failed to download|Mirror sync in progress'
outage="$outage|Temporary failure resolving|Could not resolve host|Connection timed out|Connection reset by peer"
outage="$outage|TLS handshake timeout|i/o timeout|429 Too Many Requests|toomanyrequests"
outage="$outage|500 Internal Server Error|502 Bad Gateway|503 Service Unavailable|504 Gateway Time-?out"
outage="$outage|authentication required - incorrect username or password"

log=$(mktemp) || exit 2
trap 'rm -f "$log" "$log.code"' EXIT

try=1
while :; do
  { "$@" 2>&1; echo "$?" > "$log.code"; } | tee "$log"
  code=$(cat "$log.code")
  [ "$code" -eq 0 ] && exit 0

  # apt names the address only in its "E:" line, below a vaguer one, so that line is quoted first when there is one.
  reasons=$(tail -n 60 "$log" | grep -a -E "$outage" | tr -d '\r')
  reason=$(printf '%s\n' "$reasons" | grep -E -m 1 'E: ' || printf '%s\n' "$reasons" | head -n 1)
  reason=$(printf '%s\n' "$reason" | cut -c 1-400 | sed 's/%/%25/g')
  if [ -z "$reason" ]; then
    echo "Fetching $what failed with exit code $code. Its output names no known download failure, so it is not tried again."
    exit "$code"
  fi
  case $try in
    1) wait=60 ;;
    2) wait=120 ;;
    *)
      echo "::error title=Download failed::Fetching $what failed 3 times. The last reason: $reason"
      exit "$code"
      ;;
  esac
  echo "::warning title=Download retried::Try $try of 3 to fetch $what failed. The next try starts in $wait s. The reason: $reason"
  sleep "$wait"
  try=$((try + 1))
done
