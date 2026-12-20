# Links an app folder's files into place. The name of the folder a file sits in says where it goes and
# which hosts get it:
#
#   <app>/dotfiles/a/b  ->  ~/.a/b
#   <app>/home/a/b      ->  ~/a/b
#   <app>/root/a/b      ->  /a/b
#
# A link folder name can carry labels after dots (dotfiles.workstation, root.workstation.macos). Such a
# folder is linked only on a host that has every one of its labels. A host's labels are its OS (macos or
# linux) plus each word in $HOME/.config/dotfiles/labels.

function link_settings \
    --description "Symlink an app folder's link folders into place, per host labels"

    argparse 'n/dry-run' 'h/help' -- $argv
        or return

    if set -q _flag_help
        __link_settings_help
        return 0
    end

    if test (count $argv) -ne 2; or not contains -- $argv[1] dotfiles home root
        __link_settings_help
        return 1
    end

    set -l kind $argv[1]
    set -l app_dir (path resolve -- $argv[2])
    set -l repo_dir (path dirname -- $app_dir)
    set -l host_labels (__link_settings_labels)
    set -l dry_run (if set -q _flag_dry_run; echo --dry-run; end)
    set -l result 0

    for link_dir in $app_dir/$kind $app_dir/$kind.*
        test -d $link_dir; or continue

        set -l missing
        for label in (__link_settings_folder_labels $kind (path basename -- $link_dir))
            contains -- $label $host_labels; or set -a missing $label
        end
        set -q missing[1]; and continue

        echo "Linking $link_dir..."
        for source_file in (find $link_dir \( -type f -o -type l \) -not -name '.DS_Store' -print0 | string split0)
            set -l relative_path (string sub --start (math (string length -- $link_dir) + 2) -- $source_file)
            set -l destination
            switch $kind
                case dotfiles
                    set destination "$HOME/.$relative_path"
                case home
                    set destination "$HOME/$relative_path"
                case root
                    set destination "/$relative_path"
            end
            __link_settings_link_file $dry_run $kind $repo_dir $source_file $destination
                or set result 1
        end
    end

    return $result
end

function __link_settings_help
    printf '%s\n' \
        'Usage: link_settings [-n|--dry-run] dotfiles|home|root <app folder>' \
        '' \
        'Links <app folder>/<kind> and every <app folder>/<kind>.<labels> folder this host qualifies for:' \
        '' \
        '  dotfiles/a/b  ->  ~/.a/b' \
        '  home/a/b      ->  ~/a/b' \
        '  root/a/b      ->  /a/b' \
        '' \
        'A folder named <kind>.<label>[.<label>...] is linked only on a host that has every label.' \
        'Host labels: the OS (macos or linux), plus each word in $HOME/.config/dotfiles/labels.' \
        '' \
        'At a destination: a correct link is kept; a broken link, or one into this repo, is replaced;' \
        'a link elsewhere is reported; a file is moved aside to <file>.pre-dotfiles (under root: reported).' \
        'sudo is used only when a destination folder is not writable, and never with --dry-run.' \
        '' \
        'Options:' \
        '  -n, --dry-run  Print what would change; change nothing' \
        '  -h, --help     Print this help'
end

function __link_settings_os
    switch (uname -s)
        case Darwin
            echo macos
        case Linux
            echo linux
        case '*'
            uname -s | string lower
    end
end

function __link_settings_labels --description "Print the host's labels: its OS, then the words in the labels file"
    __link_settings_os
    set -l labels_file "$HOME/.config/dotfiles/labels"
    test -r $labels_file; or return 0
    string replace --regex '#.*' '' <$labels_file | string trim | string split --no-empty ' '
end

function __link_settings_folder_labels --description 'Print the labels in a link folder name'
    set -l kind $argv[1]
    set -l name $argv[2]
    test "$name" = "$kind"; and return 0
    string split --no-empty . -- (string sub --start (math (string length -- $kind) + 2) -- $name)
end

function __link_settings_link_file
    argparse --stop-nonopt 'dry-run' -- $argv
        or return
    set -l dry_run (if set -q _flag_dry_run; echo --dry-run; end)
    set -l kind $argv[1]
    set -l repo_dir $argv[2]
    set -l destination $argv[4]

    if not test -e $argv[3]
        echo "broken source, skipped: $argv[3]"
        return 1
    end
    set -l source_file (path resolve -- $argv[3])
    set -l parent (path dirname -- $destination)

    if test -L $destination
        set -l current (path resolve -- $destination)
        if test -e $destination
            if test "$current" = "$source_file"
                echo "$destination already links to $source_file"
                return 0
            end
            if not string match --quiet -- "$repo_dir/*" $current
                echo "links elsewhere: $destination -> $current (expected $source_file)"
                return 0
            end
        end
        # Broken, or a link into this repo at another path: ours to replace.
        __link_settings_run $dry_run $parent $destination "relink $destination (was $current)" rm $destination
            or return 1
    else if test -d $destination
        echo "$destination is a folder, left alone"
        return 0
    else if test -e $destination
        if test $kind = root
            echo "$destination file already exists"
            return 0
        end
        set -l backup "$destination.pre-dotfiles"
        if test -e $backup; or test -L $backup
            echo "$destination exists and so does $backup, left alone"
            return 0
        end
        __link_settings_run $dry_run $parent $destination "moved aside $destination -> $backup" mv $destination $backup
            or return 1
    end

    if not test -d $parent
        __link_settings_run $dry_run $parent $destination "mkdir -p $parent" mkdir -p $parent
            or return 1
    end
    __link_settings_run $dry_run $parent $destination "ln -s $source_file $destination" ln -s $source_file $destination
end

function __link_settings_run --description 'Run a command, with sudo only if the folder is not writable'
    argparse --stop-nonopt 'dry-run' -- $argv
        or return
    set -l check_dir $argv[1]
    set -l destination $argv[2]
    set -l message $argv[3]
    set -l command $argv[4..-1]

    while not test -e $check_dir
        set check_dir (path dirname -- $check_dir)
    end

    set -l prefix
    if not test -w $check_dir
        if set -q _flag_dry_run
            echo "$message [sudo]"
            return 0
        end
        if not __link_settings_sudo_available
            echo "skipped (needs sudo): $destination"
            return 1
        end
        set prefix $__link_settings_sudo_prefix
        set message "$message [sudo]"
    end

    echo $message
    set -q _flag_dry_run; and return 0
    if set -q prefix[1]
        $prefix $command
    else
        $command
    end
end

function __link_settings_sudo_available --description 'Decide once per run how to get root: none needed, sudo -n, sudo, or unavailable'
    if not set -q __link_settings_sudo_mode
        if test (id -u) -eq 0
            set -g __link_settings_sudo_mode root
            set -g __link_settings_sudo_prefix
        else if command sudo -n true 2>/dev/null
            set -g __link_settings_sudo_mode sudo-n
            set -g __link_settings_sudo_prefix sudo -n
        else if test -t 0
            set -g __link_settings_sudo_mode sudo
            set -g __link_settings_sudo_prefix sudo
        else
            set -g __link_settings_sudo_mode unavailable
            set -g __link_settings_sudo_prefix
        end
    end
    test $__link_settings_sudo_mode != unavailable
end
