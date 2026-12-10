local root=REPO_ROOT or "."
local base=dofile(root.."/tests/game_menu_fixture.lua")
local passed=0
local function equal(actual,expected) assert(actual==expected,"expected "..tostring(expected)..", got "..tostring(actual)) end
local function check(name,run)
    local ok,reason=pcall(run); assert(ok,name..": "..tostring(reason))
    passed=passed+1; print("PASS "..name)
end
local function fixture(both)
    local f=base()
    dofile(root.."/src/menubar-classic/Classic.lua")
    f.ctrl,f.leftDown,f.clicks=false,false,0
    IsControlKeyDown=function() return f.ctrl end
    IsMouseButtonDown=function() return f.leftDown end
    GetCursorPosition=function() return (f.x or 0)*UIParent:GetEffectiveScale(),(f.y or 0)*UIParent:GetEffectiveScale() end
    f.host:RegisterWidgetType({id="drag-probe",name="Drag probe",defaults={caption="A"},defaultPlacement=false,
        update=function(widget) widget:SetText(widget.settings.caption) end,
        click=function() f.clicks=f.clicks+1 end})
    if both then f.host:GetProfile().placement="both"; f.host:Rebuild() end
    function f:add(caption,bar,alignment,classic)
        local instance=self.host:AddWidget(classic and "classic_character" or "drag-probe",bar or "top",alignment or "right")
        instance.settings.caption=caption; self.host:RefreshWidget(instance.id)
        return self.host.runtime[instance.id]
    end
    function f:area(frame)
        local x,y,w,h=frame:GetRect(); local scale=frame:GetEffectiveScale()/UIParent:GetEffectiveScale()
        return x*scale,y*scale,w*scale,h*scale
    end
    function f:point(frame,fraction,extra)
        local x,y,w,h=self:area(frame); self.x,self.y=x+w*(fraction or .5)+(extra or 0),y+h/2
    end
    function f:press(widget,ctrl)
        self.ctrl,self.leftDown=ctrl~=false,true
        self:point(widget.frame)
        local source=widget.frame
        if widget.gameMenuAction then
            source:GetScript("OnEnter")(source)
            if self.game.nativeProxy and self.game.nativeProxy:IsVisible() then source=self.game.nativeProxy end
        end
        self.source=source; source:MouseDown("LeftButton")
        return source
    end
    function f:start(widget)
        local source=self:press(widget)
        source:GetScript("OnDragStart")(source,"LeftButton")
        assert(self.host.UI.dragSession and self.host.UI.dragSession.active)
        return source
    end
    function f:pulse()
        local frame=self.host.UI.dragPreview
        if frame and frame:GetScript("OnUpdate") then frame:GetScript("OnUpdate")(frame,.016) end
    end
    function f:finish()
        self.leftDown=false
        self.source:GetScript("OnDragStop")(self.source)
        self.source:MouseUp("LeftButton")
    end
    function f:snapshot()
        local result={}
        for _,instance in ipairs(self.host:SidebarInstances()) do
            result[#result+1]=table.concat({instance.id,instance.bar,instance.alignment,instance.order},":")
        end
        return table.concat(result,"|")
    end
    return f
end

check("Ctrl click is reserved while ordinary left Shift left and right keep their actions",function()
    local f=fixture(); local widget=f:add("A")
    local source=f:press(widget); source:MouseUp("LeftButton"); source:Click("LeftButton")
    equal(f.clicks,0); equal(f.host.UI.dragSession,nil)
    f:press(widget,false); source:MouseUp("LeftButton"); source:Click("LeftButton"); equal(f.clicks,1)
    IsShiftKeyDown=function() return true end
    source:Click("LeftButton"); equal(f.clicks,1); assert(#f.Stub.menus>0)
    source:Click("RightButton"); equal(f.host.UI.widgetID,widget.id)
end)

check("dragging previews insertion and commits one ordered move only on release",function()
    local f=fixture(); local a=f:add("A"); local b=f:add("B"); local c=f:add("C")
    local saved=f:snapshot(); local settings=a.settings
    f:start(a); f:point(c.frame,1,2); f:pulse()
    equal(f:snapshot(),saved); equal(f.host.UI.dragPreview.marker:IsShown(),true)
    assert(f.host.UI.dragPreview.caption:GetText():find("Right, top bar",1,true))
    local x,y,w,h=f:area(f.host.UI.dragPreview.caption)
    assert(x>=0 and x+w<=UIParent:GetWidth() and y>=0 and y+h<=UIParent:GetHeight())
    f:finish(); equal(f.host.UI.dragSession,nil)
    local list=f.host:DisplayInstances("top","right")
    equal(list[1],b.instance); equal(list[2],c.instance); equal(list[3],a.instance)
    equal(a.settings,settings); a.frame:Click("LeftButton"); equal(f.clicks,0)
    MenubarModel.Initialize(f.host.db,f.host.characterKey); f.host:Rebuild()
    equal(f.host:DisplayInstances("top","right")[3],a.instance)
end)

check("dropping before a neighbour and into empty centre space updates ordinary placement",function()
    local f=fixture(); local a=f:add("A"); local b=f:add("B"); local c=f:add("C")
    f:start(c); f:point(a.frame,0,-1); f:finish()
    equal(f.host:DisplayInstances("top","right")[1],c.instance)
    f:start(b); f:point(f.host.bars.top,.5); f:pulse(); f:finish()
    equal(b.instance.alignment,"center"); equal(b.instance.order,1)
end)

check("widgets can move between visible bars and alignments without changing identity or settings",function()
    local f=fixture(true); local a=f:add("A","top","right"); local b=f:add("B","bottom","left")
    local instance,settings=a.instance,a.settings
    f:start(a); f:point(b.frame,0,-1); f:finish()
    equal(a.instance,instance); equal(a.settings,settings)
    equal(instance.bar,"bottom"); equal(instance.alignment,"left")
    equal(f.host:DisplayInstances("bottom","left")[1],instance)
end)

check("Escape and outside-bar drops cancel without a saved layout or click action",function()
    for _,escape in ipairs({false,true}) do
        local f=fixture(); local a=f:add("A"); local saved=f:snapshot()
        f:start(a)
        if escape then
            equal(UISpecialFrames[1],"MenubarWidgetDragPreview")
            f.host.UI.dragPreview:Hide()
        else f.x,f.y=600,300; f:pulse(); equal(f.host.UI.dragPreview.marker:IsShown(),false) end
        f:finish(); equal(f:snapshot(),saved); equal(f.host.UI.dragSession,nil)
        equal(f.host.UI.dragPreview:GetScript("OnUpdate"),nil)
        a.frame:Click("LeftButton"); equal(f.clicks,0)
    end
end)

check("Classic drag disarms native input and retains capture when the cursor leaves its proxy",function()
    local f=fixture(); local a=f:add("A","top","right",true); local b=f:add("B")
    local source=f:start(a)
    equal(source:GetScript("OnClick"),f.nativeOnClick)
    equal(source:GetAttribute("*type1"),nil)
    source:GetScript("OnLeave")(source)
    assert(f.game.nativeLease and f.host.UI.dragSession)
    f:point(b.frame,1,2); f.ctrl=false; f:pulse(); f:finish()
    f:hardwareClick(source); equal(#f.calls,0); equal(f.game.nativeLease,nil)
    a.frame:Click("LeftButton"); equal(#f.calls,0)
    f:press(a,false); f.source:MouseUp("LeftButton"); f:hardwareClick(f.source)
    equal(#f.calls,1)
end)

check("Classic Ctrl click without motion cannot launch even when Ctrl is released before mouse up",function()
    local f=fixture(); local a=f:add("A","top","right",true)
    local source=f:press(a); f.ctrl=false; source:MouseUp("LeftButton")
    f:hardwareClick(source); equal(#f.calls,0); equal(f.host.UI.dragSession,nil)
end)

check("combat prevents new drags and cancels an active native drag without protected writes",function()
    local f=fixture(); local a=f:add("A","top","right",true); local saved=f:snapshot()
    f:start(a); f:enterCombat()
    f.host.UI.dragPreview:GetScript("OnEvent")(f.host.UI.dragPreview,"PLAYER_REGEN_DISABLED")
    f:finish(); equal(f:snapshot(),saved); equal(#f.calls,0)
    local source=f:press(a); source:GetScript("OnDragStart")(source)
    equal(f.host.UI.dragSession,nil); source:Click("LeftButton"); equal(#f.calls,0)
end)

check("rebuild hide settings replacement profile change and failure invalidate drag ownership",function()
    for _,invalidate in ipairs({
        function(f) f.host:Rebuild() end,
        function(_,widget) widget.frame:Hide() end,
        function(_,widget) widget.instance.settings=MenubarModel.DeepCopy(widget.settings) end,
        function(f)
            f.host.db.profiles.Other=MenubarModel.DeepCopy(f.host:GetProfile())
            MenubarModel.SetProfile(f.host.db,f.host.characterKey,"Other")
        end,
        function(_,widget) widget.failed="test failure" end,
    }) do
        local f=fixture(); local a=f:add("A"); local b=f:add("B")
        f:start(a); invalidate(f,a); local after=f:snapshot()
        f:point(b.frame,1,2); f:pulse(); f:finish()
        equal(f:snapshot(),after); equal(f.host.UI.dragSession,nil)
    end
end)

check("lost mouse release and unavailable cursor data cancel without committing",function()
    for _,invalidate in ipairs({
        function(f) f.leftDown=false end,
        function() GetCursorPosition=function() return nil,nil end end,
        function()
            local secret={}; issecretvalue=function(value) return rawequal(value,secret) end
            GetCursorPosition=function() return secret,10 end
        end,
    }) do
        local f=fixture(); local a=f:add("A"); local saved=f:snapshot()
        f:start(a); invalidate(f); f:pulse()
        equal(f.host.UI.dragSession,nil); equal(f:snapshot(),saved)
    end
end)

check("cursor and marker coordinates respect UIParent and widget scales",function()
    for _,scale in ipairs({.75,1.25}) do
        local f=fixture(); UIParent:SetScale(scale)
        local a=f:add("A"); local b=f:add("B"); b.frame:SetScale(1.2)
        -- Keep the deliberately scaled interaction frame on its original
        -- screen anchor; the host itself normally uses unscaled widget frames.
        local point,relative,relativePoint,x,y=b.frame:GetPoint()
        b.frame:ClearAllPoints(); b.frame:SetPoint(point,relative,relativePoint,x/1.2,y/1.2)
        f:start(a); f:point(b.frame,1,2); f:pulse()
        local target=assert(f.host.UI:WidgetDropTarget(a))
        equal(target.bar,"top"); equal(target.alignment,"right")
        f:finish(); equal(f.host:DisplayInstances("top","right")[2],a.instance)
    end
end)

check("repeated cancelled drags reuse one preview without changing defaults or leaving polling",function()
    local f=fixture(); local a=f:add("A"); local theme,spacing=f.host:GetProfile().theme,f.host:GetProfile().spacing
    f:start(a); f.host.UI:CancelWidgetDrag()
    local frames,textures=#f.Stub.frames,#f.Stub.textures
    for _=1,20 do f:start(a); f.host.UI:CancelWidgetDrag() end
    equal(#f.Stub.frames,frames); equal(#f.Stub.textures,textures); equal(#UISpecialFrames,1)
    equal(f.host:GetProfile().theme,theme); equal(f.host:GetProfile().spacing,spacing)
    equal(f.host.UI.dragPreview:GetScript("OnUpdate"),nil)
end)

check("a pending Ctrl press also cancels on Escape or a lost release without leaving hidden input",function()
    for _,escape in ipairs({false,true}) do
        local f=fixture(); local a=f:add("A"); local saved=f:snapshot()
        f:press(a)
        equal(f.host.UI.dragPreview.caption:IsShown(),false)
        if escape then f.host.UI.dragPreview:Hide()
        else f.leftDown=false; f:pulse() end
        equal(f.host.UI.dragSession,nil); equal(f:snapshot(),saved)
        equal(f.host.UI.dragPreview:GetScript("OnUpdate"),nil)
    end
end)

check("mouse-up before drag-stop commits once and a later ordinary click retains its action",function()
    local f=fixture(); local a=f:add("A"); local b=f:add("B")
    local source=f:start(a); f:point(b.frame,1,2); f.leftDown=false
    source:MouseUp("LeftButton"); local saved=f:snapshot()
    source:GetScript("OnDragStop")(source); equal(f:snapshot(),saved)
    source:Click("LeftButton"); equal(f.clicks,0)
    f:press(a,false); source:MouseUp("LeftButton"); source:Click("LeftButton"); equal(f.clicks,1)
end)

check("movement validation rejects invalid targets and destroyed widget frames release all drag callbacks",function()
    local f=fixture(); local a=f:add("A"); local saved=f:snapshot()
    equal(f.host:MoveWidgetTo(a.instance,"bottom","right",1),false)
    equal(f.host:MoveWidgetTo(a.instance,"top","unknown",1),false)
    equal(f.host:MoveWidgetTo(a.instance,"top","right",math.huge),false)
    equal(f:snapshot(),saved)
    local source=f:start(a)
    f.host:RemoveWidget(a.id)
    equal(f.host.UI.dragSession,nil)
    for _,name in ipairs({"OnMouseDown","OnMouseUp","OnDragStart","OnDragStop"}) do equal(source:GetScript(name),nil) end
    equal(#source.dragButtons,0)
end)

check("right-click settings remain available immediately after a cancelled Classic drag",function()
    local f=fixture(); local a=f:add("A","top","right",true)
    f:start(a); f.host.UI.dragPreview:Hide(); f.leftDown=false; f.ctrl=false
    a.frame:GetScript("OnEnter")(a.frame)
    local source=f.game.nativeProxy; source:MouseDown("RightButton")
    local opened
    f.host.UI.OpenWidget=function(_,id) opened=id end
    f:hardwareClick(source,"RightButton")
    equal(opened,a.id); equal(#f.calls,0)
end)

print(passed.." widget drag tests passed")
