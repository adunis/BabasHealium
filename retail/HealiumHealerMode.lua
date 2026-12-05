local controller
local modeReady = false
local modeError
local modeErrorReported = false
local selectors, casts = {}, {}
local directButtons = {}
local switch
local selectorCount = 7
local selectableUnits = {}
local selectedColumn
local partyHeader
local refreshQueued = false

local secure = [=[
	self:ClearBindings()
	for column = 1, %d do
		local choose = self:GetFrameRef("choose" .. column)
		local key = choose:GetAttribute("key")
		if key then
			local target = choose
			if (self:GetAttribute("state-party") ~= "group" and self:GetAttribute("state-party") ~= "raid") or choose:GetAttribute("direct") then
				target = self:GetFrameRef("direct" .. column)
			end
			self:SetBindingClick(true, key, target:GetName(), "LeftButton")
		end
	end
]=]
local function InitializeSecureButtons()
controller = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
controller:SetAttribute("restore", secure:format(Healium_MaxButtons))
-- Read Blizzard's actual secure header children in their displayed order.
-- Never fall back to raw party IDs for a visible header with a missing row.
controller:SetAttribute("resolveUnit", [=[
    local row = ...
    if SecureCmdOptionParse("[group:raid] yes; no") == "yes" then
        return "raid" .. row
    end
    if row > 5 then return nil end
    local header = self:GetFrameRef("partyHeader")
    if header and header:IsVisible() then
        local child = header:GetFrameRef("child" .. row)
        if child then return child:GetAttribute("unit") end
        return nil
    end
    return row == 1 and "player" or "party" .. (row - 1)
]=])


local cancel = CreateFrame("Button", "BabasHealiumCancelCast", UIParent, "SecureHandlerClickTemplate")
cancel:RegisterForClicks("LeftButtonUp")
cancel:SetFrameRef("controller", controller)
cancel:SetAttribute("_onclick", [=[
	local owner = self:GetFrameRef("controller")
	owner:RunAttribute("restore")
	owner:CallMethod("SetSelection")
]=])

for i = 1, Healium_MaxButtons do
	local direct = CreateFrame("Button", "BabasHealiumDirect" .. i, UIParent, "SecureActionButtonTemplate")
	direct:SetAttribute("type", "spell")
	direct:SetAttribute("unit", "player")
	direct:SetAttribute("useOnKeyDown", false)
	direct:RegisterForClicks("LeftButtonDown", "LeftButtonUp")
	controller:SetFrameRef("direct" .. i, direct)
	directButtons[i] = direct
	controller:WrapScript(direct, "PostClick", [=[
		if not down then return nil, true end
	]=], [=[
		control:RunAttribute("restore")
		control:CallMethod("SetSelection")
	]=])
	local choose = CreateFrame("Button", "BabasHealiumChoose" .. i, UIParent, "SecureHandlerClickTemplate")
	choose:RegisterForClicks("LeftButtonUp")
	choose:SetFrameRef("controller", controller)
	controller:SetFrameRef("choose" .. i, choose)
	selectors[i], casts[i] = choose, {}
	choose:SetAttribute("_onclick", [=[
		local owner = self:GetFrameRef("controller")
		
		owner:RunAttribute("restore")
		local count = 0
		for row = 1, 7 do
			local key = owner:GetAttribute("selector" .. row)
			local cast = self:GetFrameRef("target" .. row)
            local unit = owner:RunAttribute("resolveUnit", row)
			if key and unit and
				SecureCmdOptionParse("[@" .. unit .. ",help,nodead,exists] yes; no") == "yes" then
				cast:SetAttribute("unit", unit)
                cast:SetAttribute("type", "spell")
				owner:SetBindingClick(true, key, cast:GetName(), "LeftButton")
				count = count + 1
			else
				cast:SetAttribute("unit", nil)
			end
		end
		if count > 0 then
			owner:SetBindingClick(true, "ESCAPE", "BabasHealiumCancelCast", "LeftButton")
			owner:CallMethod("SetSelection", self:GetAttribute("column"))
			
		else
			owner:CallMethod("SetSelection")
		end
	]=])
	choose:SetAttribute("column", i)
	for row = 1, selectorCount do
		local cast = CreateFrame("Button", "BabasHealiumCast" .. i .. "_" .. row,
			UIParent, "SecureActionButtonTemplate")
		cast:SetAttribute("type", "spell")
        cast:SetAttribute("slot", row)
		cast:SetAttribute("useOnKeyDown", false)
		cast:SetAttribute("checkselfcast", false)
		cast:SetAttribute("checkfocuscast", false)
        cast:SetAttribute("checkmouseovercast", false)
		cast:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
		choose:SetFrameRef("target" .. row, cast)
        -- If the roster/order changes after the spell was selected, do not cast
        -- on a different row. Validate inside secure execution, even in combat.
        controller:WrapScript(cast, "PreClick", [=[
            local unit = self:GetAttribute("unit")
            local current = control:RunAttribute("resolveUnit", self:GetAttribute("slot"))
            if unit and unit == current and
                SecureCmdOptionParse("[@" .. unit .. ",help,nodead,exists] yes; no") == "yes" then
                self:SetAttribute("type", "spell")
            else
                self:SetAttribute("type", nil)
            end
        ]=])
		controller:WrapScript(cast, "PostClick", [=[
			if button == "LeftButton" and not down then return nil, true end
		]=], [=[
			control:RunAttribute("restore")
			control:CallMethod("SetSelection")
		]=])
		casts[i][row] = cast
	end
end
end

-- Insecure labels mirror the exact same header order used by the secure code.
local function UnitAtSlot(slot)
    if IsInRaid() then return "raid" .. slot end
    if slot > 5 then return nil end
    if partyHeader and partyHeader:IsVisible() then
        local child = partyHeader:GetAttribute("child" .. slot)
        return child and child:GetAttribute("unit") or nil
    end
    return slot == 1 and "player" or "party" .. (slot - 1)
end

local function SlotForUnit(unit)
    if not unit then return nil end
    for slot = 1, selectorCount do
        if UnitAtSlot(slot) == unit then return slot end
    end
end

local function DisplayKey(key)
    if not key then return "" end
    return key:gsub("CTRL-", "Ctrl+"):gsub("SHIFT-", "Shift+"):gsub("ALT-", "Alt+")
end

local function UpdateRowHighlight(row)
    local unit = row.TargetUnit
    local slot = unit and selectableUnits[unit]
    local key = slot and UnitAtSlot(slot) == unit and controller:GetAttribute("selector" .. slot)
    local active = key and UnitExists(unit) and UnitCanAssist("player", unit) and not UnitIsDeadOrGhost(unit)
    local glow = row.HealerSelectionGlow
    if active and not glow then
        glow = CreateFrame("Frame", nil, row, "BackdropTemplate")
        glow:SetAllPoints(row)
        glow:SetFrameLevel(row:GetFrameLevel() + 30)
        glow:EnableMouse(false)
        glow:SetBackdrop({
            bgFile = "Interface/Buttons/WHITE8X8",
            edgeFile = "Interface/Buttons/WHITE8X8",
            edgeSize = 2,
        })
        glow:SetBackdropColor(1, 0.85, 0.14, 0.38)
        glow:SetBackdropBorderColor(1, 0.97, 0.36, 1)
        local text = glow:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        text:SetFont(STANDARD_TEXT_FONT, math.max(12, Healium_KeyLabelSize() + 4), "OUTLINE")
        text:SetTextColor(1, 1, 0.72, 1)
        text:SetPoint("RIGHT", glow, "LEFT", -5, 0)
        glow.KeyLabel = text
        row.HealerSelectionGlow = glow
    end
    if glow then
        if active then
            glow.KeyLabel:SetFont(STANDARD_TEXT_FONT, math.max(12, Healium_KeyLabelSize() + 4), "OUTLINE")
            glow.KeyLabel:SetText(DisplayKey(key))
        end
        glow:SetShown(active and true or false)
    end
    if row.HealerKeyLabel then row.HealerKeyLabel:SetShown(not selectedColumn) end
end

local function SetSelection(self, column)
    selectedColumn = column
    wipe(selectableUnits)
    if column and casts[column] then
        for slot, cast in ipairs(casts[column]) do
            local unit = cast:GetAttribute("unit")
            if unit then selectableUnits[unit] = slot end
        end
    end
    for _, row in ipairs(Healium_Frames) do UpdateRowHighlight(row) end
end

local function InitializeHealerMode()
	InitializeSecureButtons()
	controller.SetSelection = SetSelection
	controller:SetAttribute("_onstate-party", [=[
		self:RunAttribute("restore")
		self:CallMethod("SetSelection")
	]=])
	RegisterStateDriver(controller, "party", "[group:raid] raid; [group:party] group; solo")
end

local function ReportModeError()
	if not modeErrorReported and modeError then
		modeErrorReported = true
		Healium_Warn("Healer Mode unavailable: " .. tostring(modeError) .. ". Mouse healing remains available.")
	end
end

local function ModeEnabled()
	return modeReady and Healium.HealerModeEnabled
end

function Healium_IsDirectSpell(name)
	if not name then return false end
	local saved = Healium.DirectSpellOverrides
	if saved and saved[name] ~= nil then return saved[name] end
	local info = C_Spell.GetSpellInfo(name)
	local innerFocus = C_Spell.GetSpellInfo(14751)
	return (innerFocus and innerFocus.name == name) or
		(info and info.minRange == 0 and info.maxRange == 0) or false
end

local function BoundKey(group, index)
	local keys = Healium.HealerModeKeys and Healium.HealerModeKeys[group]
	if keys and keys[index] ~= nil then return keys[index] or nil end
	if index <= 9 then return tostring(index) end
	if index == 10 then return "0" end
end

function Healium_UpdateRowKey(row)
	local label = row.HealerKeyLabel
	if not label then
		label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		label:SetFont(STANDARD_TEXT_FONT, Healium_KeyLabelSize(), "OUTLINE")
		row.HealerKeyLabel = label
	end
	local index = SlotForUnit(row.TargetUnit)
	local key = ModeEnabled() and index and index <= selectorCount and
		BoundKey("party", index)
	local firstDot
	if key and row.SoloPartyHidden then
		local profile = Healium_GetProfile()
		for column = 1, profile.ButtonCount do
			local button = row.buttons and row.buttons[column]
			if button and profile.SpellNames[column] then
				firstDot = button.icon
				break
			end
		end
	end
	label:ClearAllPoints()
	if firstDot then
		label:SetPoint("RIGHT", firstDot, "LEFT", -3, 0)
	elseif key and row.SoloPartyHidden then
		label:SetPoint("RIGHT", row, "RIGHT", -3, 0)
	else
		label:SetPoint("TOPRIGHT", row, "TOPLEFT", -3, 2)
	end
	label:SetText(DisplayKey(key))
    UpdateRowHighlight(row)
end

local function RefreshSwitchIcon()
	local on = ModeEnabled()
	switch.thumb:ClearAllPoints()
	switch.thumb:SetPoint(on and "RIGHT" or "LEFT", switch, on and "RIGHT" or "LEFT", 0, 0)
	if on then switch.thumb:SetVertexColor(1, 0.86, 0.32)
	else switch.thumb:SetVertexColor(0.78, 0.69, 0.92) end
	local count = Healium_GetProfile().ButtonCount
	if switch.columns ~= count then
		switch.columns = count
		switch:ClearAllPoints()
		switch:SetPoint("LEFT", switch:GetParent(), "RIGHT", count * 30 + 5, 0)
	end
end

local function RefreshBindingLabels()
	if switch then
		RefreshSwitchIcon()
	end
	for _, row in ipairs(Healium_Frames) do Healium_UpdateRowKey(row) end
	for column, choose in ipairs(selectors) do
		Healium_SetColumnKey(column, ModeEnabled() and choose:GetAttribute("key") or nil)
	end
end

function Healium_CreateModeSwitch(container)
	switch = CreateFrame("Button", nil, container)
	switch:SetSize(14, 7)
	switch:SetHitRectInsets(-7, -7, -4, -4)
	local rail = switch:CreateTexture(nil, "ARTWORK")
	rail:SetPoint("CENTER")
	rail:SetSize(10, 1)
	rail:SetColorTexture(1, 1, 1, 0.65)
	switch.thumb = switch:CreateTexture(nil, "ARTWORK")
	switch.thumb:SetTexture("Interface/AddOns/BabasHealium/retail/HealiumCircle.tga")
	switch.thumb:SetSize(6, 6)
	RefreshSwitchIcon()
	switch:SetScript("OnClick", function() Healium_ToggleHealerMode() end)
	switch:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Healer Mode " .. (ModeEnabled() and "On" or "Off"))
		GameTooltip:AddLine("Type /babaheal to configure keys.")
		GameTooltip:Show()
	end)
	switch:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function ApplyBindings()
	if InCombatLockdown() or type(Healium) ~= "table" then return end
	local profile = Healium_GetProfile()
	if not profile then return end
    local header = _G.HealiumPartyFrame_Header
    if header and partyHeader ~= header then
        controller:SetFrameRef("partyHeader", header)
        partyHeader = header
    end
	ClearOverrideBindings(controller)
	controller:SetSelection()
	for row = 1, selectorCount do
		controller:SetAttribute("selector" .. row, BoundKey("party", row))
	end
	for column, choose in ipairs(selectors) do
		local name, kind = profile.SpellNames[column], profile.SpellTypes[column]
		local spell
		if column <= profile.ButtonCount and name and (not kind or kind == Healium_Type_Spell) then
			spell = Healium_MakeRankedSpellName(name, profile.SpellRanks[column])
		end
		local key = ModeEnabled() and spell and BoundKey("spell", column) or nil
		choose:SetAttribute("key", key)
		choose:SetAttribute("direct", key and Healium_IsDirectSpell(name) or false)
		directButtons[column]:SetAttribute("spell", spell)
		for _, cast in ipairs(casts[column]) do cast:SetAttribute("spell", spell) end
	end
	if ModeEnabled() then controller:Execute([[self:RunAttribute("restore")]]) end
	RefreshBindingLabels()
end

local function UpdateBindings()
	if InCombatLockdown() or type(Healium) ~= "table" or not Healium.Profiles then return end
	if not modeReady then
		ReportModeError()
		RefreshBindingLabels()
		return
	end
	local ok, err = pcall(ApplyBindings)
	if not ok then
		modeReady, modeError = false, err
		ClearOverrideBindings(controller)
		-- A partial setup must not leave the normal action-bar keys intercepted.
		for _, choose in ipairs(selectors) do choose:SetAttribute("key", nil) end
		SetSelection(controller)
		RefreshBindingLabels()
		ReportModeError()
	end
end

function Healium_QueueTargetOrderRefresh()
    if refreshQueued or not modeReady then return end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = false
        if type(Healium) ~= "table" or not Healium.Profiles then return end
        if InCombatLockdown() then
            RefreshBindingLabels()
        else
            UpdateBindings()
        end
    end)
end

function Healium_ToggleHealerMode()
	if not modeReady then ReportModeError(); return end
	if InCombatLockdown() then
		Healium_Warn("Change Healer Mode Keybinds outside combat.")
		return
	end
	Healium.HealerModeEnabled = not Healium.HealerModeEnabled
	UpdateBindings()
	Healium_Print("Healer Mode Keybinds " .. (Healium.HealerModeEnabled and "On" or "Off"))
end

local function Configure(input)
	input = input:lower():match("^%s*(.-)%s*$")
	if input == "on" or input == "off" or input == "toggle" then
		local enabled = ModeEnabled() and true or false
		if input == "toggle" or (input == "on") ~= enabled then
			Healium_ToggleHealerMode()
		end
		return
	end
	local group, index, key = input:match("^(%a+)%s+(%d+)%s+(%S+)$")
	index = tonumber(index)
	local limit = group == "spell" and Healium_MaxButtons or group == "party" and selectorCount
	if not limit or not index or index < 1 or index > limit then
		Healium_Print("/babaheal on|off|toggle")
		Healium_Print("/babaheal spell <column> <key|none|default>")
		Healium_Print("/babaheal party <slot> <key|none|default>")
		return
	end
	if InCombatLockdown() then
		Healium_Warn("Change Healer Mode Keybinds outside combat.")
		return
	end
	if key ~= "none" and key ~= "default" then
		key = key:upper():gsub("%+", "-")
		if not key:match("^[%w%-]+$") or key == "ESCAPE" then
			Healium_Warn("Use a binding such as 1, F1, SHIFT-2 or CTRL-F.")
			return
		end
		for i = 1, limit do
			if i ~= index and BoundKey(group, i) == key then
				Healium_Warn("That key is already assigned to " .. group .. " " .. i .. ".")
				return
			end
		end
	elseif key == "default" then
		local default = index <= 9 and tostring(index) or index == 10 and "0"
		for i = 1, limit do
			if default and i ~= index and BoundKey(group, i) == default then
				Healium_Warn("The default key is already assigned to " .. group .. " " .. i .. ".")
				return
			end
		end
	end
	Healium.HealerModeKeys = Healium.HealerModeKeys or {}
	Healium.HealerModeKeys.spell = Healium.HealerModeKeys.spell or {}
	Healium.HealerModeKeys.party = Healium.HealerModeKeys.party or {}
	local keys = Healium.HealerModeKeys[group]
	if key == "default" then keys[index] = nil
	elseif key == "none" then keys[index] = false
	else keys[index] = key end
	UpdateBindings()
	Healium_Print(group .. " " .. index .. " binding set to " .. key .. ".")
end

SLASH_BABASHEALER1 = "/babaheal"
function Healium_CreateKeybindSettings(page)
	local fields = {}
	local listening
	local function StopCapture()
		if not listening then return end
		local field = listening
		listening = nil
		field:EnableKeyboard(false)
		field:SetScript("OnKeyDown", nil)
		field:SetText(BoundKey(field.group, field.index) or "none")
	end
	local function Refresh()
		StopCapture()
		for _, field in ipairs(fields) do
			field:SetText(BoundKey(field.group, field.index) or "none")
		end
	end
	local function Text(value, x, y, font)
		local label = page:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
		label:SetPoint("TOPLEFT", x, y)
		label:SetText(value)
	end
	Text("Healer Keybinds", 10, -10, "GameFontNormalLarge")
	Text("Click a slot and press a key combination. Right-click to type. Esc cancels.", 10, -38)
	local function Preset(title, prefix, x)
		local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
		button:SetSize(174, 24)
		button:SetPoint("TOPLEFT", x, -67)
		button:SetText(title)
		button:SetScript("OnClick", function()
			if InCombatLockdown() then Healium_Warn("Change bindings outside combat."); return end
			local preset = {}
			for i = 1, 10 do preset[i] = prefix .. tostring(i % 10) end
			for i = 11, Healium_MaxButtons do
				for _, key in ipairs(preset) do
					if BoundKey("spell", i) == key then
						Healium_Warn("Rebind spell column " .. i .. " first.")
						return
					end
				end
			end
			Healium.HealerModeKeys = Healium.HealerModeKeys or {}
            Healium.HealerModeKeys.spell = Healium.HealerModeKeys.spell or {}
			for i, key in ipairs(preset) do Healium.HealerModeKeys.spell[i] = key end
			UpdateBindings()
			Refresh()
		end)
	end
	Preset("Use Ctrl+1 through Ctrl+0", "CTRL-", 10)
	Preset("Use 1 through 0", "", 194)
	local slider = CreateFrame("Slider", nil, page, "UISliderTemplate")
	slider:SetSize(135, 16)
	slider:SetPoint("TOPLEFT", 153, -109)
	slider:SetMinMaxValues(4, 14)
	slider:SetValueStep(1)
	slider:SetObeyStepOnDrag(true)
	local caption = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	caption:SetPoint("LEFT", page, "TOPLEFT", 12, -117)
	local preview = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	preview:SetPoint("LEFT", slider, "RIGHT", 12, 0)
	local function ShowSize(size)
		caption:SetText("Keybind text size  " .. size)
		preview:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
	end
	slider:SetValue(Healium_KeyLabelSize())
	ShowSize(Healium_KeyLabelSize())
	preview:SetText("CTRL-1")
	slider:SetScript("OnValueChanged", function(_, value)
		local size = math.floor(value + 0.5)
		Healium.KeyLabelSize = size
		ShowSize(size)
		Healium_RefreshKeyLabelSize()
	end)
	local function Column(group, title, x, count)
		Text(title, x, -147)
		for i = 1, count do
			Text(tostring(i), x, -181 - (i - 1) * 28)
			local field = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
			field.group, field.index = group, i
			field:SetSize(116, 22)
			field:SetPoint("TOPLEFT", x + 28, -175 - (i - 1) * 28)
			local editor = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
			editor:SetAllPoints(field)
			editor:SetAutoFocus(false)
			editor:Hide()
			local function Save(value)
				Configure(field.group .. " " .. field.index .. " " .. value)
				Refresh()
			end
			editor:SetScript("OnEditFocusLost", function(self)
				local value = self:GetText()
				local commit = self.commit
				self.commit = false
				self:Hide()
				field:Show()
				if commit then Save(value) end
			end)
			editor:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
			editor:SetScript("OnEscapePressed", function(self)
				self.commit = false
				self:ClearFocus()
			end)
			field:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			field:SetScript("OnClick", function(self, mouse)
				StopCapture()
				if InCombatLockdown() then Healium_Warn("Change bindings outside combat."); return end
				if mouse == "RightButton" then
					self:Hide()
					editor:SetText(BoundKey(group, self.index) or "none")
					editor.commit = true
					editor:Show()
					editor:SetFocus()
					editor:HighlightText()
					return
				end
				listening = self
				self:SetText("Press a key…")
				self:SetScript("OnKeyDown", function(_, key)
					if key == "ESCAPE" then StopCapture(); return end
					if key:match("^[LR]?CTRL$") or key:match("^[LR]?ALT$") or key:match("^[LR]?SHIFT$") then return end
					local chord = (IsAltKeyDown() and "ALT-" or "") ..
						(IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
					StopCapture()
					Save(chord)
				end)
				self:EnableKeyboard(true)
				self:SetPropagateKeyboardInput(false)
			end)
			fields[#fields + 1] = field
		end
	end
	Column("spell", "Spell columns", 16, Healium_MaxButtons)
	Column("party", "Target keys (top to bottom)", 201, selectorCount)
    Text("Rows 1–5 follow the displayed party order.", 201, -380)
    Text("Rows 6–7 are for raids only.", 201, -397)
    local compact = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    compact:SetSize(220, 24)
    compact:SetPoint("TOPLEFT", 201, -420)
    compact:SetText("1, 2, 3, Ctrl+1, Ctrl+2")
    compact:SetScript("OnClick", function()
        if InCombatLockdown() then Healium_Warn("Change bindings outside combat."); return end
        local preset = {"1", "2", "3", "CTRL-1", "CTRL-2"}
        for i = 6, selectorCount do
            for _, key in ipairs(preset) do
                if BoundKey("party", i) == key then
                    Healium_Warn("Rebind raid selector " .. i .. " first.")
                    return
                end
            end
        end
        Healium.HealerModeKeys = Healium.HealerModeKeys or {}
        Healium.HealerModeKeys.party = Healium.HealerModeKeys.party or {}
        for i, key in ipairs(preset) do Healium.HealerModeKeys.party[i] = key end
        UpdateBindings()
        Refresh()
    end)
	page:HookScript("OnShow", Refresh)
	page:HookScript("OnHide", StopCapture)
	page:RegisterEvent("PLAYER_REGEN_DISABLED")
	page:HookScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then StopCapture() end
	end)
	Refresh()
end
SlashCmdList.BABASHEALER = Configure
hooksecurefunc("Healium_UpdateButtonAttributes", UpdateBindings)
hooksecurefunc("Healium_UpdateButtonVisibility", UpdateBindings)
local ok, err = pcall(InitializeHealerMode)
modeReady = ok
if not ok then
	modeError = err
	if controller then
		pcall(ClearOverrideBindings, controller)
		for _, choose in ipairs(selectors) do pcall(choose.SetAttribute, choose, "key", nil) end
	end
end

-- Keep the event listener independent of secure initialization, so ordinary
-- mouse healing and the settings UI remain usable even on incompatible clients.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
events:RegisterEvent("UNIT_HEALTH")
events:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_HEALTH" then
        if selectedColumn and selectableUnits[unit] then
            for _, row in ipairs(Healium_Frames) do
                if row.TargetUnit == unit then UpdateRowHighlight(row) end
            end
        end
        return
    end
    if event == "PLAYER_ROLES_ASSIGNED" then
        Healium_QueueTargetOrderRefresh()
        return
    end
	if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
		Healium_RefreshSoloPartyVitals()
		if type(Healium) == "table" and Healium.Profiles then
			Healium_QueueTargetOrderRefresh()
		end
	else
		UpdateBindings()
	end
end)
