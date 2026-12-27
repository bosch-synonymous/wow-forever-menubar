-- Actual official declarations through native Settings and its pooled controls.
local root = REPO_ROOT or "."
local Stub = dofile(root .. "/tests/wow_stub.lua")
Stub.Install(); MenubarDB = nil
local function loadAddon(folder, name)
    for line in io.lines(root .. "/src/" .. folder .. "/" .. name .. ".toc") do
        local file = line:match("^%s*(%S+%.lua)%s*$")
        if file then dofile(root .. "/src/" .. folder .. "/" .. file) end
    end
end
loadAddon("menubar-core", "Menubar")
loadAddon("menubar-profession", "Menubar_Profession")
loadAddon("menubar-xp", "Menubar_XP")
loadAddon("menubar-reputation", "Menubar_Reputation")
Menubar:Start()
Stub.EnableAllWidgets(Menubar)
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function control(caption)
    for _, value in ipairs(Menubar.UI.window.controls) do
        if value.caption == caption then return value end
    end
    error("missing control: " .. caption)
end
local function choose(caption, label)
    control(caption):OpenMenu()
    Stub.MenuItem(Stub.menus[#Stub.menus], label).callback()
end
local function enabled(value)
    local width, style = control("Gauge width"), control("Gauge style")
    equal(width.edit:IsEnabled(), value); equal(width.up:IsEnabled(), value); equal(width.down:IsEnabled(), value)
    equal(style:IsEnabled(), value)
end
local widgets = {}
for _, widget in pairs(Menubar.runtime) do widgets[widget.instance.type] = widget end
for _, provider in ipairs({
    { id = "profession", display = "Profession display", gauge = "Gauge", text = "Icon and text" },
    { id = "xp", display = "Presentation", gauge = "Fillable gauge", text = "Text" },
    { id = "reputation", display = "Reputation display", gauge = "Gauge", text = "Text" },
}) do
    local widget = assert(widgets[provider.id])
    Menubar.UI:OpenWidget(widget.id)
    enabled(widget.settings.presentation == "gauge")
    choose(provider.display, provider.gauge); enabled(true)
    local width = control("Gauge width")
    width.edit:SetText("237"); width.edit:GetScript("OnEnterPressed")(width.edit)
    choose("Gauge style", "Square")
    equal(widget.settings.gaugeWidth, 237); equal(widget.settings.gaugeStyle, "square")

    -- Even a menu callback retained before an external mode change cannot write.
    control("Gauge style"):OpenMenu()
    local stale = Stub.MenuItem(Stub.menus[#Stub.menus], "Warcraft").callback
    local oldWidth = control("Gauge width")
    widget.settings.presentation = "text"
    stale(); equal(widget.settings.gaugeStyle, "square")
    oldWidth.up:GetScript("OnClick")(oldWidth.up); equal(widget.settings.gaugeWidth, 237)
    Menubar.UI:Redraw(); enabled(false)

    -- Disabled input cannot change saved values, even if native handlers are invoked directly.
    width = control("Gauge width")
    width.edit:SetText("300"); width.edit:GetScript("OnEnterPressed")(width.edit)
    width.up:GetScript("OnClick")(width.up); width.down:GetScript("OnClick")(width.down)
    equal(widget.settings.gaugeWidth, 237)
    choose(provider.display, provider.gauge); enabled(true)
    equal(control("Gauge width").edit:GetText(), "237")
    equal(control("Gauge style"):GetText(), "Square")
    choose(provider.display, provider.text); enabled(false)
    equal(widget.settings.gaugeWidth, 237); equal(widget.settings.gaugeStyle, "square")
    assert(control(provider.display):IsEnabled())
    print("PASS " .. provider.id .. " gauge controls follow presentation, reject stale writes and preserve choices")
end

-- A dropdown returned from the disabled pool must regain input on an unrelated row.
Menubar.UI:OpenWidget(widgets.profession.id)
assert(control("Watched profession"):IsEnabled()); enabled(false)
local frames = #Stub.frames
for _ = 1, 10 do
    choose("Profession display", "Gauge"); enabled(true)
    choose("Profession display", "Icon and text"); enabled(false)
end
equal(#Stub.frames, frames)
print("PASS pooled gauge controls restore enabled state without allocating more frames")
