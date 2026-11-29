local warn = print
local UDim2 = {
    fromOffset = function(x, y) return {X = {Offset = x}, Y = {Offset = y}} end,
    fromScale = function(x, y) return {X = {Scale = x}, Y = {Scale = y}} end,
    new = function(xs, xo, ys, yo)
        return {X = {Scale = xs, Offset = xo}, Y = {Scale = ys, Offset = yo}}
    end,
}
local Vector2 = {new = function(x, y) return {X = x, Y = y} end}
local Enum = {
    TextXAlignment = {Left = "Left", Center = "Center"},
    TextYAlignment = {Top = "Top"},
}
local IsServer, IsClient, IsPlaytest = false, false, false

local report = {
    available = true,
    current = {display = "1.19.5-dev", git = "deadbeef1234567890000000000000000000000"},
    latest = {version = "v1.19.5", asset_size = 65536, published = "2026-11-29T10:00:00Z",
        commit = "ea1c668a480f9e507cfd5c5ef2f388e8c9d8a76a",
        notes = "Build from commit ea1c668a480f.\n\nWindows\nLinux\nMacOS"},
    staged = {ready = false},
}
local status = {status = "downloading", percent = 32, downloaded = 32768, total = 102400}
local calls, restartCalls = 0, 0
local shouldStart = true
local service = {
    IsUpdateAvailable = function() return report end,
    ApplyUpdate = function()
        calls += 1
        return shouldStart
    end,
    GetUpdateProgress = function() return status end,
    FinishUpdateRestart = function()
        restartCalls += 1
        return false
    end,
}
local callbacks = {}
local RunService = {
    Heartbeat = {
        Connect = function(_, fn)
            local connection = {connected = true}
            function connection:Disconnect() self.connected = false end
            table.insert(callbacks, {connection, fn})
            return connection
        end,
    },
}
local game = {
    GetService = function(_, name)
        if name == "UpdateService" then return service end
        if name == "RunService" then return RunService end
        error("Unexpected service: " .. name)
    end,
}
local state = {config = nil, progress = nil, controller = nil, frames = {}, labels = {}, scrolls = {}}
local UI = {
    tokens = {color = {panel = {}, subtext = {}, text = {}, accent = {}}},
    frame = function()
        local frame = {Visible = true, BackgroundTransparency = 0}
        table.insert(state.frames, frame)
        return frame
    end,
    label = function(_, title)
        local result = {Text = title}
        table.insert(state.labels, result)
        return result
    end,
    create = function(class, properties)
        if class == "ScrollingFrame" then table.insert(state.scrolls, properties) end
        return properties
    end,
    progressBar = function()
        local controller = {value = 0}
        function controller:SetValue(value) self.value = value end
        state.progress = controller
        return {}, controller
    end,
}
UI.prompt = function(config)
    state.config = config
    local controller = {open = true, busy = false}
    function controller:SetBusy(value) self.busy = value end
    function controller:Close(reason)
        if config.beforeClose and config.beforeClose(reason) == false then return false end
        self.open = false
        if config.onClose then config.onClose(reason, reason) end
        return true
    end
    function controller:Click(name)
        for _, button in config.buttons do
            if button.id == name then
                local result = button.callback(self)
                if result ~= false and button.close ~= false then
                    self:Close(name)
                end
                return
            end
        end
        error("No button " .. name)
    end
    config.build({}, controller)
    state.controller = controller
    return {BackgroundTransparency = 0}, {}, controller
end
local require = function(name)
    if name == "@internal/editor_ui" then return UI end
    error("Unexpected module " .. name)
end

local function launchUpdater()
--INSERT_UPDATER_SOURCE--
end

launchUpdater()
assert(state.controller.open)
assert(state.config.buttonLayout == "horizontal", "Update buttons should share a footer row")
assert(state.config.size.Y.Offset >= 620, "Update prompt must have room for its content")
assert(#state.scrolls == 1, "Release notes must be scrollable")
local foundReleaseCommit, foundInstalledCommit = false, false
for _, label in ipairs(state.labels) do
    foundReleaseCommit = foundReleaseCommit or label.Text == "ea1c668a480f9e50"
    foundInstalledCommit = foundInstalledCommit or label.Text == "deadbeef12345678"
end
assert(foundReleaseCommit and foundInstalledCommit, "Both commit revisions must be visible")
state.controller:Click("install")
assert(calls == 1, "ApplyUpdate must be called once")
assert(state.controller.open, "Install must not close the prompt")
assert(state.controller.busy, "Install should keep controls busy")
assert(state.config.beforeClose("close") == false, "Dialog must not close during install")
assert(state.progress, "Progress bar was not created")
for _, entry in callbacks do
    if entry[1].connected then entry[2]() end
end
assert(state.progress.value > 0, "Progress did not advance")
assert(state.controller.open)

status = {status = "failed", message = "could not reach the update server"}
for _, entry in callbacks do
    if entry[1].connected then entry[2]() end
end
assert(state.controller.open, "A failed download must keep the dialog")
assert(not state.controller.busy, "A failed download must enable retry")

state.controller:Click("install")
assert(calls == 2, "Retry must start a new update")
status = {status = "ready", percent = 100, downloaded = 102400, total = 102400}
for _, entry in callbacks do
    if entry[1].connected then entry[2]() end
end
assert(restartCalls == 1, "FinishUpdateRestart must wait for ready")
assert(state.controller.open, "Failed relaunch must leave the dialog open")
assert(not state.controller.busy, "Failed relaunch must re-enable controls")
print("UPDATE_DIALOG_LIFECYCLE_PASSED")
