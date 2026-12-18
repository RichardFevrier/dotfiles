if command -q fzf

    function __f_log_compute_time
        set --local log_file "$HOME/.local/state/f-rg-fd.log"
        mkdir -p (dirname $log_file)

        set --local root $PWD
        set --local tab (printf '\t')
        set --local rows ""

        set --local t0 (date +%s%N)
        fd --regex --absolute-path --color never -- . $root > /dev/null 2> /dev/null
        set --local t1 (date +%s%N)
        set --local fd_ms (math "(round(($t1 - $t0) / 1000000))")

        set --local t0 (date +%s%N)
        rg --no-binary -S --follow --no-heading --line-number --column --no-messages --color never --context=0 --max-columns=240 -- . $root > /dev/null 2> /dev/null
        set --local t1 (date +%s%N)
        set --local rg_ms (math "(round(($t1 - $t0) / 1000000))")

        set --local total (math "$fd_ms + $rg_ms")

        set rows "$total$tab$fd_ms$tab$rg_ms$tab""100$tab$root"

        set --local threshold 5
        set --local pending
        for child in (fd --max-depth 1 --type d --absolute-path --color never --regex -- . $root 2> /dev/null)
            set pending $pending (string replace --regex '/+$' '' -- $child)
        end
        while test (count $pending) -gt 0
            set --local next
            for d in $pending
                set --local t0 (date +%s%N)
                fd --regex --absolute-path --color never -- . $d > /dev/null 2> /dev/null
                set --local t1 (date +%s%N)
                set --local d_fd (math "(round(($t1 - $t0) / 1000000))")

                set --local t0 (date +%s%N)
                rg --no-binary -S --follow --no-heading --line-number --column --no-messages --color never --context=0 --max-columns=240 -- . $d > /dev/null 2> /dev/null
                set --local t1 (date +%s%N)
                set --local d_rg (math "(round(($t1 - $t0) / 1000000))")

                set --local d_total (math "$d_fd + $d_rg")

                set --local pct 0
                if test "$total" -gt 0
                    set pct (math "(round($d_total * 100 / $total))")
                end

                if test "$pct" -ge $threshold
                    if test -n "$rows"
                        set rows "$rows\n"
                    end
                    set rows "$rows$d_total$tab$d_fd$tab$d_rg$tab$pct$tab$d"

                    for child in (fd --max-depth 1 --type d --absolute-path --color never --regex -- . $d 2> /dev/null)
                        set next $next (string replace --regex '/+$' '' -- $child)
                    end
                end
            end
            set pending $next
        end

        echo "# "(date +%Y-%m-%dT%H:%M:%S)" root="$root >> $log_file
        echo -e "$rows" | sort -t"$tab" -k1,1nr >> $log_file
    end

    function __fzf_default_command

        set --local binary $argv[1]
        set --local query $argv[2]

        set --local fd_output "$(fd --follow --ignore-file ~/.ignore --absolute-path --color never --regex -- "$query")"
        if test $binary = false
            set fd_output "$(echo -e $fd_output | xargs -d "\n" file --mime-type | grep -E 'text|json' | sed 's/:\s*\S*$//g')"
        end

        set --local final_output $fd_output

        if test -n "$query"
            set --local rg_glob_option
            while read -l line
                if test -n "$line"
                    set rg_glob_option $rg_glob_option --glob !$line
                end
            end < ~/.ignore
            set --local rg_output "$(rg $rg_glob_option --no-binary -S --follow --no-heading --line-number --column --no-messages --color never --context=0 --max-columns=240 -- "$query")"
            set rg_output "$(echo $rg_output | sed /WARNING/d)"
            set rg_output "$(string replace --all '\n' '' $rg_output | string replace --all '\r' '')"

            if test -n "$rg_output"
                if test -n "$final_output"
                    set final_output $final_output\n
                end
                set final_output $final_output$rg_output
            end
        end

        if test -z "$final_output"
            echo "No results found."
            return
        end

        echo -e "$final_output" | sort --ignore-case --version-sort
    end

    function __fzf_previewers

        set --local infos (string match --regex --groups-only "(.+?):(\d+):(\d+):.+|(.+)" -- $argv)
        set --local path $infos[1]
        set --local ftype (file --brief --mime-type -- $path)

        switch $ftype
            case "*directory*"
                tree $path
            case "*image*"
                if type -q chafa
                    chafa -f sixel -s {$FZF_PREVIEW_COLUMNS}x{$FZF_PREVIEW_LINES} -- $path
                end
            case "*video*"
                if type -q ffmpegthumbnailer
                    set --local tmp (mktemp -t "fzf_previewer_videos.XXXXXX.png")
                    ffmpegthumbnailer -i $path -o $tmp -s 0 >/dev/null 2>&1
                    if type -q chafa
                        chafa -f sixel -s {$FZF_PREVIEW_COLUMNS}x{$FZF_PREVIEW_LINES} -- $tmp
                    end
                end
            case "*"
                if type -q bat
                    set --local line_number $infos[2]

                    if test -n "$line_number"
                        set --local start_line "0"
                        if test (math "$line_number - 20") -gt $start_line
                            set start_line (math "$line_number - 20")
                        end
                        set --local end_line (wc -l < $path)
                        if test (math "$line_number + 20") -lt $end_line
                            set end_line (math "$line_number + 20")
                        end

                        bat --style=numbers --color=always --highlight-line $line_number --line-range $start_line:$end_line -- $path # | sed "s/\($query\)/\x1b[31m\1\x1b[0m/g"
                    else
                        bat --style=numbers --color=always -- $path
                    end
                    return
                end
                cat $path
        end
    end

    function __fzf_proxy

        set --local args (string split "\n" $argv)
        set --local binary $args[1]
        set --local multi $args[2]

        fzf --bind "start:reload:__fzf_default_command $binary {q}" \
            --bind "change:reload:sleep 0.1; __fzf_default_command $binary {q}" \
            --layout=reverse \
            --preview "__fzf_previewers {}" \
            --preview-window=right:38% \
            --$multi \
            --disabled \
            --bind "shift-up:toggle+up,shift-down:toggle+down,ctrl-a:select-all,esc:deselect-all" \
            --bind "ctrl-c:execute-silent:echo {+} | wl-copy --trim-newline" \
            --bind "ctrl-v:transform-query:wl-paste"
    end

    function f
        argparse micro= yazi= log -- $argv
        # exit if argparse failed because it found an option it didn't recognize - it will print an error
        or return

        set --local binary true
        if set -ql _flag_micro
            set binary false
        end

        set --local multi multi
        if set -ql _flag_yazi
            set multi no-multi
        end

        if set -ql _flag_log
            __f_log_compute_time
        end

        set --local raw_infos "$(__fzf_proxy $binary -- $multi)"
        # echo -e $raw_infos
        # return

        set --local paths ""
        set --local micro_paths ""
        set --local ftypes ""

        echo "$raw_infos" | while read --local raw_info
            if test -z "$raw_info"
                break
            end

            set --local infos (string match --regex --groups-only "(.+?):(\d+):(\d+):.+|(.+)" -- $raw_info)
            set --local path $infos[1]
            set --local line_number $infos[2]
            set --local column_number $infos[3]
            set --local ftype (file --brief --mime-type -- $path)

            if string match --quiet "*$path*" -- $paths
                continue
            end

            if test -n "$paths"
                set paths "$paths\n"
            end
            set paths "$paths$path"

            if test -n "$micro_paths"
                set micro_paths "$micro_paths\n"
            end
            set micro_paths "$micro_paths$path"

            if test -n "$line_number"; and test -n "$column_number"
                set micro_paths "$micro_paths:$line_number:$column_number"
            end

            switch $ftype
                case "*text*"
                    set ftype "text"
                case "*json*"
                    set ftype "text"
            end

            if not string match --quiet "*$ftype*" -- $ftypes
                if test -n "$ftypes"
                    set ftypes $ftypes\n
                end
                set ftypes $ftypes$ftype
            end
        end

        if test -z "$paths"
            return
        end

        if set -ql _flag_micro
            echo -e "$micro_paths" > "$_flag_micro"
            return
        end

        if set -ql _flag_yazi
            echo -e "$paths"
            return
        end

        set --local number_of_types (echo -e "$ftypes" | wc -l)

        if test $number_of_types -eq 1; and test "$ftypes" = "text"
            if type -q micro
                micro (string split "\n" -- $micro_paths)
                return
            end
            nano (string split "\n" -- $paths)
            return
        end

        set --local number_of_paths (echo -e "$paths" | wc -l)

        if test $number_of_paths -eq 1; and test -t 1
            if type -q yazi
                y $paths
                return
            end

            if test -d "$paths"
                builtin cd $paths
                return
            end

            builtin cd (dirname $paths)
            return
        end

        echo -e "$paths"
    end

    fzf --fish | source
end
