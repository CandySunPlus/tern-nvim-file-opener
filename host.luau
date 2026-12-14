local supported = tern.runtime.os == "macos" or tern.runtime.os == "linux"

tern.block.define("remote-open", {
    init = function(cx, args, saved)
        local state = { result = "nvim-open:pending" }
        if saved or not supported or #args ~= 4 or #args[1] ~= 32
            or not args[1]:match("^[a-f0-9]+$") or args[2]:sub(1, 1) ~= "/"
            or args[2]:find("[%c]") or not args[3]:match("^%d+$") or not args[4]:match("^%d+$") then
            state.result = "nvim-open:error"
            return state
        end
        tern.process.run({"/bin/sh", tern.plugin.dir .. "/open.sh", "reuse", args[1], args[2], args[3], args[4]},
            {timeout_ms = 5000}, function(result)
                if result.status == 0 and result.stdout:match("^%s*TERN_NVIM_OPENED%s*$") then
                    state.result = "nvim-open:ok"
                else
                    state.result = "nvim-open:error"
                end
                cx:render()
            end)
        return state
    end,
    title = function(state) return state.result end,
    view = function(state) return {main = tern.ui.text(state.result)} end,
    save = function() return true end,
})
