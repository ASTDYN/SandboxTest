#!/usr/bin/env bash
# Installs the pinned BMAD and Test Architect into this checkout. Nothing it installs is committed (.gitignore);
# only _bmad/custom/ overrides are. Claude Code runs it with --if-needed at session start.
#   bootstrap.sh              install (or reinstall) now
#   bootstrap.sh --if-needed  install only when missing or a different version; silent otherwise
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

# Pins live in toolchain.env with the other release lines, so the catalogue's fanout upgrades them too.
BMAD_VERSION=$(scripts/toolchain-check.sh --get BMAD)
# TEA is installed from its own repo; without a pin the installer picks whatever tag it resolves on the day.
TEA_TAG=$(scripts/toolchain-check.sh --get BMAD_TEA)
[[ -n $BMAD_VERSION && -n $TEA_TAG ]] || { echo "bootstrap: toolchain.env needs BMAD and BMAD_TEA lines" >&2; exit 1; }
stamp="_bmad/.installed"
want="bmad-method@$BMAD_VERSION tea@$TEA_TAG"

if [[ ${1:-} == --if-needed && -f $stamp && $(cat "$stamp") == "$want" ]]; then
  exit 0
fi

for tool in node npx python3 uv git; do
  command -v "$tool" >/dev/null || { echo "bootstrap: '$tool' is required" >&2; exit 1; }
done

# The sandbox runs the product's tests locally, so its Node must be the product's line.
scripts/toolchain-check.sh --sandbox

echo "bootstrap: installing $want (not committed; see .gitignore)"
rm -f "$stamp"
before=$(git status --porcelain --untracked-files=all)
npx --yes "bmad-method@${BMAD_VERSION}" install \
  --yes \
  --directory "$repo_root" \
  --modules bmm,tea \
  --tools claude-code \
  --pin "tea=${TEA_TAG}" \
  --user-name "$(git config user.name || echo Owner)" >/dev/null

# BMAD silently falls back to defaults when uv cannot resolve overrides; fail loudly instead.
uv run _bmad/scripts/resolve_customization.py --skill .claude/skills/bmad-prd \
  --project-root . --key workflow | grep -q 'docs/standards/planning.md' \
  || { echo "bootstrap: BMAD overrides in _bmad/custom/ are not being applied" >&2; exit 1; }

# Anything the installer wrote outside the ignored paths would end up committed by accident.
stray=$(comm -13 <(sort <<<"$before") <(git status --porcelain --untracked-files=all | sort))
[[ -z $stray ]] || printf 'bootstrap: installer also changed these; check before committing:\n%s\n' "$stray" >&2

mkdir -p _bmad && echo "$want" >"$stamp"
echo "bootstrap: done. If this ran at session start, restart the session so Claude Code loads the BMAD skills."
