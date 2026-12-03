#!/usr/bin/env bash
# Resolve, create and audit the app worktrees.
#
# A branch is found by name, never by directory name. App worktrees live in
# /proyectos/zapar/worktrees/app/<slug> by default; ZAPAR_WORKTREES_ROOT overrides
# the root for tests or a disposable checkout.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
DEFAULT_BASE="main"
WT_ROOT="${ZAPAR_WORKTREES_ROOT:-/proyectos/zapar/worktrees/app}"
ARCHIVE_BRANCHES=("dev-web" "patches" "feat/google-sso-app-android")

usage() {
  cat <<'EOF'
Usage: scripts/worktree.sh <command> [args]

Commands:
  list [--json]             Worktrees with branch, path, HEAD and state.
  path <branch>             Print the worktree path; exit 1 when the branch has none.
  ensure <branch> [base]    Create the worktree for an existing branch (never creates branches).
  remove <branch> [--force] Remove the worktree that owns the branch.
  doctor                    Audit duplicates, interrupted rebase/merge and archive branches.
  env [branch|dir]          Print the worktree path (default: the main checkout).
EOF
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

slug() {
  printf '%s' "${1//\//-}"
}

git_root() {
  git -C "$ROOT" "$@"
}

WT_PATHS=()
WT_HEADS=()
WT_BRANCHES=()

load_worktrees() {
  WT_PATHS=()
  WT_HEADS=()
  WT_BRANCHES=()

  local path="" head="" branch="" line
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
      "worktree "*) path="${line#worktree }" ;;
      "HEAD "*) head="${line#HEAD }" ;;
      "branch "*) branch="${line#branch }"; branch="${branch#refs/heads/}" ;;
      "detached") branch="" ;;
      "")
        if [[ -n "$path" ]]; then
          WT_PATHS+=("$path")
          WT_HEADS+=("$head")
          WT_BRANCHES+=("$branch")
          path=""
          head=""
          branch=""
        fi
        ;;
    esac
  done < <(git_root worktree list --porcelain)

  if [[ -n "$path" ]]; then
    WT_PATHS+=("$path")
    WT_HEADS+=("$head")
    WT_BRANCHES+=("$branch")
  fi
}

find_worktree_path() {
  local branch="$1" index
  for ((index = 0; index < ${#WT_BRANCHES[@]}; index++)); do
    if [[ "${WT_BRANCHES[$index]}" == "$branch" ]]; then
      printf '%s' "${WT_PATHS[$index]}"
      return 0
    fi
  done
  return 1
}

branch_exists() {
  git_root show-ref --verify --quiet "refs/heads/$1"
}

worktree_git_dir() {
  git -C "$1" rev-parse --absolute-git-dir 2>/dev/null || true
}

worktree_dirty() {
  [[ -n "$(git -C "$1" status --porcelain --untracked-files=no 2>/dev/null || true)" ]]
}

rebase_in_progress() {
  local dir
  dir="$(worktree_git_dir "$1")"
  [[ -n "$dir" && ( -d "$dir/rebase-merge" || -d "$dir/rebase-apply" ) ]]
}

merge_in_progress() {
  local dir
  dir="$(worktree_git_dir "$1")"
  [[ -n "$dir" && -f "$dir/MERGE_HEAD" ]]
}

state_of() {
  local state="clean"
  worktree_dirty "$1" && state="dirty"
  rebase_in_progress "$1" && state="$state+rebase"
  merge_in_progress "$1" && state="$state+merge"
  printf '%s' "$state"
}

json_escape() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  printf '%s' "$value"
}

json_bool() {
  if "$@"; then printf 'true'; else printf 'false'; fi
}

is_archive_branch() {
  local branch="$1" archive
  for archive in "${ARCHIVE_BRANCHES[@]}"; do
    [[ "$branch" == "$archive" ]] && return 0
  done
  [[ "$branch" == archive/* ]]
}

archive_ref() {
  local name="$1"
  if git_root show-ref --verify --quiet "refs/heads/$name"; then
    printf 'refs/heads/%s' "$name"
  elif git_root show-ref --verify --quiet "refs/remotes/origin/$name"; then
    printf 'refs/remotes/origin/%s' "$name"
  else
    return 1
  fi
}

first_index_of() {
  local branch="$1" index
  for ((index = 0; index < ${#WT_BRANCHES[@]}; index++)); do
    if [[ "${WT_BRANCHES[$index]}" == "$branch" ]]; then
      printf '%s' "$index"
      return 0
    fi
  done
  printf '0'
}

cmd_list() {
  local as_json=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --json) as_json=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) die "unknown argument: $1" ;;
    esac
  done

  load_worktrees
  local index separator=""

  if [[ "$as_json" -eq 1 ]]; then
    printf '{"mainWorktree":"%s","worktrees":[' "$(json_escape "${WT_PATHS[0]:-}")"
    for ((index = 0; index < ${#WT_PATHS[@]}; index++)); do
      printf '%s{"branch":"%s","path":"%s","head":"%s","state":"%s"}' \
        "$separator" \
        "$(json_escape "${WT_BRANCHES[$index]}")" \
        "$(json_escape "${WT_PATHS[$index]}")" \
        "${WT_HEADS[$index]}" \
        "$(state_of "${WT_PATHS[$index]}")"
      separator=","
    done
    printf ']}\n'
    return 0
  fi

  printf '%-34s %-52s %-11s %s\n' BRANCH PATH HEAD STATE
  for ((index = 0; index < ${#WT_PATHS[@]}; index++)); do
    printf '%-34s %-52s %-11s %s\n' \
      "${WT_BRANCHES[$index]:-(detached)}" \
      "${WT_PATHS[$index]}" \
      "${WT_HEADS[$index]:0:9}" \
      "$(state_of "${WT_PATHS[$index]}")"
  done
}

cmd_path() {
  local branch="${1:-}"
  [[ -n "$branch" ]] || die "path needs a branch name"
  [[ $# -eq 1 ]] || die "path takes exactly one branch name"

  load_worktrees
  local path
  if path="$(find_worktree_path "$branch")"; then
    printf '%s\n' "$path"
    return 0
  fi

  die "no worktree for $branch; run scripts/worktree.sh ensure $branch"
}

cmd_ensure() {
  local branch="${1:-}" base="${2:-$DEFAULT_BASE}"
  [[ -n "$branch" ]] || die "ensure needs a branch name"
  [[ $# -le 2 ]] || die "ensure takes a branch and an optional base (default: $DEFAULT_BASE)"

  branch_exists "$base" || die "base branch $base does not exist"
  branch_exists "$branch" \
    || die "branch $branch does not exist; create it from $base first: git -C $ROOT switch -c $branch $base"

  if is_archive_branch "$base"; then
    die "refusing to use archived branch $base as a base"
  fi

  load_worktrees
  local path
  if path="$(find_worktree_path "$branch")"; then
    printf '%s\n' "$path"
    return 0
  fi

  local destination="$WT_ROOT/$(slug "$branch")"
  [[ ! -e "$destination" ]] || die "$destination already exists but is not a worktree for $branch"

  mkdir -p "$WT_ROOT"
  git_root worktree add "$destination" "$branch" >/dev/null
  printf '%s\n' "$destination"
}

cmd_remove() {
  local branch="${1:-}" force=0
  [[ -n "$branch" ]] || die "remove needs a branch name"
  shift

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --force) force=1; shift ;;
      *) die "unknown argument: $1" ;;
    esac
  done

  load_worktrees
  local path
  if ! path="$(find_worktree_path "$branch")"; then
    die "no worktree for $branch"
  fi

  if [[ "$path" == "${WT_PATHS[0]}" ]]; then
    die "refusing to remove the main worktree ($path)"
  fi

  local args=(worktree remove "$path")
  [[ "$force" -eq 1 ]] && args+=(--force)
  git_root "${args[@]}" >/dev/null
  printf 'removed %s (%s)\n' "$branch" "$path"
}

cmd_env() {
  local target="${1:-}"
  load_worktrees

  if [[ -z "$target" ]]; then
    printf '%s\n' "${WT_PATHS[0]}"
    return 0
  fi

  if [[ -d "$target" ]]; then
    printf '%s\n' "$(cd "$target" && pwd)"
    return 0
  fi

  local path
  if path="$(find_worktree_path "$target")"; then
    printf '%s\n' "$path"
    return 0
  fi

  die "no worktree for $target"
}

FAILURES=0
WARNINGS=0

finding() {
  local severity="$1" branch="$2" message="$3"
  printf '%s %s: %s\n' "$severity" "$branch" "$message"
  if [[ "$severity" == "FAIL" ]]; then
    FAILURES=$((FAILURES + 1))
  else
    WARNINGS=$((WARNINGS + 1))
  fi
}

archive_refs() {
  local ref
  {
    for ref in "${ARCHIVE_BRANCHES[@]}"; do
      git_root show-ref --verify --quiet "refs/heads/$ref" && printf '%s\n' "$ref"
      git_root show-ref --verify --quiet "refs/remotes/origin/$ref" && printf '%s\n' "$ref"
    done
    git_root for-each-ref --format='%(refname:short)' 'refs/heads/archive/*' 'refs/remotes/origin/archive/*' \
      | sed 's#^origin/##'
  } | sort -u
}

cmd_doctor() {
  load_worktrees
  FAILURES=0
  WARNINGS=0

  local index other count
  for ((index = 0; index < ${#WT_BRANCHES[@]}; index++)); do
    [[ -n "${WT_BRANCHES[$index]}" ]] || continue

    count=0
    for ((other = 0; other < ${#WT_BRANCHES[@]}; other++)); do
      [[ "${WT_BRANCHES[$other]}" == "${WT_BRANCHES[$index]}" ]] && count=$((count + 1))
    done

    if [[ "$count" -gt 1 && "$index" -eq "$(first_index_of "${WT_BRANCHES[$index]}")" ]]; then
      finding FAIL "${WT_BRANCHES[$index]}" "branch is checked out in $count worktrees"
    fi
  done

  for ((index = 0; index < ${#WT_PATHS[@]}; index++)); do
    local path="${WT_PATHS[$index]}"
    local label="${WT_BRANCHES[$index]:-(detached)}"

    if rebase_in_progress "$path"; then
      finding FAIL "$label" "rebase in progress in $path; run git -C $path rebase --abort"
    fi

    if merge_in_progress "$path"; then
      finding FAIL "$label" "merge in progress in $path; run git -C $path merge --abort"
    fi

    worktree_dirty "$path" && finding WARN "$label" "uncommitted changes in $path"

    if is_archive_branch "$label"; then
      finding FAIL "$label" "archived branch must not be checked out in $path"
    fi
  done

  local archive branch
  while IFS= read -r archive; do
    [[ -n "$archive" ]] || continue
    for ((index = 0; index < ${#WT_BRANCHES[@]}; index++)); do
      branch="${WT_BRANCHES[$index]}"
      [[ -n "$branch" && "$branch" != "$archive" ]] || continue
      is_archive_branch "$branch" && continue

      if git_root merge-base --is-ancestor "$(archive_ref "$archive")" "refs/heads/$branch" >/dev/null 2>&1; then
        finding FAIL "$branch" "is based on archived branch $archive"
      fi
    done
  done < <(archive_refs)

  printf '\n%s: %d worktrees, %d failures, %d warnings.\n' \
    "$(if [[ "$FAILURES" -eq 0 ]]; then printf OK; else printf FAIL; fi)" \
    "${#WT_PATHS[@]}" "$FAILURES" "$WARNINGS"

  [[ "$FAILURES" -eq 0 ]]
}

COMMAND="${1:-}"
[[ $# -gt 0 ]] && shift

case "$COMMAND" in
  list) cmd_list "$@" ;;
  path) cmd_path "$@" ;;
  ensure) cmd_ensure "$@" ;;
  remove) cmd_remove "$@" ;;
  doctor) cmd_doctor "$@" ;;
  env) cmd_env "$@" ;;
  -h|--help|help) usage ;;
  "") usage >&2; exit 1 ;;
  *) usage >&2; exit 1 ;;
esac
