#!/usr/bin/env fish
# Links this repo's files into place on this host. See `./link_dotfiles.fish --help` for the rule.

set --local repo_dir (path resolve (status dirname))
set --local functions_file $repo_dir/fish/config/functions/link_settings.fish

if not test -e $functions_file
    echo "Could not find $functions_file"
    exit 1
end
source $functions_file

argparse 'n/dry-run' 'only=' 'h/help' -- $argv
    or exit 1

if set -q _flag_help
    echo 'Usage: link_dotfiles.fish [-n|--dry-run] [--only dotfiles|home|root]'
    echo 'Runs link_settings for every app folder in this repo.'
    echo
    __link_settings_help
    exit 0
end

set --local kinds dotfiles home root
if set -q _flag_only
    if not contains -- $_flag_only $kinds
        echo "--only takes one of: $kinds" >&2
        exit 1
    end
    set kinds $_flag_only
end

echo "Host labels: "(string join ' ' -- (__link_settings_labels))
set -q _flag_dry_run; and echo "Dry run: nothing will change."

set --local result 0
for app_dir in $repo_dir/*/
    for kind in $kinds
        link_settings (if set -q _flag_dry_run; echo --dry-run; end) $kind (string trim --right --chars=/ -- $app_dir)
            or set result 1
    end
end
exit $result
