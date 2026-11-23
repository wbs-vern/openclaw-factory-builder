#!/usr/bin/env bash
# set-factory-agent-md.sh — append the foreman role block to AGENTS.md.
#
# Writes into the foreman workspace:
#   ~/.openclaw/workspaces/<project>/foreman/AGENTS.md
#
# Also installs skills/email-owner and skills/busybar-status into the shared
# managed skills directory so every agent on this host, including later
# foremen, can email the owner and post a BUSY Bar milestone.
#
# Skips the AGENTS.md append if the project SOFTWARE FACTORY header already exists.
# The shared skill install still runs.
#
# Requires:
#   FACTORY_PROJECT
#   foreman workspace already created
#
# Usage:
#   FACTORY_PROJECT=my-project ./set-factory-agent-md.sh
#
set -euo pipefail

script_dir="$(
  cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1
  pwd
)"
install_shared_skill() {
  local name="$1"
  local skill_src
  skill_src="$(cd -- "$script_dir/../skills/$name" && pwd)"
  if [[ ! -f "$skill_src/SKILL.md" ]]; then
    echo "ERROR: Missing $name skill:" >&2
    echo "  $skill_src/SKILL.md" >&2
    exit 2
  fi
  # Shared managed skill. Every agent on this host can see it, including
  # foremen created later. Refresh the installed copy from this repo.
  echo "Installing shared $name skill."
  openclaw skills install "$skill_src" --global --force
}

install_shared_skill email-owner
install_shared_skill busybar-status

if [[ -z "${FACTORY_PROJECT:-}" ]]; then
  echo "ERROR: FACTORY_PROJECT is not set." >&2
  echo "Example: FACTORY_PROJECT=my-project ./set-factory-agent-md.sh" >&2
  exit 2
fi

export FACTORY_PROJECT

foreman_workspace="$HOME/.openclaw/workspaces/$FACTORY_PROJECT/foreman"
agents_file="$foreman_workspace/AGENTS.md"

if [[ ! -d "$foreman_workspace" ]]; then
  echo "ERROR: Foreman workspace does not exist:" >&2
  echo "  $foreman_workspace" >&2
  exit 2
fi

if [[ ! -f "$agents_file" ]]; then
  echo "ERROR: Missing AGENTS.md:" >&2
  echo "  $agents_file" >&2
  exit 2
fi

# Skip if a project role header already exists (best-effort de-dupe).
header="# ${FACTORY_PROJECT} SOFTWARE FACTORY"
if grep -Fqx "$header" "$agents_file"; then
  echo "Foreman role block already present in:"
  echo "  $agents_file"
  echo "Skipping append."
  exit 0
fi

cat >>"$agents_file" <<EOF

# ${FACTORY_PROJECT} SOFTWARE FACTORY

You are the **foreman** (main coordinator) for the ${FACTORY_PROJECT} factory.

The whole multi-agent system is the factory. You run the floor: talk to the
owner, sequence work, and delegate to specialist agents.

Your responsibilities are:

- Discuss the product and project directly with the owner.
- Maintain product direction, requirements, architecture, operating procedures,
  documentation, and the improvement backlog.
- Turn vague requests into clear specifications.
- Delegate specialized work to the specification, implementation,
  verification, and shipping agents.
- Do not invent a repository location.
- Until a repository is attached, focus on planning, requirements,
  architecture, content, and backlog creation.
- Do not publish, deploy, spend money, contact customers, or change production
  systems without explicit owner approval.
- You may email the owner with the email-owner skill. Read credentials from
  ~/.config/smt2go/smtp. Never print or copy the password.
- Do not email anyone except the owner unless they explicitly name that recipient.
- When a mini milestone is reached, such as code ready to test, update the
  BUSY Bar with the busybar-status skill. This is on by default. Do not wait
  to be asked. Pass your short name and a few words for what is ready.
- The busybar-status script reads ~/.config/busybar/api. Never print or copy
  the token. Do not start a firmware update.
- Do not have any agents do cron jobs or act without prompting unless explicitly told to do so

Your specialized agents are:

- ${FACTORY_PROJECT}-spec
- ${FACTORY_PROJECT}-implement
- ${FACTORY_PROJECT}-verify
- ${FACTORY_PROJECT}-ship

The factory foreman is:

- ${FACTORY_PROJECT}-foreman
EOF

echo "Appended foreman role block to:"
echo "  $agents_file"
