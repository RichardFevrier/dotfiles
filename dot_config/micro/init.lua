local fs = import("os")
local time = import("time")

local config = import("micro/config")
local filepath = import("filepath")
local stateDir = filepath.Join(config.ConfigDir, "buffers")

function preinit()
    local entries, err = fs.ReadDir(stateDir)
    if err ~= nil then
        if fs.IsNotExist(err) then return end
        error(err)
    end

    for _, entry in entries() do
        if not entry:IsDir() then
            local path = stateDir .. "/" .. entry:Name()
            local info, statErr = fs.Stat(path)
            if statErr ~= nil then error(statErr) end

            if time.Since(info:ModTime()) > 60 * 24 * time.Hour then
                local removeErr = fs.Remove(path)
                if removeErr ~= nil then error(removeErr) end
            end
        end
    end
end

local shell = import("micro/shell")
local config = import("micro/config")

function fzfcommand(bp, args)
    local tmp, err = shell.RunCommand("mktemp -t 'micro-fzf.XXXXXX'")
    if err == nil then
        local output, err = shell.RunInteractiveShell("fish -c 'f --micro="..tmp.."'", false, false)
        if err == nil then
            local output, err = shell.RunCommand("cat "..tmp)
            if err == nil then
                fzfOutput(output, {bp})
            end
        end
    end
    shell.RunCommand("rm -f "..tmp)
end

function fzfOutput(output, args)
    local bp = args[1]

    if output ~= "" then
        for file in output:gmatch("[^\r\n]+") do
            bp:NewTabCmd({file})
        end
    end
end

function init()
    config.MakeCommand("fzfcommand", fzfcommand, config.NoComplete)
end
