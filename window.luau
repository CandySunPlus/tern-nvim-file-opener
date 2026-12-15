-- The local editor uses macOS utilities. Remote files use the Host's Unix tools.
local os_name = tern.runtime.os
if os_name ~= "macos" and os_name ~= "windows" then return end

local remote_token_command = {"/usr/bin/uuidgen"}
if os_name == "windows" then
    remote_token_command = {"powershell.exe", "-NoLogo", "-NoProfile", "-NonInteractive",
        "-Command", "[Guid]::NewGuid().ToString('N')"}
end

local function find_nvim()
    local function exists(path)
        return path and path:sub(1, 1) == "/" and not path:find("[%c]")
            and tern.fs.exists(path)
    end
    local override = tern.getenv("TERN_NVIM")
    if override and override ~= "" then
        if exists(override) then return override end
        return nil
    end
    for dir in (tern.getenv("PATH") or ""):gmatch("[^:]+") do
        local candidate = dir .. "/nvim"
        if exists(candidate) then return candidate end
    end
    local home = tern.getenv("HOME")
    local candidates = { "/opt/homebrew/bin/nvim", "/usr/local/bin/nvim", "/usr/bin/nvim" }
    if home and home:sub(1, 1) == "/" then
        table.insert(candidates, home .. "/.local/bin/nvim")
        table.insert(candidates, home .. "/.local/share/bob/nvim-bin/nvim")
    end
    for _, candidate in candidates do
        if exists(candidate) then return candidate end
    end
    return nil
end

local nvim = if os_name == "macos" then find_nvim() else nil
local nontext = {}
for ext in ("pdf png jpg jpeg gif webp avif heic svgz ico tiff bmp mp4 mov mkv webm avi mp3 wav flac m4a aac zip gz xz bz2 tar rar 7z dmg pkg exe dylib so db sqlite sqlite3 doc docx xls xlsx ppt pptx pages numbers key otf ttf woff woff2 bin"):gmatch("%S+") do
    nontext[ext] = true
end

local function shquote(value)
    return "'" .. value:gsub("'", "'\\''") .. "'"
end

local editors = {}
local function pane_tab(cx, id)
    if not id then return nil end
    for _, pane in cx.session:panes() do
        if pane.pane == id then return pane.tab end
    end
    return nil
end

local function clean_dir(dir)
    if dir then
        tern.process.run({"/bin/rmdir", dir}, { timeout_ms = 1000 }, function() end)
    end
end

local open_buffer = [[(function(a)
    local b = vim.fn.bufadd(a[1])
    vim.bo[b].buflisted = true
    vim.cmd("hide buffer " .. b)
    if a[2] > 0 then vim.fn.cursor(a[2], a[3]) end
    return "TERN_NVIM_OPENED"
end)(_A)]]

local function vimquote(value)
    return "'" .. value:gsub("'", "''") .. "'"
end

local function pump(cx, editor)
    if editor.busy or not editor.pane or #editor.queue == 0 then return end
    if pane_tab(cx, editor.pane) ~= editor.tab then return end
    local item = table.remove(editor.queue, 1)
    local expr = ("luaeval(%s,[%s,%d,%d])"):format(
        vimquote(open_buffer:gsub("\n", " ")), vimquote(item.path),
        math.max(0, item.line or 0), math.max(1, item.col or 1))
    local retries = 0
    editor.busy = true
    local send
    send = function(now)
        if not now or editors[editor.tab] ~= editor then return end
        if pane_tab(now, editor.pane) ~= editor.tab then
            editor.busy = false
            return
        end
        tern.process.run({nvim, "--server", editor.socket, "--remote-expr", expr}, { timeout_ms = 2500 }, function(result, fresh)
            if not fresh or editors[editor.tab] ~= editor then return end
            if not editor.started and retries < 15 and not result.timed_out
                and result.stderr:find("E247", 1, true) then
                retries += 1
                tern.timer(150, send)
                return
            end
            editor.busy = false
            if result.status == 0 and result.stdout:match("^%s*TERN_NVIM_OPENED%s*$") then
                editor.started = true
                if pane_tab(fresh, fresh.session:focused()) == editor.tab
                    and pane_tab(fresh, editor.pane) == editor.tab then
                    fresh.layout:focus(editor.pane)
                end
            else
                fresh:toast("error", "Neovim did not confirm the open", "Check the editor pane and try again.")
            end
            pump(fresh, editor)
        end)
    end
    send(cx)
end

tern.on("pane_closed", function(ev, _cx)
    for tab, editor in editors do
        if editor.pane == ev.pane then
            editors[tab] = nil
            tern.timer(500, function() clean_dir(editor.dir) end)
            return
        end
    end
end)

local remote_kind = "nvim-file-opener.remote-open"
local remotes = {}
local function has_remote_helper(cx)
    for _, kind in cx.session:block_types() do
        if kind.kind == remote_kind then return true end
    end
    return false
end

local function remote_launch_args(editor, item)
    return {editor.token, item.path, tostring(item.line or 0), tostring(item.col or 1)}
end

local function pump_remote(cx, editor)
    if editor.worker or not editor.pane or #editor.queue == 0 then return end
    if pane_tab(cx, editor.pane) ~= editor.tab then return end
    local item = table.remove(editor.queue, 1)
    local worker = cx.layout:split(editor.pane, "right", {
        block = remote_kind, args = remote_launch_args(editor, item)
    }, {focus = false})
    if not worker then
        cx:toast("error", "Neovim could not open the file", "Check the plugin on the remote Host.")
        return
    end
    editor.worker = worker
    cx.layout:park(worker)
    local deadline = tern.now() + 6500
    local function check(fresh)
        if not fresh then return end
        local pane = fresh.session:pane(worker)
        local title = pane and pane.title or ""
        if title == "nvim-open:ok" or title == "nvim-open:error" or not pane or tern.now() >= deadline then
            if pane then fresh.layout:close(worker) end
            editor.worker = nil
            if remotes[editor.tab] ~= editor then return end
            if title == "nvim-open:ok" and pane_tab(fresh, fresh.session:focused()) == editor.tab
                and pane_tab(fresh, editor.pane) == editor.tab then
                fresh.layout:focus(editor.pane)
            elseif title ~= "nvim-open:ok" then
                fresh:toast("error", "Remote Neovim did not confirm the open", "Check that the editor and the Host are still running.")
            end
            pump_remote(fresh, editor)
        else
            tern.timer(100, check)
        end
    end
    tern.timer(100, check)
end

local function open_remote(cx, tab, target, item, finish)
    local editor = remotes[tab]
    if editor and editor.pane and pane_tab(cx, editor.pane) ~= tab then
        remotes[tab] = nil
        editor = nil
    end
    if editor then
        table.insert(editor.queue, item)
        finish(cx)
        pump_remote(cx, editor)
        return
    end

    editor = { tab = tab, queue = {} }
    remotes[tab] = editor
    local function on_token(result, fresh)
        if not fresh or remotes[tab] ~= editor then return end
        local token = result.stdout:gsub("[%s-]", ""):lower()
        if pane_tab(fresh, target) ~= tab then
            remotes[tab] = nil
            finish(fresh)
            return
        end
        if result.status ~= 0 or #token ~= 32 or not token:match("^[a-f0-9]+$") then
            remotes[tab] = nil
            finish(fresh)
            fresh:toast("error", "Neovim was not opened", "Could not create its remote socket ID.")
            return
        end
        editor.token = token
        -- TERN_EXE is the remote daemon's CLI, not a path from the desktop.
        local launcher = [=[d=$("${TERN_EXE:-tern}" plugin dir) || exit; exec /bin/sh "$d/nvim-file-opener/open.sh" start "$@"]=]
        local cmd = "/bin/sh -c " .. shquote(launcher) .. " nvim-file-opener"
        for _, arg in remote_launch_args(editor, item) do cmd ..= " " .. shquote(arg) end
        local cwd = item.path:match("^(.*)/[^/]+$")
        editor.pane = fresh.layout:split(target, "right", {
            cwd = (cwd and cwd ~= "") and cwd or "/", command = cmd,
        })
        finish(fresh)
        if not editor.pane then
            remotes[tab] = nil
            fresh:toast("error", "Remote Neovim was not opened", "Could not create a split on the file Host.")
            return
        end
        pump_remote(fresh, editor)
    end
    local started = pcall(tern.process.run, remote_token_command, {timeout_ms = 5000}, on_token)
    if not started then
        remotes[tab] = nil
        finish(cx)
        cx:toast("error", "Neovim was not opened", "Could not start the remote socket ID generator.")
    end
end

local function open_from_menu(cx, request, path)
    local target = request.pane
    local tab = request.tab
    local function finish(fresh)
        if fresh and fresh.session:pane(target) then fresh.layout:close(target) end
    end
    local function fail(detail)
        cx:toast("error", "Neovim was not opened", detail)
        finish(cx)
    end
    local host = cx.hosts:current()
    local is_remote = host.kind == "remote"
    if not tab or pane_tab(cx, cx.session:focused()) ~= tab then return end
    if path:sub(1, 1) ~= "/" or path:find("[%c]") then
        return fail("Choose a file on a supported macOS or Linux host.")
    end
    local ext = path:match("%.([^./]+)$")
    if ext and nontext[ext:lower()] then return fail("Choose a text file.") end
    if is_remote then
        if host.state ~= "connected" or not has_remote_helper(cx) then
            return fail("Check the plugin on the remote Host.")
        end
    elseif not nvim then
        return fail("Neovim is not installed or the local host is not supported.")
    end
    local item = { path = path }
    if is_remote then return open_remote(cx, tab, target, item, finish) end

    local editor = editors[tab]
    if editor and editor.pane and pane_tab(cx, editor.pane) ~= tab then
        editors[tab] = nil
        editor = nil
    end
    if editor then
        table.insert(editor.queue, item)
        finish(cx)
        pump(cx, editor)
        return
    end

    editor = { tab = tab, queue = {}, busy = false, started = false }
    editors[tab] = editor
    tern.process.run({"/usr/bin/mktemp", "-d", "/tmp/tern-nvrpc.XXXXXXXX"}, { timeout_ms = 2000 }, function(result, fresh)
        local dir = result.stdout:match("^(/tmp/tern%-nvrpc%.[A-Za-z0-9]+)%s*$")
        if not fresh or editors[tab] ~= editor or pane_tab(fresh, target) ~= tab then
            if dir then clean_dir(dir) end
            if editors[tab] == editor then editors[tab] = nil end
            finish(fresh)
            return
        end
        if result.status ~= 0 or not dir then
            editors[tab] = nil
            finish(fresh)
            fresh:toast("error", "Neovim was not opened", "Could not create its local socket.")
            return
        end
        editor.dir = dir
        editor.socket = dir .. "/n"
        local cmd = "exec " .. shquote(nvim) .. " --listen " .. shquote(editor.socket)
        if item.line and item.line >= 1 then
            cmd = cmd .. " " .. shquote(("+call cursor(%d,%d)"):format(item.line, math.max(1, item.col or 1)))
        end
        cmd = cmd .. " -- " .. shquote(item.path)
        local cwd = item.path:match("^(.*)/[^/]+$")
        local pane = fresh.layout:split(target, "right", {
            cwd = (cwd and cwd ~= "") and cwd or "/",
            command = cmd,
        })
        finish(fresh)
        if not pane then
            editors[tab] = nil
            clean_dir(dir)
            fresh:toast("error", "Neovim was not opened", "Could not create a split.")
            return
        end
        editor.pane = pane
        pump(fresh, editor)
    end)
end

-- The native Open with menu creates the host block. Only handle newly created
-- request panes, never file opens, restored panes, or terminal title changes.
local menu_kind = "nvim-file-opener.menu-open"
local requests = {}
tern.on("pane_created", function(ev, cx)
    local pane = cx.session:pane(ev.pane)
    if not pane or pane.block ~= menu_kind then return end
    requests[ev.pane] = true
    local deadline = tern.now() + 3000
    local function inspect(fresh)
        if not fresh or not requests[ev.pane] then return end
        local request = fresh.session:pane(ev.pane)
        if not request or request.block ~= menu_kind then
            requests[ev.pane] = nil
            return
        end
        local text = fresh.session:read(ev.pane)
        if type(text) == "table" and text.kind == "plugin" and text.title == "nvim-menu:ready" then
            requests[ev.pane] = nil
            return open_from_menu(fresh, request, text.text)
        end
        if tern.now() < deadline then
            tern.timer(50, inspect)
        else
            requests[ev.pane] = nil
        end
    end
    tern.timer(30, inspect)
end)

tern.on("pane_closed", function(ev) requests[ev.pane] = nil end)
