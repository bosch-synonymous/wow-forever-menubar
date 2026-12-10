-- Original drag placement. Preview only during the gesture; commit once on a
-- valid drop. The actual widget and native action controls never move freely.
local Host, UI = Menubar, Menubar.UI
Host.CAPABILITIES.dragReorder = true
local function finite(value)
    return (type(issecretvalue) ~= "function" or not issecretvalue(value))
        and type(value) == "number" and value == value and math.abs(value) < math.huge
end
local function combat() return type(InCombatLockdown) == "function" and InCombatLockdown() == true end

function UI:DragModifierDown()
    if type(IsControlKeyDown) ~= "function" then return false end
    local ok, down = pcall(IsControlKeyDown)
    return ok and (type(issecretvalue) ~= "function" or not issecretvalue(down)) and down == true
end

local function cursor()
    if type(GetCursorPosition) ~= "function" then return end
    local ok, x, y = pcall(GetCursorPosition)
    local scale = UIParent:GetEffectiveScale()
    if not ok or not finite(x) or not finite(y) or not finite(scale) or scale <= 0 then return end
    x, y = x/scale, y/scale
    if finite(x) and finite(y) then return x, y end
end

local function rect(frame)
    if not frame or not frame:IsVisible() then return end
    local ok, x, y, width, height = pcall(frame.GetRect, frame)
    local scale, parent = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not ok or not finite(x) or not finite(y) or not finite(width) or not finite(height)
        or not finite(scale) or not finite(parent) or scale <= 0 or parent <= 0 or width <= 0 or height <= 0 then return end
    scale = scale/parent
    x, y, width, height = x*scale, y*scale, width*scale, height*scale
    if finite(x) and finite(y) and finite(width) and finite(height) then return {x=x,y=y,width=width,height=height} end
end

function UI:IsWidgetDragHeld(widget)
    return self.dragSession ~= nil and self.dragSession.widget == widget
end

local function current(session)
    local widget = session.widget
    return not combat() and Host.db == session.database and Host.characterKey == session.character
        and Host:GetProfile() == session.profile and Host:GetProfile().placement == session.placement
        and Host:IsCurrentWidget(widget) and not widget.failed and widget.frame:IsVisible()
        and widget.instance == session.instance and widget.settings == session.settings
        and widget.definition == session.definition and widget._menubarEpoch == session.epoch
        and widget.instance.bar == session.bar and widget.instance.alignment == session.alignment
        and widget.instance.order == session.order
end

function UI:WidgetDropTarget(widget)
    local x, y = cursor()
    if not x then return end
    local profile = Host:GetProfile()
    for _, name in ipairs({"top", "bottom"}) do
        local bar = Host.bars[name]
        local bounds = rect(bar)
        if bounds and x >= bounds.x and x <= bounds.x+bounds.width and y >= bounds.y and y <= bounds.y+bounds.height then
            local alignment, distance = nil, math.huge
            local visible = {}
            for _, instance in ipairs(Host:DisplayInstances(name)) do
                local runtime = Host.runtime[instance.id]
                local area = runtime and rect(runtime.frame)
                if area then
                    -- Include the source for choosing an alignment, but never
                    -- treat it as its own insertion neighbour.
                    local gap = math.max(area.x-x, x-area.x-area.width, 0)
                    if gap <= profile.spacing/2 and gap < distance then alignment, distance = instance.alignment, gap end
                    if runtime ~= widget then visible[#visible+1] = {instance=instance,area=area} end
                end
            end
            if not alignment then
                local fraction = (x-bounds.x)/bounds.width
                alignment = fraction < 1/3 and "left" or fraction > 2/3 and "right" or "center"
            end
            local candidates = {}
            for _, value in ipairs(visible) do if value.instance.alignment == alignment then candidates[#candidates+1] = value end end
            table.sort(candidates, function(a,b) return a.area.x < b.area.x end)
            local before, after
            for _, value in ipairs(candidates) do
                if x < value.area.x+value.area.width/2 then before=value; break end
                after=value
            end
            local siblings, index = {}, 1
            for _, instance in ipairs(Host:DisplayInstances(name, alignment)) do
                if instance ~= widget.instance then siblings[#siblings+1] = instance end
            end
            if before then
                for position, instance in ipairs(siblings) do if instance == before.instance then index=position; break end end
            elseif after then
                for position, instance in ipairs(siblings) do if instance == after.instance then index=position+1; break end end
            else index=#siblings+1 end
            local left = bounds.x+profile.padding+(Host:HasCoreMenu(name) and (24+profile.spacing) or 0)
            local right = bounds.x+bounds.width-profile.padding
            if bar.overflow:IsShown() then right=right-24-profile.spacing end
            local marker = before and before.area.x-profile.spacing/2
                or after and after.area.x+after.area.width+profile.spacing/2
                or alignment == "left" and left or alignment == "right" and right or bounds.x+bounds.width/2
            marker=math.max(left, math.min(right, marker))
            return {bar=name,alignment=alignment,index=index,x=marker,y=bounds.y+2,height=math.max(1,bounds.height-4)}
        end
    end
end

function UI:DragPreview()
    if self.dragPreview then return self.dragPreview end
    local frame = CreateFrame("Frame", "MenubarWidgetDragPreview", UIParent)
    self.dragPreview = frame
    frame:Hide(); frame:EnableMouse(false); frame:SetFrameStrata("TOOLTIP")
    frame:SetSize(1,1); frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0,0)
    frame.marker=frame:CreateTexture(nil,"OVERLAY")
    frame.caption=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    frame.caption:SetTextColor(1,1,1,1)
    frame.face=frame:CreateTexture(nil,"BACKGROUND")
    frame.face:SetColorTexture(0,0,0,.85)
    frame.face:SetPoint("TOPLEFT",frame.caption,"TOPLEFT",-5,3)
    frame.face:SetPoint("BOTTOMRIGHT",frame.caption,"BOTTOMRIGHT",5,-3)
    frame:SetScript("OnHide",function() self:CancelWidgetDrag() end)
    frame.update=function()
        local ok, reason=pcall(self.UpdateWidgetDrag,self)
        if not ok then self:CancelWidgetDrag(); Host.Print("Widget drag stopped: "..tostring(reason)) end
    end
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    frame:SetScript("OnEvent",function() self:CancelWidgetDrag() end)
    -- Use the client's ordinary Escape lifetime; never replace game bindings.
    if type(UISpecialFrames)=="table" then
        local found=false
        for _, name in ipairs(UISpecialFrames) do if name==frame:GetName() then found=true; break end end
        if not found then UISpecialFrames[#UISpecialFrames+1]=frame:GetName() end
    end
    return frame
end

function UI:CancelWidgetDrag()
    local session=self.dragSession
    self.dragSession=nil
    if self.dragPreview then self.dragPreview:SetScript("OnUpdate",nil); self.dragPreview:Hide() end
    if session and Host.GameMenu then Host.GameMenu:ReleaseWidgetClick(session.widget) end
end

function UI:CancelWidgetDragFor(widget)
    if self:IsWidgetDragHeld(widget) then self:CancelWidgetDrag() end
end

function UI:PressWidgetDrag(widget, source)
    self:CancelWidgetDrag()
    if combat() or not Host:IsCurrentWidget(widget) or widget.failed or not rect(widget.frame) then return end
    self:CloseBarMenu(); self:HideWidgetTooltip()
    local instance=widget.instance
    self.dragSession={widget=widget,source=source,database=Host.db,character=Host.characterKey,
        profile=Host:GetProfile(),placement=Host:GetProfile().placement,instance=instance,settings=widget.settings,
        definition=widget.definition,epoch=widget._menubarEpoch,bar=instance.bar,alignment=instance.alignment,order=instance.order}
    if Host.GameMenu and source ~= Host.GameMenu.nativeProxy then Host.GameMenu:ClearNativeClick() end
    local frame=self:DragPreview()
    frame.marker:Hide(); frame.caption:Hide(); frame.face:Hide()
    frame:SetScript("OnUpdate",frame.update); frame:Show()
end

function UI:UpdateWidgetDrag()
    local session=self.dragSession
    if not session then return end
    if not current(session) then self:CancelWidgetDrag(); return end
    if type(IsMouseButtonDown)=="function" then
        local ok, down=pcall(IsMouseButtonDown,"LeftButton")
        if ok and (type(issecretvalue)~="function" or not issecretvalue(down)) and down==false then self:CancelWidgetDrag(); return end
    end
    if not session.active then return end
    local target=self:WidgetDropTarget(session.widget)
    local frame=self.dragPreview
    local x,y=cursor()
    if not x then self:CancelWidgetDrag(); return end
    local title=session.definition and session.definition.name or session.instance.type
    local destination=target and ((target.alignment=="center" and "Centre" or target.alignment=="left" and "Left" or "Right")
        ..", "..target.bar.." bar") or "Drop outside to cancel"
    frame.caption:SetText(title.." - "..destination)
    local wide,tall=UIParent:GetWidth(),UIParent:GetHeight()
    if not finite(wide) or not finite(tall) then self:CancelWidgetDrag(); return end
    local width=math.max(1,math.min(math.ceil(frame.caption:GetUnboundedStringWidth()),wide-16))
    local captionX=math.max(8,math.min(wide-width-8,x+12))
    local captionY=y+16
    if captionY+18>tall-4 then captionY=y-30 end
    captionY=math.max(4,math.min(tall-22,captionY))
    frame.caption:SetSize(width,18)
    frame.caption:ClearAllPoints(); frame.caption:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",captionX,captionY)
    frame.marker:SetShown(target~=nil)
    if target then
        local ink=Host:GetProfile().textColor
        frame.marker:SetColorTexture(ink[1],ink[2],ink[3],1)
        frame.marker:SetSize(2,target.height)
        frame.marker:ClearAllPoints(); frame.marker:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",target.x,target.y)
    end
end

function UI:StartWidgetDrag(widget)
    local session=self.dragSession
    if not session or session.widget~=widget then return end
    if not current(session) or not self:DragModifierDown() then self:CancelWidgetDrag(); return end
    session.active=true
    local frame=self:DragPreview()
    frame.caption:Show(); frame.face:Show()
    frame:Show(); self:UpdateWidgetDrag()
end

function UI:FinishWidgetDrag(widget)
    local session=self.dragSession
    if not session or session.widget~=widget then return end
    local target=session.active and current(session) and self:WidgetDropTarget(widget)
    self:CancelWidgetDrag()
    if target then Host:MoveWidgetTo(session.instance,target.bar,target.alignment,target.index) end
    if self.window and self.window:IsVisible() then self:RenderSidebar() end
end

function UI:BindWidgetDragSource(frame, resolveWidget, protected)
    if not protected or not combat() then frame:RegisterForDrag("LeftButton") end
    frame:SetScript("OnMouseDown",function(_,button)
        local widget=resolveWidget()
        if not widget then return end
        if button~="LeftButton" then
            self:CancelWidgetDragFor(widget)
            return
        end
        local pressed=button=="LeftButton" and self:DragModifierDown()
        widget._menubarDragClick=pressed or nil
        if not pressed then return end
        if protected and not combat() then frame:SetAttribute("*type1",nil) end
        if combat() then Host.Print("Rearrange widgets after combat."); return end
        self:PressWidgetDrag(widget,frame)
    end)
    frame:SetScript("OnDragStart",function()
        local widget=resolveWidget()
        if widget then self:StartWidgetDrag(widget) end
    end)
    local function release(_,button)
        local session=self.dragSession
        if session and session.source==frame and (button==nil or button=="LeftButton") then self:FinishWidgetDrag(session.widget) end
    end
    frame:SetScript("OnDragStop",release)
    frame:SetScript("OnMouseUp",release)
end
