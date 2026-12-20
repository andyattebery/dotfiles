#!/bin/sh
# SessionStart hook, configured in settings.json: keeps ~/.claude/settings.json linked to this repo.
#
# Claude Code can replace a symlinked settings.json with a regular file when it saves a setting
# (anthropics/claude-code#117152). Re-running link_dotfiles.fish would then delete the newer copy, so
# this copies Claude Code's version into the repo and restores the link instead. It overwrites the repo
# copy only when git holds that copy unchanged (tracked and identical to HEAD); otherwise it changes
# nothing and says so.

set -u

link="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
repo_file="$(cd "$(dirname "$(realpath "$0")")/.." && pwd -P)/settings.json"
repo_dir="$(dirname "$repo_file")"

[ -f "$repo_file" ] || exit 0 # not deployed from this repo
[ -L "$link" ] && exit 0      # link intact
[ -f "$link" ] || exit 0      # no settings file at all: leave it to link_dotfiles.fish

relink() {
    ln -s "$repo_file" "$link.relink.$$" && mv -f "$link.relink.$$" "$link"
}

message() {
    printf '{"systemMessage": "%s"}\n' "$1"
}

if cmp -s "$link" "$repo_file"; then
    relink || message "settings.json: failed to re-link $link to $repo_file."
    exit 0
fi

if git -C "$repo_dir" ls-files --error-unmatch -- "$repo_file" >/dev/null 2>&1 &&
    git -C "$repo_dir" diff --quiet HEAD -- "$repo_file" 2>/dev/null; then
    if cp "$link" "$repo_file" && relink; then
        message "settings.json: Claude Code had replaced the dotfiles link with a regular file. Copied its version into the repo and restored the link. Review: git -C $repo_dir diff -- settings.json"
    else
        message "settings.json: failed to copy $link into the repo or to re-link it. Check both files."
    fi
    exit 0
fi

message "settings.json: Claude Code replaced the dotfiles link, and the repo copy has uncommitted or untracked changes, so nothing was merged. Reconcile $link with $repo_file by hand, then re-link."
