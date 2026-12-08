#!/usr/bin/env bash
# Publishes a release of <commit> once a push of it to origin/main has landed.
# Git has no post-push hook, so scripts/git-hooks/pre-push starts this before
# the push, and it waits in the background for origin/main to reach <commit>.
# Releases run one at a time, in a worktree of their own, so you can keep
# working in your checkout meanwhile.
# Usage: scripts/release-after-push.sh <commit>
set -euo pipefail

readonly SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
readonly STATE_DIR="$HOME/Library/Caches/se.berlind.PRApprover"
readonly WORKTREE="$STATE_DIR/release-worktree"
readonly LOCK_FILE="$STATE_DIR/release.lock"
readonly LOG_DIR="$HOME/Library/Logs/PR Approver"
readonly LOG_FILE="$LOG_DIR/release.log"
readonly PUSH_TIMEOUT_SECONDS=600
readonly POLL_INTERVAL_SECONDS=5

cd "$(dirname "$SELF")/.."

log() {
  echo "$(date '+%F %T') $*"
}

notify() {
  osascript -e "display notification \"$1\" with title \"PR Approver release\"" || true
}

detach() {
  local commit="$1"
  mkdir -p "$STATE_DIR" "$LOG_DIR"
  nohup "$SELF" --wait "$commit" >>"$LOG_FILE" 2>&1 </dev/null &
}

# git push updates refs/remotes/origin/main only when the push succeeds.
wait_for_push() {
  local commit="$1"
  local waited=0
  log "waiting for $commit to reach origin/main"
  until [[ $(git rev-parse --quiet --verify refs/remotes/origin/main) == "$commit" ]]; do
    if ((waited >= PUSH_TIMEOUT_SECONDS)); then
      log "the push of $commit did not land on origin/main, so there is no release"
      exit 0
    fi
    sleep "$POLL_INTERVAL_SECONDS"
    waited=$((waited + POLL_INTERVAL_SECONDS))
  done
}

check_out_in_worktree() {
  local commit="$1"
  if [[ -d $WORKTREE ]]; then
    git -C "$WORKTREE" checkout --quiet --detach "$commit"
  else
    git worktree prune
    git worktree add --quiet --detach "$WORKTREE" "$commit"
  fi
}

release() {
  local commit="$1"
  git fetch --quiet origin main
  if [[ $(git rev-parse origin/main) != "$commit" ]]; then
    log "origin/main has moved past $commit; the newer push releases instead"
    return
  fi
  check_out_in_worktree "$commit"
  log "releasing $commit"
  if "$WORKTREE/scripts/release.sh"; then
    log "released $commit"
    notify "Ny version publicerad"
  else
    log "the release of $commit failed"
    notify "Releasen misslyckades, se $LOG_FILE"
    return 1
  fi
}

case "${1:?Usage: scripts/release-after-push.sh <commit>}" in
  --wait)
    wait_for_push "$2"
    exec /usr/bin/lockf -k "$LOCK_FILE" "$SELF" --release "$2"
    ;;
  --release)
    release "$2"
    ;;
  *)
    detach "$1"
    ;;
esac
