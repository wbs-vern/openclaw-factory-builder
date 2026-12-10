#!/usr/bin/env bash
# new-factory — audit this host, then bootstrap a factory in tmux.
#
# Usage:
#   ./new-factory.sh [project-name]
#
# Environment:
#   FACTORY_BASE_DIR            where project checkouts live (default: ~/code/dev)
#   FACTORY_TEMPLATE_REPO       factory-builder git URL
#   FACTORY_GITHUB_VISIBILITY   private (default) or public
#   FACTORY_GIT_SSH_HOST        SSH host in the clone command (default: github.com-wbs)
#
set -Eeuo pipefail

script_dir="$(
  cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1
  pwd
)"
# shellcheck source=lib/host-env.sh
source "$script_dir/lib/host-env.sh"

BASE_DIR="${FACTORY_BASE_DIR:-$HOME/code/dev}"
TEMPLATE_REPO="${FACTORY_TEMPLATE_REPO:-https://github.com/rpgrimm/openclaw-factory-builder.git}"

run_audit() {
  FACTORY_AUDIT_REQUIRE_TMUX=1 \
    FACTORY_AUDIT_REQUIRE_VIM=1 \
    FACTORY_AUDIT_REQUIRE_PYTHON=1 \
    FACTORY_AUDIT_REQUIRE_GH=1 \
    bash "$script_dir/audit-factory-host.sh"
}

###############################################################################
# Update or add an exported shell variable in factory-env.sh
###############################################################################
set_env_var() {
  local file="$1"
  local key="$2"
  local value="$3"

  FILE="$file" KEY="$key" VALUE="$value" python3 <<'PY'
import os
import re
import shlex
from pathlib import Path

path = Path(os.environ["FILE"])
key = os.environ["KEY"]
value = os.environ["VALUE"]

quoted = shlex.quote(value)
text = path.read_text()
pattern = re.compile(
    rf"^\s*(?:export\s+)?{re.escape(key)}=.*$",
    re.MULTILINE,
)
replacement = f"export {key}={quoted}"

if pattern.search(text):
    text = pattern.sub(replacement, text)
else:
    if text and not text.endswith("\n"):
        text += "\n"
    text += replacement + "\n"

path.write_text(text)
PY
}

# owner/repo, https URL, or git@github.com:owner/repo.git -> owner/repo
normalize_factory_github() {
  local value="$1"

  value="${value%/}"
  value="${value%.git}"

  case "$value" in
  https://github.com/*) value="${value#https://github.com/}" ;;
  http://github.com/*) value="${value#http://github.com/}" ;;
  github.com/*) value="${value#github.com/}" ;;
  git@*:*)
    value="${value#*@}"
    value="${value#*:}"
    ;;
  ssh://git@*/*)
    value="${value#ssh://git@*/}"
    ;;
  esac

  if [[ ! "$value" =~ ^[^/[:space:]]+/[^/[:space:]]+$ ]]; then
    echo "ERROR: Invalid GitHub repository: $1" >&2
    exit 2
  fi

  printf '%s\n' "$value"
}

print_clone_instructions() {
  local repo="$1"
  local ssh_host="${FACTORY_GIT_SSH_HOST:-github.com-wbs}"

  echo
  echo "------------------------------------------------------------"
  echo "GitHub repository"
  echo "------------------------------------------------------------"
  echo "  https://github.com/${repo}"
  echo
  echo "Clone:"
  echo "  git clone git@${ssh_host}:${repo}.git"
  echo "------------------------------------------------------------"
  echo
}

# Create owner/<project> with a README containing the idea.
# Sets github_repo. Reuses an existing repository without changing it.
create_product_github() {
  local project="$1"
  local idea="$2"
  local visibility="${FACTORY_GITHUB_VISIBILITY:-private}"
  local login id email repo work desc_file
  local -a visibility_flag

  case "$visibility" in
  private) visibility_flag=(--private) ;;
  public) visibility_flag=(--public) ;;
  *)
    echo "ERROR: FACTORY_GITHUB_VISIBILITY must be private or public." >&2
    exit 2
    ;;
  esac

  if ! command -v gh >/dev/null 2>&1; then
    echo "ERROR: gh is required to create the GitHub repository." >&2
    exit 1
  fi

  if ! login="$(gh api user --jq .login 2>/dev/null)"; then
    echo "ERROR: gh cannot use the OpenClaw GitHub connection." >&2
    echo "Reconnect it in OpenClaw Settings, GitHub, For the system." >&2
    exit 1
  fi
  id="$(gh api user --jq .id)"
  if [[ -z "$login" || "$login" == "null" || -z "$id" || "$id" == "null" ]]; then
    echo "ERROR: Could not resolve the OpenClaw GitHub account." >&2
    exit 1
  fi
  echo "GitHub account: $login"

  repo="${login}/${project}"
  github_repo="$repo"

  if gh repo view "$repo" --json nameWithOwner >/dev/null 2>&1; then
    echo "GitHub repository already exists: $repo"
    echo "Leaving it unchanged."
    return 0
  fi

  echo "Creating ${visibility} GitHub repository: $repo"

  work="$(mktemp -d)"
  desc_file="$work/description.txt"
  email="${id}+${login}@users.noreply.github.com"

  (
    trap 'rm -rf "$work"' EXIT
    PROJECT="$project" IDEA="$idea" README_PATH="$work/README.md" DESC_PATH="$desc_file" python3 <<'PY'
import os
from pathlib import Path

project = os.environ["PROJECT"].strip()
idea = os.environ["IDEA"].strip()
Path(os.environ["README_PATH"]).write_text(
    f"# {project}\n\n"
    "Placeholder. The foreman replaces this with a README written from the product idea.\n",
    encoding="utf-8",
)

line = next((part.strip() for part in idea.splitlines() if part.strip()), project)
line = " ".join(line.split())
if len(line) > 350:
    line = line[:347].rstrip() + "..."
Path(os.environ["DESC_PATH"]).write_text(line + "\n", encoding="utf-8")
PY

    git -C "$work" init -b main
    git -C "$work" add README.md
    git -C "$work" -c user.name="$login" -c user.email="$email" commit -m "Add placeholder README"

    GH_PROMPT_DISABLED=1 GIT_TERMINAL_PROMPT=0 \
      gh repo create "$project" \
      "${visibility_flag[@]}" \
      --source="$work" \
      --remote=origin \
      --push \
      --description "$(tr -d '\n' <"$desc_file")"
  )
}

idea_vim_header='# Factory idea. What the product is. Not a task. The foreman writes the README from this. Describe below.'
step_vim_header='# First step. One task for the foreman. Not the README. Leave the rest empty to skip. Describe below.'

write_labeled_vim_file() {
  local file="$1"
  local header="$2"
  local body="${3-}"

  {
    printf '%s\n\n' "$header"
    if [[ -n "$body" ]]; then
      printf '%s\n' "$body"
    fi
  } >"$file"
}

# Drop the label line (and the blank line under it) so it is not stored.
read_labeled_vim_file() {
  local file="$1"
  local header="$2"
  local first=""

  IFS= read -r first <"$file" || true
  if [[ "$first" == "$header" ]]; then
    tail -n +2 "$file" | awk 'NR == 1 && NF == 0 { next } { print }'
  else
    cat "$file"
  fi
}

edit_labeled_vim() {
  local file="$1"
  local header="$2"
  local body="${3-}"

  write_labeled_vim_file "$file" "$header" "$body"
  # Callers capture this function with $(...). That pipe is not a terminal,
  # and Vim exits with "Output is not to a terminal". Attach Vim to the
  # controlling terminal. The idea text stays on stdout for the caller.
  if ! : </dev/tty >/dev/tty 2>/dev/tty; then
    echo "ERROR: Vim needs a terminal. Run new-factory from a normal shell, not a pipe." >&2
    return 1
  fi
  vim +3 "$file" </dev/tty >/dev/tty 2>/dev/tty
  read_labeled_vim_file "$file" "$header"
}

###############################################################################
# This part runs INSIDE tmux
###############################################################################
if [[ "${1:-}" == "--inside" ]]; then
  project="$2"
  dest="${BASE_DIR}/openclaw-factory-builder-${project}"

  echo
  echo "Factory project: $project"
  echo "Directory:       $dest"
  echo

  run_audit

  mkdir -p "$BASE_DIR"

  if [[ ! -d "$dest/.git" ]]; then
    echo "Cloning factory builder..."
    git clone "$TEMPLATE_REPO" "$dest"
  else
    echo "Factory builder tree already exists."
  fi

  cd "$dest"

  if [[ ! -f factory-env.sh ]]; then
    cat > factory-env.sh <<'EOF'
#!/usr/bin/env bash

export FACTORY_PROJECT=""
export FACTORY_GITHUB=""
export FACTORY_IDEA=""
export FACTORY_FIRST_STEP=""
EOF
    chmod +x factory-env.sh
  fi

  set -a
  # shellcheck disable=SC1091
  source ./factory-env.sh
  set +a

  existing_idea="${FACTORY_IDEA:-}"

  if [[ -n "$existing_idea" ]]; then
    echo
    echo "Existing factory idea:"
    echo "------------------------------------------------------------"
    printf '%s\n' "$existing_idea"
    echo "------------------------------------------------------------"

    read -r -p "Reuse existing idea? [Y/n]: " reuse_idea

    case "$reuse_idea" in
      "" | [Yy] | [Yy][Ee][Ss])
        idea="$existing_idea"
        echo "Reusing existing factory idea."
        ;;
      [Nn] | [Nn][Oo])
        idea_file="$(mktemp)"
        echo
        echo "Opening Vim to edit the factory idea..."
        echo "Save and quit with :wq"
        echo
        idea="$(edit_labeled_vim "$idea_file" "$idea_vim_header" "$existing_idea")"
        rm -f "$idea_file"
        ;;
      *)
        echo "Unrecognized response; reusing existing factory idea."
        idea="$existing_idea"
        ;;
    esac
  else
    idea_file="$(mktemp)"
    echo
    echo "Opening Vim for the factory idea..."
    echo "What the product is. Not a task. The foreman writes the README from this."
    echo "Save and quit with :wq"
    echo
    idea="$(edit_labeled_vim "$idea_file" "$idea_vim_header")"
    rm -f "$idea_file"
  fi

  existing_step="${FACTORY_FIRST_STEP:-}"

  if [[ -n "${existing_step//[[:space:]]/}" ]]; then
    echo
    echo "Existing first step:"
    echo "------------------------------------------------------------"
    printf '%s\n' "$existing_step"
    echo "------------------------------------------------------------"

    read -r -p "Reuse existing first step? [Y/n]: " reuse_step

    case "$reuse_step" in
      "" | [Yy] | [Yy][Ee][Ss])
        first_step="$existing_step"
        echo "Reusing existing first step."
        ;;
      [Nn] | [Nn][Oo])
        step_file="$(mktemp)"
        echo
        echo "Opening Vim to edit the first step..."
        echo "One task for the foreman. Leave empty to skip. Save and quit with :wq"
        echo
        first_step="$(edit_labeled_vim "$step_file" "$step_vim_header" "$existing_step")"
        rm -f "$step_file"
        ;;
      *)
        echo "Unrecognized response; reusing existing first step."
        first_step="$existing_step"
        ;;
    esac
  else
    step_file="$(mktemp)"
    echo
    echo "Opening Vim for the first step..."
    echo "One task for the foreman. Not the README. Leave empty to skip."
    echo "Save and quit with :wq"
    echo
    first_step="$(edit_labeled_vim "$step_file" "$step_vim_header")"
    rm -f "$step_file"
  fi

  if [[ -z "${first_step//[[:space:]]/}" ]]; then
    first_step=""
  fi

  existing_github="${FACTORY_GITHUB:-}"
  github_repo=""

  echo
  if [[ -n "$existing_github" ]]; then
    github_repo="$(normalize_factory_github "$existing_github")"
    echo "Using existing GitHub repository: $github_repo"
  else
    create_product_github "$project" "$idea"
    github_repo="${github_repo:?GitHub repository was not created}"
  fi
  print_clone_instructions "$github_repo"

  set_env_var factory-env.sh FACTORY_PROJECT "$project"
  set_env_var factory-env.sh FACTORY_GITHUB "$github_repo"
  set_env_var factory-env.sh FACTORY_IDEA "$idea"
  set_env_var factory-env.sh FACTORY_FIRST_STEP "$first_step"

  echo
  echo "------------------------------------------------------------"
  echo "Factory environment"
  echo "------------------------------------------------------------"
  grep -E '^export FACTORY_(PROJECT|GITHUB)=' factory-env.sh || true
  echo "FACTORY_IDEA is set (not printed; it can be long)."
  if [[ -n "$first_step" ]]; then
    echo "FACTORY_FIRST_STEP is set (not printed)."
  else
    echo "FACTORY_FIRST_STEP is empty."
  fi
  echo "The foreman writes the README from the idea after setup."
  echo "------------------------------------------------------------"
  echo

  read -r -p "Press Enter to run ./run-factory-setup.sh ..."

  set -a
  # shellcheck disable=SC1091
  source ./factory-env.sh
  set +a
  # Setup scripts come from this factory-builder checkout, not the
  # template clone, so the OpenClaw GitHub connection is the one used.
  bash "$script_dir/run-factory-setup.sh"

  echo
  echo "Factory setup finished."
  echo
  echo "Leaving you in:"
  echo "  $dest"
  echo

  exec "${SHELL:-/bin/bash}"
fi

###############################################################################
# OUTER invocation
###############################################################################

# The session this script opens must not be nested. --inside is the child
# that already runs inside that session, and it returns before this point.
if [[ -n "${TMUX:-}" ]]; then
  echo "Already inside tmux." >&2
  echo "Detach this session first (Ctrl-b d), then run new-factory from a normal shell." >&2
  exit 1
fi

run_audit

project="${1:-}"

if [[ -z "$project" ]]; then
  read -r -p "Project name: " project
fi

# "Mention Scout" / "mention_scout" -> mention-scout
project="$(
  printf '%s' "$project" |
    tr '[:upper:]' '[:lower:]' |
    sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
)"

if [[ -z "$project" ]]; then
  echo "Invalid project name." >&2
  exit 1
fi

session="factory-builder-${project}"
mkdir -p "$BASE_DIR"

if tmux has-session -t "$session" 2>/dev/null; then
  if tmux list-panes -t "$session" -F '#{pane_dead}' | grep -qx 1; then
    echo "Replacing dead tmux session: $session"
    tmux kill-session -t "$session"
  else
    echo "Attaching to existing tmux session: $session"
    exec tmux attach-session -t "$session"
  fi
fi

echo
echo "Starting tmux session:"
echo "  $session"
echo

tmux new-session \
  -d \
  -s "$session" \
  -c "$BASE_DIR" \
  "$0" --inside "$project"

tmux set-option -t "$session" remain-on-exit on

exec tmux attach-session -t "$session"
