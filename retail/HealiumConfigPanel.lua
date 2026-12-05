Healium_ConfigPanel_Category = nil

local PartyFrameOrderDropDown
local UpdateSettingsControls
local configPanelReady = false
local PartyFrameOrderOptions = {
	{ text = "Default", value = "DEFAULT" },
	{ text = "Tank-Healer-DPS", value = "TANK_HEALER_DPS" },
}

local ProfilesPanel
local ProfilesPanelRows = {}
local ProfilesPanelSelectedName
local ProfilesPanelStatus
local ProfilesPanelOverwriteButton
local ProfilesPanelLoadButton
local ProfilesPanelRenameButton
local ProfilesPanelDeleteButton

local FrameLayoutsPanel
local FrameLayoutsPanelRows = {}
local FrameLayoutsPanelSelectedName
local FrameLayoutsPanelStatus
local FrameLayoutsPanelOverwriteButton
local FrameLayoutsPanelLoadButton
local FrameLayoutsPanelRenameButton
local FrameLayoutsPanelDeleteButton

local function GetClassProfiles()
	local _, class = UnitClass("player")
	HealiumGlobal.ClassProfiles = HealiumGlobal.ClassProfiles or {}
	HealiumGlobal.ClassProfiles[class] = HealiumGlobal.ClassProfiles[class] or {}
	return HealiumGlobal.ClassProfiles[class]
end

local function CopyProfile(profile)
	return {
		ButtonCount = profile.ButtonCount,
		PartyFrameOrder = profile.PartyFrameOrder,
		SpellNames = Healium_DeepCopy(profile.SpellNames or {}),
		SpellIcons = Healium_DeepCopy(profile.SpellIcons or {}),
		SpellTypes = Healium_DeepCopy(profile.SpellTypes or {}),
		SpellRanks = Healium_DeepCopy(profile.SpellRanks or {}),
		IDs = Healium_DeepCopy(profile.IDs or {}),
	}
end

local function SnapshotProfile()
	local saved = CopyProfile(Healium_GetProfile())
	saved.Appearance = Healium_DeepCopy(Healium_GetAppearance())
	saved.Appearance.PartyColors = nil -- member-specific colors are character preferences
	return saved
end

local function FindProfileName(name, ignoredName)
	local wanted = string.lower(name)
	for existingName in pairs(GetClassProfiles()) do
		if existingName ~= ignoredName and string.lower(existingName) == wanted then
			return existingName
		end
	end
end

local function NormalizeProfileName(name)
	name = strtrim(name or "")
	if name == "" then
		Healium_Warn("Enter a button profile name.")
		return
	end
	return name
end

local function SetProfilesPanelStatus(message)
	if ProfilesPanelStatus then
		ProfilesPanelStatus:SetText(message or "")
	end
end

local function RefreshProfilesPanel()
	if not ProfilesPanel then return end

	local names = {}
	for name in pairs(GetClassProfiles()) do
		table.insert(names, name)
	end
	table.sort(names, function(left, right)
		return string.lower(left) < string.lower(right)
	end)

	if ProfilesPanelSelectedName and not GetClassProfiles()[ProfilesPanelSelectedName] then
		ProfilesPanelSelectedName = nil
	end

	FauxScrollFrame_Update(ProfilesPanel.scrollFrame, #names, #ProfilesPanelRows, 26)
	local offset = FauxScrollFrame_GetOffset(ProfilesPanel.scrollFrame)
	for index, row in ipairs(ProfilesPanelRows) do
		local name = names[index + offset]
		if name then
			row.profileName = name
			row:SetText(name)
			row:Show()
			if name == ProfilesPanelSelectedName then
				row:LockHighlight()
			else
				row:UnlockHighlight()
			end
		else
			row.profileName = nil
			row:Hide()
		end
	end

	ProfilesPanel.emptyText:SetShown(#names == 0)
	local hasSelection = ProfilesPanelSelectedName ~= nil
	ProfilesPanelOverwriteButton:SetEnabled(hasSelection)
	ProfilesPanelLoadButton:SetEnabled(hasSelection)
	ProfilesPanelRenameButton:SetEnabled(hasSelection)
	ProfilesPanelDeleteButton:SetEnabled(hasSelection)
end

StaticPopupDialogs["HEALIUM_PROFILE_NAME"] = {
	text = "%s",
	button1 = ACCEPT,
	button2 = CANCEL,
	hasEditBox = true,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
	OnShow = function(self, data)
		self.EditBox:SetMaxLetters(40)
		self.EditBox:SetText(data.initialName or "")
		self.EditBox:HighlightText()
		self.EditBox:SetFocus()
	end,
	OnAccept = function(self, data)
		data.callback(self.EditBox:GetText())
	end,
	EditBoxOnEnterPressed = function(editBox)
		local dialog = editBox:GetParent()
		dialog.Buttons[1]:Click()
	end,
	EditBoxOnEscapePressed = function(editBox)
		editBox:GetParent():Hide()
	end,
}

StaticPopupDialogs["HEALIUM_PROFILE_CONFIRM"] = {
	text = "%s",
	button1 = YES,
	button2 = NO,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
	OnAccept = function(_, data)
		data.callback()
	end,
}

StaticPopupDialogs["HEALIUM_PROFILE_OVERWRITE"] = {
	text = "%s",
	button1 = "Overwrite",
	button2 = CANCEL,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
	OnAccept = function(_, data)
		data.callback()
	end,
}

local function ShowProfileNameDialog(prompt, initialName, callback)
	StaticPopup_Show("HEALIUM_PROFILE_NAME", prompt, nil, {
		initialName = initialName,
		callback = callback,
	})
end

local function ShowProfileConfirmation(prompt, callback)
	StaticPopup_Show("HEALIUM_PROFILE_CONFIRM", prompt, nil, { callback = callback })
end

local function ShowProfileOverwriteConfirmation(prompt, callback)
	StaticPopup_Show("HEALIUM_PROFILE_OVERWRITE", prompt, nil, { callback = callback })
end

local function AddNewProfile()
	ShowProfileNameDialog("Name the new button profile:", "", function(name)
		name = NormalizeProfileName(name)
		if not name then return end
		local existingName = FindProfileName(name)
		if existingName then
			ShowProfileOverwriteConfirmation("A button profile named '" .. existingName .. "' already exists. Replace it with your current Healium button setup?", function()
				GetClassProfiles()[existingName] = SnapshotProfile()
				ProfilesPanelSelectedName = existingName
				SetProfilesPanelStatus("Overwrote '" .. existingName .. "'.")
				RefreshProfilesPanel()
			end)
			return
		end
		GetClassProfiles()[name] = SnapshotProfile()
		ProfilesPanelSelectedName = name
		SetProfilesPanelStatus("Added '" .. name .. "' from your current Healium button setup.")
		RefreshProfilesPanel()
	end)
end

local function OverwriteProfile()
	local name = ProfilesPanelSelectedName
	if not name then return end
	ShowProfileConfirmation("Replace '" .. name .. "' with your current Healium button setup?", function()
		GetClassProfiles()[name] = SnapshotProfile()
		SetProfilesPanelStatus("Overwrote '" .. name .. "'.")
		RefreshProfilesPanel()
	end)
end

local function LoadProfile()
	local name = ProfilesPanelSelectedName
	local savedProfile = name and GetClassProfiles()[name]
	if not savedProfile then return end
	if InCombatLockdown() then
		Healium_Warn("Button profiles cannot be loaded during combat.")
		return
	end
	ShowProfileConfirmation("Load '" .. name .. "'? This will replace your current specialization's Healium button setup and restore its saved personal theme (if included).", function()
		if InCombatLockdown() then
			Healium_Warn("Button profiles cannot be loaded during combat.")
			return
		end
		local specialization = Healium_GetSpecialization()
		Healium.Profiles[specialization] = CopyProfile(savedProfile)
		if savedProfile.Appearance then
			local appearance = Healium_GetAppearance()
			for _, key in ipairs({"DotTheme", "DotThemeEndpoints", "DotColors"}) do
				if savedProfile.Appearance[key] ~= nil then
					appearance[key] = Healium_DeepCopy(savedProfile.Appearance[key])
				end
			end
			Healium_RefreshDotColors()
		end
		Healium_Update_ConfigPanel()
		Healium_UpdateButtonIcons()
		Healium_UpdateButtonAttributes()
		Healium_UpdateButtonVisibility()
		if Healium_RefreshAuraContainers then
			Healium_RefreshAuraContainers()
		end
		if not Healium_UpdatePartyFrameOrder() then
			Healium_Print("Party Frame Order will be applied when combat ends.")
		end
		SetProfilesPanelStatus("Loaded '" .. name .. "' into your current specialization.")
	end)
end

local function RenameProfile()
	local oldName = ProfilesPanelSelectedName
	if not oldName then return end
	ShowProfileNameDialog("Rename the selected button profile:", oldName, function(newName)
		newName = NormalizeProfileName(newName)
		if not newName or newName == oldName then return end
		if FindProfileName(newName, oldName) then
			Healium_Warn("A button profile named '" .. newName .. "' already exists.")
			return
		end
		local profiles = GetClassProfiles()
		profiles[newName] = profiles[oldName]
		profiles[oldName] = nil
		ProfilesPanelSelectedName = newName
		SetProfilesPanelStatus("Renamed '" .. oldName .. "' to '" .. newName .. "'.")
		RefreshProfilesPanel()
	end)
end

local function DeleteProfile()
	local name = ProfilesPanelSelectedName
	if not name then return end
	ShowProfileConfirmation("Delete the saved button profile '" .. name .. "'? This will not change any character's Healium button setup.", function()
		GetClassProfiles()[name] = nil
		ProfilesPanelSelectedName = nil
		SetProfilesPanelStatus("Deleted '" .. name .. "'.")
		RefreshProfilesPanel()
	end)
end

local function CreateProfilesPanel(parentCategory)
	local panel = CreateFrame("Frame", nil, UIParent)
	ProfilesPanel = panel
	panel.name = "Button Profiles"

	local category = Settings.RegisterCanvasLayoutSubcategory(parentCategory, panel, panel.name)
	Settings.RegisterAddOnCategory(category)

	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 20, -20)
	title:SetText("Healium Button Profiles")

	local _, class = UnitClass("player")
	local classIcon = CreateFrame("Frame", nil, panel)
	classIcon:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -35, -20)
	classIcon:SetSize(60, 60)
	local classIconTexture = classIcon:CreateTexture(nil, "BACKGROUND")
	classIconTexture:SetAllPoints()
	classIconTexture:SetTexture("Interface/Glues/CHARACTERCREATE/UI-CHARACTERCREATE-CLASSES")
	local coords = CLASS_ICON_TCOORDS[class]
	classIconTexture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
	local classIconText = classIcon:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	classIconText:SetPoint("CENTER", 0, -38)
	classIconText:SetText(strupper(class))
	classIconText:SetTextColor(1, 1, 0.2, 1)

	local description = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
	description:SetWidth(500)
	description:SetJustifyH("LEFT")
	description:SetText("Button profiles are saved copies of your Healium button setup. They can be reused by this character and by other characters of the same class. Button profiles do not include frame positions, visibility, or scale. To update one, select it and click Overwrite Button Profile.")

	local listFrame = CreateFrame("Frame", nil, panel, BackdropTemplateMixin and "BackdropTemplate")
	listFrame:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -20)
	listFrame:SetSize(420, 280)
	if listFrame.SetBackdrop then
		listFrame:SetBackdrop({
			bgFile = "Interface/Tooltips/UI-Tooltip-Background",
			edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
			edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		listFrame:SetBackdropColor(0, 0, 0, 0.35)
	end

	panel.emptyText = listFrame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	panel.emptyText:SetPoint("CENTER")
	panel.emptyText:SetText("No saved button profiles for this class.")

	panel.scrollFrame = CreateFrame("ScrollFrame", nil, listFrame, "FauxScrollFrameTemplate")
	panel.scrollFrame:SetPoint("TOPLEFT", 4, -4)
	panel.scrollFrame:SetPoint("BOTTOMRIGHT", -26, 4)
	panel.scrollFrame:SetScript("OnVerticalScroll", function(self, offset)
		FauxScrollFrame_OnVerticalScroll(self, offset, 26, RefreshProfilesPanel)
	end)

	for index = 1, 10 do
		local row = CreateFrame("Button", nil, listFrame)
		row:SetPoint("TOPLEFT", 8, -8 - ((index - 1) * 26))
		row:SetSize(380, 24)
		row:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
		local rowText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		rowText:SetPoint("LEFT", 8, 0)
		row:SetFontString(rowText)
		row:SetScript("OnClick", function(self)
			ProfilesPanelSelectedName = self.profileName
			SetProfilesPanelStatus("")
			RefreshProfilesPanel()
		end)
		ProfilesPanelRows[index] = row
	end

	local addButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	addButton:SetPoint("TOPLEFT", listFrame, "BOTTOMLEFT", 0, -15)
	addButton:SetSize(190, 24)
	addButton:SetText("Add New Button Profile...")
	addButton:SetScript("OnClick", AddNewProfile)

	ProfilesPanelOverwriteButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	ProfilesPanelOverwriteButton:SetPoint("LEFT", addButton, "RIGHT", 8, 0)
	ProfilesPanelOverwriteButton:SetSize(190, 24)
	ProfilesPanelOverwriteButton:SetText("Overwrite Button Profile")
	ProfilesPanelOverwriteButton:SetScript("OnClick", OverwriteProfile)

	ProfilesPanelLoadButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	ProfilesPanelLoadButton:SetPoint("TOPLEFT", addButton, "BOTTOMLEFT", 0, -8)
	ProfilesPanelLoadButton:SetSize(170, 24)
	ProfilesPanelLoadButton:SetText("Load Button Profile")
	ProfilesPanelLoadButton:SetScript("OnClick", LoadProfile)

	ProfilesPanelRenameButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	ProfilesPanelRenameButton:SetPoint("LEFT", ProfilesPanelLoadButton, "RIGHT", 8, 0)
	ProfilesPanelRenameButton:SetSize(170, 24)
	ProfilesPanelRenameButton:SetText("Rename Button Profile")
	ProfilesPanelRenameButton:SetScript("OnClick", RenameProfile)

	ProfilesPanelDeleteButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	ProfilesPanelDeleteButton:SetPoint("TOPLEFT", ProfilesPanelLoadButton, "BOTTOMLEFT", 0, -8)
	ProfilesPanelDeleteButton:SetSize(170, 24)
	ProfilesPanelDeleteButton:SetText("Delete Button Profile")
	ProfilesPanelDeleteButton:SetScript("OnClick", DeleteProfile)

	ProfilesPanelStatus = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	ProfilesPanelStatus:SetPoint("TOPLEFT", ProfilesPanelDeleteButton, "BOTTOMLEFT", 0, -15)
	ProfilesPanelStatus:SetWidth(600)
	ProfilesPanelStatus:SetJustifyH("LEFT")
	ProfilesPanelStatus:SetTextColor(0.4, 1, 0.4)

	panel:SetScript("OnShow", RefreshProfilesPanel)
	RefreshProfilesPanel()
end

local function GetFrameLayouts()
	HealiumGlobal.FrameLayouts = HealiumGlobal.FrameLayouts or {}
	return HealiumGlobal.FrameLayouts
end

local function FindFrameLayoutName(name, ignoredName)
	local wanted = string.lower(name)
	for existingName in pairs(GetFrameLayouts()) do
		if existingName ~= ignoredName and string.lower(existingName) == wanted then
			return existingName
		end
	end
end

local function NormalizeFrameLayoutName(name)
	name = strtrim(name or "")
	if name == "" then
		Healium_Warn("Enter a frame layout name.")
		return
	end
	return name
end

local function SetFrameLayoutsPanelStatus(message)
	if FrameLayoutsPanelStatus then
		FrameLayoutsPanelStatus:SetText(message or "")
	end
end

local function RefreshFrameLayoutsPanel()
	if not FrameLayoutsPanel then return end

	local names = {}
	for name in pairs(GetFrameLayouts()) do
		table.insert(names, name)
	end
	table.sort(names, function(left, right)
		return string.lower(left) < string.lower(right)
	end)

	if FrameLayoutsPanelSelectedName and not GetFrameLayouts()[FrameLayoutsPanelSelectedName] then
		FrameLayoutsPanelSelectedName = nil
	end

	FauxScrollFrame_Update(FrameLayoutsPanel.scrollFrame, #names, #FrameLayoutsPanelRows, 26)
	local offset = FauxScrollFrame_GetOffset(FrameLayoutsPanel.scrollFrame)
	for index, row in ipairs(FrameLayoutsPanelRows) do
		local name = names[index + offset]
		if name then
			row.frameLayoutName = name
			row:SetText(name)
			row:Show()
			if name == FrameLayoutsPanelSelectedName then
				row:LockHighlight()
			else
				row:UnlockHighlight()
			end
		else
			row.frameLayoutName = nil
			row:Hide()
		end
	end

	FrameLayoutsPanel.emptyText:SetShown(#names == 0)
	local hasSelection = FrameLayoutsPanelSelectedName ~= nil
	FrameLayoutsPanelOverwriteButton:SetEnabled(hasSelection)
	FrameLayoutsPanelLoadButton:SetEnabled(hasSelection)
	FrameLayoutsPanelRenameButton:SetEnabled(hasSelection)
	FrameLayoutsPanelDeleteButton:SetEnabled(hasSelection)
end

local function SaveNewFrameLayout()
	ShowProfileNameDialog("Name the new frame layout:", "", function(name)
		name = NormalizeFrameLayoutName(name)
		if not name then return end
		local existingName = FindFrameLayoutName(name)
		if existingName then
			ShowProfileOverwriteConfirmation("A frame layout named '" .. existingName .. "' already exists. Replace it with your current frame layout?", function()
				GetFrameLayouts()[existingName] = Healium_CaptureFrameLayout()
				FrameLayoutsPanelSelectedName = existingName
				SetFrameLayoutsPanelStatus("Overwrote '" .. existingName .. "'.")
				RefreshFrameLayoutsPanel()
			end)
			return
		end
		GetFrameLayouts()[name] = Healium_CaptureFrameLayout()
		FrameLayoutsPanelSelectedName = name
		SetFrameLayoutsPanelStatus("Added '" .. name .. "' from your current frame layout.")
		RefreshFrameLayoutsPanel()
	end)
end

local function OverwriteFrameLayout()
	local name = FrameLayoutsPanelSelectedName
	if not name then return end
	ShowProfileConfirmation("Replace '" .. name .. "' with your current frame layout?", function()
		GetFrameLayouts()[name] = Healium_CaptureFrameLayout()
		SetFrameLayoutsPanelStatus("Overwrote '" .. name .. "'.")
		RefreshFrameLayoutsPanel()
	end)
end

local function LoadFrameLayout()
	local name = FrameLayoutsPanelSelectedName
	local layout = name and GetFrameLayouts()[name]
	if not layout then return end
	if InCombatLockdown() then
		Healium_Warn("Frame layouts cannot be loaded during combat.")
		return
	end
	ShowProfileConfirmation("Load the frame layout '" .. name .. "'? This will change frame positions, visibility, and scale.", function()
		if InCombatLockdown() then
			Healium_Warn("Frame layouts cannot be loaded during combat.")
			return
		end
		if Healium_ApplyFrameLayout(layout) then
			Healium_Update_ConfigPanel()
			SetFrameLayoutsPanelStatus("Loaded '" .. name .. "'.")
		end
	end)
end

local function RenameFrameLayout()
	local oldName = FrameLayoutsPanelSelectedName
	if not oldName then return end
	ShowProfileNameDialog("Rename the selected frame layout:", oldName, function(newName)
		newName = NormalizeFrameLayoutName(newName)
		if not newName or newName == oldName then return end
		if FindFrameLayoutName(newName, oldName) then
			Healium_Warn("A frame layout named '" .. newName .. "' already exists.")
			return
		end
		local layouts = GetFrameLayouts()
		layouts[newName] = layouts[oldName]
		layouts[oldName] = nil
		FrameLayoutsPanelSelectedName = newName
		SetFrameLayoutsPanelStatus("Renamed '" .. oldName .. "' to '" .. newName .. "'.")
		RefreshFrameLayoutsPanel()
	end)
end

local function DeleteFrameLayout()
	local name = FrameLayoutsPanelSelectedName
	if not name then return end
	ShowProfileConfirmation("Delete the saved frame layout '" .. name .. "'? This will not move or hide any frames.", function()
		GetFrameLayouts()[name] = nil
		FrameLayoutsPanelSelectedName = nil
		SetFrameLayoutsPanelStatus("Deleted '" .. name .. "'.")
		RefreshFrameLayoutsPanel()
	end)
end

local function CreateFrameLayoutsPanel(parentCategory)
	local panel = CreateFrame("Frame", nil, UIParent)
	FrameLayoutsPanel = panel
	panel.name = "Frame Layouts"

	local category = Settings.RegisterCanvasLayoutSubcategory(parentCategory, panel, panel.name)
	Settings.RegisterAddOnCategory(category)

	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 20, -20)
	title:SetText("Healium Frame Layouts")

	local description = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
	description:SetWidth(600)
	description:SetJustifyH("LEFT")
	description:SetText("Frame layouts save the positions and visibility of all Healium frames plus their overall scale. Saved frame layouts are available for use on any of your characters and do not change your button setup. To update one, select it and click Overwrite Frame Layout. Layouts can only be loaded outside combat.")

	local listFrame = CreateFrame("Frame", nil, panel, BackdropTemplateMixin and "BackdropTemplate")
	listFrame:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -20)
	listFrame:SetSize(420, 280)
	if listFrame.SetBackdrop then
		listFrame:SetBackdrop({
			bgFile = "Interface/Tooltips/UI-Tooltip-Background",
			edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
			edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		listFrame:SetBackdropColor(0, 0, 0, 0.35)
	end

	panel.emptyText = listFrame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	panel.emptyText:SetPoint("CENTER")
	panel.emptyText:SetText("No saved frame layouts.")

	panel.scrollFrame = CreateFrame("ScrollFrame", nil, listFrame, "FauxScrollFrameTemplate")
	panel.scrollFrame:SetPoint("TOPLEFT", 4, -4)
	panel.scrollFrame:SetPoint("BOTTOMRIGHT", -26, 4)
	panel.scrollFrame:SetScript("OnVerticalScroll", function(self, offset)
		FauxScrollFrame_OnVerticalScroll(self, offset, 26, RefreshFrameLayoutsPanel)
	end)

	for index = 1, 10 do
		local row = CreateFrame("Button", nil, listFrame)
		row:SetPoint("TOPLEFT", 8, -8 - ((index - 1) * 26))
		row:SetSize(380, 24)
		row:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
		local rowText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		rowText:SetPoint("LEFT", 8, 0)
		row:SetFontString(rowText)
		row:SetScript("OnClick", function(self)
			FrameLayoutsPanelSelectedName = self.frameLayoutName
			SetFrameLayoutsPanelStatus("")
			RefreshFrameLayoutsPanel()
		end)
		FrameLayoutsPanelRows[index] = row
	end

	local addButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	addButton:SetPoint("TOPLEFT", listFrame, "BOTTOMLEFT", 0, -15)
	addButton:SetSize(190, 24)
	addButton:SetText("Add New Frame Layout...")
	addButton:SetScript("OnClick", SaveNewFrameLayout)

	FrameLayoutsPanelOverwriteButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	FrameLayoutsPanelOverwriteButton:SetPoint("LEFT", addButton, "RIGHT", 8, 0)
	FrameLayoutsPanelOverwriteButton:SetSize(190, 24)
	FrameLayoutsPanelOverwriteButton:SetText("Overwrite Frame Layout")
	FrameLayoutsPanelOverwriteButton:SetScript("OnClick", OverwriteFrameLayout)

	FrameLayoutsPanelLoadButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	FrameLayoutsPanelLoadButton:SetPoint("TOPLEFT", addButton, "BOTTOMLEFT", 0, -8)
	FrameLayoutsPanelLoadButton:SetSize(170, 24)
	FrameLayoutsPanelLoadButton:SetText("Load Frame Layout")
	FrameLayoutsPanelLoadButton:SetScript("OnClick", LoadFrameLayout)

	FrameLayoutsPanelRenameButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	FrameLayoutsPanelRenameButton:SetPoint("LEFT", FrameLayoutsPanelLoadButton, "RIGHT", 8, 0)
	FrameLayoutsPanelRenameButton:SetSize(170, 24)
	FrameLayoutsPanelRenameButton:SetText("Rename Frame Layout")
	FrameLayoutsPanelRenameButton:SetScript("OnClick", RenameFrameLayout)

	FrameLayoutsPanelDeleteButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	FrameLayoutsPanelDeleteButton:SetPoint("TOPLEFT", FrameLayoutsPanelLoadButton, "BOTTOMLEFT", 0, -8)
	FrameLayoutsPanelDeleteButton:SetSize(170, 24)
	FrameLayoutsPanelDeleteButton:SetText("Delete Frame Layout")
	FrameLayoutsPanelDeleteButton:SetScript("OnClick", DeleteFrameLayout)

	FrameLayoutsPanelStatus = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	FrameLayoutsPanelStatus:SetPoint("TOPLEFT", FrameLayoutsPanelDeleteButton, "BOTTOMLEFT", 0, -15)
	FrameLayoutsPanelStatus:SetWidth(600)
	FrameLayoutsPanelStatus:SetJustifyH("LEFT")
	FrameLayoutsPanelStatus:SetTextColor(0.4, 1, 0.4)

	panel:SetScript("OnShow", RefreshFrameLayoutsPanel)
	RefreshFrameLayoutsPanel()
end

local function PartyFrameOrderDropDown_OnClick(dropdownbutton)
	local profile = Healium_GetProfile()
	profile.PartyFrameOrder = dropdownbutton.value
	Lib_UIDropDownMenu_SetSelectedValue(dropdownbutton.owner, dropdownbutton.value)
	Lib_UIDropDownMenu_SetText(dropdownbutton.owner, dropdownbutton:GetText())
	if not Healium_UpdatePartyFrameOrder() then
		Healium_Print("Party Frame Order will be applied when combat ends.")
	end
end

local function PartyFrameOrderDropDown_Init(frame, level)
	level = level or 1
	local selected = Healium_GetProfile().PartyFrameOrder or "DEFAULT"
	for _, option in ipairs(PartyFrameOrderOptions) do
		local info = Lib_UIDropDownMenu_CreateInfo()
		info.text = option.text
		info.value = option.value
		info.func = PartyFrameOrderDropDown_OnClick
		info.owner = frame
		info.checked = option.value == selected
		Lib_UIDropDownMenu_AddButton(info, level)
	end
end

local function CreateSliderFrame(name, parent)
	local slider = CreateFrame("Slider", name, parent, "UISliderTemplate")
	slider.High = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    slider.High:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT")
    slider.Low = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    slider.Low:SetPoint("TOPLEFT", slider, "BOTTOMLEFT")
    slider.Text = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    slider.Text:SetPoint("BOTTOM", slider, "TOP")
	return slider
end

local function ApplyColumnSpell(column, spell)
	if InCombatLockdown() then
		Healium_Warn("Change spell assignments outside combat.")
		return
	end
	local profile = Healium_GetProfile()
	if spell then
		Healium_SetProfileSpell(profile, column, spell.name, spell.slot, spell.icon, spell.rank)
	else
		Healium_SetProfileSpell(profile, column, nil, nil, nil, nil)
	end
	Healium_UpdateButtonAttributes()
	Healium_UpdateButtonIcons()
	Healium_Update_ConfigPanel()
end

local function CreateSpellDropdown(parent, column)
	local dropdown = CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
	dropdown:SetSize(226, 24)
	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	label:SetPoint("RIGHT", dropdown, "LEFT", -10, 0)
	label:SetText("Column " .. column)
	dropdown:SetupMenu(function(_, root)
		local catalog = Healium_Spell
		local function Select(spell) ApplyColumnSpell(column, spell) end
		local function IsSelected(spell)
			local profile = Healium_GetProfile()
			if not spell then return not profile.SpellNames[column] end
			local kind = profile.SpellTypes[column]
			return (not kind or kind == Healium_Type_Spell)
				and profile.SpellNames[column] == spell.name
				and (profile.SpellRanks[column] or nil) == spell.rank
		end
		root:CreateRadio("No spell", IsSelected, Select)
		root:CreateDivider()
		local byName = {}
		for i, name in ipairs(catalog.Name) do
			local options = byName[name]
			if not options then
				options = {}
				byName[name] = options
			end
			options[#options + 1] = { name = name, rank = catalog.Rank[i] or nil,
				slot = catalog.ID[i], icon = catalog.Icon[i], label = catalog.DisplayName[i] or name }
		end
		local added = {}
		for _, name in ipairs(catalog.Name) do
			if not added[name] then
				added[name] = true
				local options = byName[name]
				if #options == 1 then
					root:CreateRadio(options[1].label, IsSelected, Select, options[1])
				else
					local ranks = root:CreateButton(name)
					for _, spell in ipairs(options) do
						ranks:CreateRadio(spell.label, IsSelected, Select, spell)
					end
				end
			end
		end
		if not next(added) then root:CreateTitle("No learned spells in the Healium list") end
		root:SetScrollMode(360)
	end)
	return dropdown
end

local function UpdateRangeCheckSliderText(frame)
    frame.Text:SetText("Range Check Frequency: |cFFFFFFFF".. format("%.1f",frame:GetValue()) .. " Hz")
end

function Healium_SetButtonCount(count)
	HealiumMaxButtonSlider.Text:SetText("Show |cFFFFFFFF"..count.. "|r Buttons")
	Healium_GetProfile().ButtonCount = count
	Healium_RefreshDotColors()
	Healium_UpdateButtonVisibility()
	if Healium_RefreshAuraContainers then
		Healium_RefreshAuraContainers()
	end
end

local function MaxButtonSlider_Update(frame)
-- work around lame Blizzard slider bug in 5.4.0 and still in 5.4.1
	local step = frame:GetValueStep()
	local fixed_value = floor(frame:GetValue() / step + 0.5) * step;
	Healium_SetButtonCount(fixed_value)
end

local function TooltipsCheck_OnClick(frame)
	Healium.ShowToolTips = frame:GetChecked() or false
end

local function ClassColorCheck_OnClick(frame)
	Healium.UseClassColors = frame:GetChecked() or false
	Healium_UpdateClassColors()
end

local function ShowBuffsCheck_OnClick(frame)
	Healium.ShowBuffs = frame:GetChecked() or false
	Healium_UpdateShowBuffs()
end

local function RangeCheckCheck_OnClick(frame)
	Healium.DoRangeChecks = frame:GetChecked() or false
end

local function EnableCooldownsCheck_OnClick(frame)
	Healium.EnableCooldowns = frame:GetChecked() or false
end

local function HideCloseButtonCheck_OnClick(frame)
	Healium.HideCloseButton = frame:GetChecked() or false
	Healium_UpdateCloseButtons()
end

local function HideCaptionsCheck_OnClick(frame)
	Healium.HideCaptions = frame:GetChecked() or false
	Healium_UpdateHideCaptions()
end

local function LockFramePositionsCheck_OnClick(frame)
	Healium.LockFrames = frame:GetChecked() or false
end

local function EnableCliqueCheck_OnClick(frame)
	Healium.EnableClique = frame:GetChecked() or false
	Healium_UpdateEnableClique()
end

local function ShowManaCheck_OnClick(frame)
	Healium.ShowMana = frame:GetChecked() or false
	Healium_UpdateShowMana()
end

local function PercentageCheck_OnClick(frame)
	Healium.ShowPercentage = frame:GetChecked() or false
	Healium_UpdatePercentageVisibility()
end

local function OpaqueHealthbarBackgroundCheck_OnClick(frame)
	Healium.OpaqueHealthbarBackground = frame:GetChecked() or false
	Healium_UpdateOpaqueHealthbarBackgrounds()
end

local function ShowThreatCheck_OnClick(frame)
	Healium.ShowThreat = frame:GetChecked() or false
	Healium_UpdateShowThreat()
end

local function ShowRoleCheck_OnClick(frame)
	Healium.ShowRole = frame:GetChecked() or false
	Healium_UpdateShowRole()
end

local function ShowIncomingHealsCheck_OnClick(frame)
	Healium.ShowIncomingHeals = frame:GetChecked() or false
	Healium_UpdateShowIncomingHeals()
end

local function ShowRaidIconsCheck_OnClick(frame)
	Healium_DebugPrint("ShowRaidIconsCheck_OnClick")
	Healium.ShowRaidIcons = frame:GetChecked() or false
	Healium_UpdateShowRaidIcons()
end

local function UppercaseNamesCheck_OnClick(frame)
	Healium.UppercaseNames = frame:GetChecked() or false
	Healium_UpdateUnitNames()
end

local function ShowMinimapButtonCheck_OnClick(frame)
	Healium.ShowMinimapButton = frame:GetChecked() or false
	Healium_UpdateShowMinimapButton()
end

local function UpdateEnableDebuffsControls(frame)
	local color 
	if frame:GetChecked() then
		color = NORMAL_FONT_COLOR
	else
		color = GRAY_FONT_COLOR
	end
	
	for _,j in ipairs(frame.children) do
		j:SetTextColor(color.r, color.g, color.b)
	end
end


local function EnableDebuffsCheck_OnClick(frame)
	UpdateEnableDebuffsControls(frame)
	Healium.EnableDebufs = frame:GetChecked() or false
	Healium_UpdateEnableDebuffs()
end

local function EnableDebuffHealthbarHighlightingCheck_OnClick(frame)
	Healium.EnableDebufHealthbarHighlighting = frame:GetChecked() or false
	Healium_UpdateEnableDebuffs()
end

local function EnableDebuffButtonHighlightingCheck_OnClick(frame)
	Healium.EnableDebufButtonHighlighting = frame:GetChecked() or false
	Healium_UpdateEnableDebuffs()
end

local function ShowDebuffIconCheck_OnClick(frame)
	Healium.ShowDebuffIcon = frame:GetChecked() or false
	Healium_UpdateEnableDebuffs()
end

local function EnableDebuffHealthbarColoringCheck_OnClick(frame)
	Healium.EnableDebufHealthbarColoring = frame:GetChecked() or false
	Healium_UpdateEnableDebuffs()
end

local function ScaleSlider_OnValueChanged(frame)
	Healium.Scale = frame:GetValue()
	Healium_SetScale()
	frame.Text:SetText("Scale: |cFFFFFFFF".. format("%.1f",Healium.Scale))
end

local function RangeCheckSlider_OnValueChanged(frame)
	Healium.RangeCheckPeriod = 1.0 / frame:GetValue()
	UpdateRangeCheckSliderText(frame)
end

function Healium_ShowConfigPanel()
	if not InCombatLockdown() then
		Settings.OpenToCategory(Healium_ConfigPanel_Category.ID)
	end
end

local function CreateCheck(checkName, scrollchild, parent, tip, text)
	local check = CreateFrame("CheckButton", checkName,  scrollchild, "ChatConfigCheckButtonTemplate")
	check:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", 0, 0)
	check.tooltipText = tip
	check.Text = check:CreateFontString(nil, "BACKGROUND","GameFontNormal")
	check.Text:SetPoint("LEFT", check, "RIGHT", 0)
	check.Text:SetText(text)
	return check
end

-- Used to update the config panel controls when the profile changes
function Healium_Update_ConfigPanel()
	-- Talent/profile events may arrive before the controls have been created.
	if not configPanelReady then return end
	local Profile = Healium_GetProfile()
	if PartyFrameOrderDropDown then
		local order = Profile.PartyFrameOrder or "DEFAULT"
		local text = order == "TANK_HEALER_DPS" and "Tank-Healer-DPS" or "Default"
		Lib_UIDropDownMenu_SetSelectedValue(PartyFrameOrderDropDown, order)
		Lib_UIDropDownMenu_SetText(PartyFrameOrderDropDown, text)
	end
	
	HealiumMaxButtonSlider:SetValue(Healium_GetProfile().ButtonCount)
	
	for i=1, Healium_MaxButtons, 1 do    
		local name
		if Profile.SpellTypes[i] == Healium_Type_Macro then 
			name =  "Macro: " .. Profile.SpellNames[i]
		elseif Profile.SpellTypes[i] == Healium_Type_Item then
			name = "Item: " .. Profile.SpellNames[i]
		else
			name = Profile.SpellNames[i]
			if name and Profile.SpellRanks[i] then
				name = name .. " (" .. Profile.SpellRanks[i] .. ")"
			end
			if name == nil then
				name = "No Spell"
			end
		end
	
		HealiumDropDown[i]:OverrideText(name)
		if HealiumDropDown[i].RefreshDirect then HealiumDropDown[i].RefreshDirect() end
	end

	if UpdateSettingsControls then
		UpdateSettingsControls()
	end
end

local function AddSettingsPage(parentCategory, name, id, height)
	local panel = CreateFrame("Frame", nil, UIParent)
	panel.name = name
	local category = Settings.RegisterCanvasLayoutSubcategory(parentCategory, panel, name)
	Settings.RegisterAddOnCategory(category)
	local scroll = CreateFrame("ScrollFrame", "BabasHealium" .. id .. "Scroll", panel, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 12, -16)
	scroll:SetPoint("BOTTOMRIGHT", -28, 12)
	local content = CreateFrame("Frame", "BabasHealium" .. id, scroll)
	content:SetSize(460, height)
	scroll:SetScrollChild(content)
	return content
end

local function AddSpellSizeSlider(parent, label, key, initial, minimum, maximum, y, isHeader)
	local slider = CreateSliderFrame(nil, parent)
	slider:SetSize(170, 15)
	slider:SetPoint("TOPLEFT", 20, y)
	slider:SetMinMaxValues(minimum, maximum)
	slider:SetValueStep(1)
	slider:SetObeyStepOnDrag(true)
	slider.Low:SetText(minimum .. "%")
	slider.High:SetText(maximum .. "%")
	local preview = Healium_AddSpellSizePreview(parent, isHeader)
	preview:SetPoint("LEFT", slider, "RIGHT", 15, 0)
	local function ShowValue(value)
		slider.Text:SetText(label .. " " .. value .. "%")
	end
	local value = Healium[key] or initial
	slider:SetValue(value)
	ShowValue(value)
	slider:SetScript("OnValueChanged", function(_, newValue)
		newValue = math.floor(newValue + 0.5)
		Healium[key] = newValue
		ShowValue(newValue)
		Healium_UpdateSpellVisualSizes()
	end)
	return slider
end

-- A self-contained RGB editor avoids client-specific ColorPickerFrame callback
-- behavior. Nothing is written until Apply; Cancel never changes saved colors.
local colorEditor
local function OpenHealiumColorEditor(title, color, apply)
	if not colorEditor then
		local editor = CreateFrame("Frame", "BabasHealiumColorEditor", UIParent, "BackdropTemplate")
		colorEditor = editor
		editor:SetSize(340, 265)
		editor:SetPoint("CENTER")
		editor:SetFrameStrata("DIALOG")
		editor:EnableMouse(true)
		editor:SetBackdrop({bgFile="Interface/Tooltips/UI-Tooltip-Background", edgeFile="Interface/Tooltips/UI-Tooltip-Border", edgeSize=14, insets={left=4,right=4,top=4,bottom=4}})
		editor:SetBackdropColor(.06,.06,.09,.98)
		editor:SetBackdropBorderColor(.65,.65,.65,1)
		editor.title = editor:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
		editor.title:SetPoint("TOP",0,-16)
		editor.preview = editor:CreateTexture(nil,"ARTWORK")
		editor.preview:SetPoint("TOP",0,-44)
		editor.preview:SetSize(280,24)
		editor.sliders = {}
		local hex = CreateFrame("EditBox",nil,editor,"InputBoxTemplate")
		hex:SetSize(100,24)
		hex:SetPoint("BOTTOM",0,53)
		hex:SetAutoFocus(false)
		hex:SetMaxLetters(7)
		editor.hex=hex
		local function update()
			local rgb={}
			for i,slider in ipairs(editor.sliders) do
				rgb[i]=math.floor(slider:GetValue()+.5)
				slider.Text:SetText(({"Red","Green","Blue"})[i]..": "..rgb[i])
			end
			if #rgb ~= 3 then return end
			editor.preview:SetColorTexture(rgb[1]/255,rgb[2]/255,rgb[3]/255,1)
			if not editor.settingHex then hex:SetText(string.format("#%02X%02X%02X",unpack(rgb))) end
		end
		for i=1,3 do
			local slider=CreateSliderFrame(nil,editor)
			slider:SetSize(275,14)
			slider:SetPoint("TOP",0,-91-(i-1)*35)
			slider:SetMinMaxValues(0,255)
			slider:SetValueStep(1)
			slider:SetObeyStepOnDrag(true)
			editor.sliders[i]=slider
			slider:SetScript("OnValueChanged",update)
		end
		local function parseHex()
			local value=hex:GetText():gsub("^#","")
			if #value~=6 or not value:match("^%x+$") then return nil end
			return {tonumber(value:sub(1,2),16)/255,tonumber(value:sub(3,4),16)/255,tonumber(value:sub(5,6),16)/255}
		end
		hex:SetScript("OnTextChanged",function(_,userInput)
			if not userInput then return end
			local rgb=parseHex()
			if not rgb then return end
			editor.settingHex=true
			for i,slider in ipairs(editor.sliders) do slider:SetValue(rgb[i]*255) end
			editor.settingHex=false
		end)
		hex:SetScript("OnEscapePressed",function() editor:Hide() end)
		local accept=CreateFrame("Button",nil,editor,"UIPanelButtonTemplate")
		accept:SetSize(120,25); accept:SetPoint("BOTTOMLEFT",30,15); accept:SetText("Apply")
		accept:SetScript("OnClick",function()
			local rgb=parseHex()
			if not rgb then
				Healium_Warn("Enter a valid six-digit hex color, such as #AABBCC.")
				return
			end
			local callback=editor.apply
			editor:Hide()
			if callback then callback(rgb); Healium_RefreshDotColors() end
		end)
		local cancel=CreateFrame("Button",nil,editor,"UIPanelButtonTemplate")
		cancel:SetSize(120,25); cancel:SetPoint("BOTTOMRIGHT",-30,15); cancel:SetText("Cancel")
		cancel:SetScript("OnClick",function() editor:Hide() end)
		editor:SetScript("OnHide",function() editor.apply=nil; hex:ClearFocus() end)
		editor.update=update
		editor:Hide()
	end
	colorEditor.apply=apply
	colorEditor.title:SetText(title)
	for i,slider in ipairs(colorEditor.sliders) do slider:SetValue(math.floor(color[i]*255+.5)) end
	colorEditor.update()
	colorEditor:Show()
end

local function CreatePartyColorsPage(page)
	local title=page:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
	title:SetPoint("TOPLEFT",12,-12); title:SetText("Party Colors")
	local desc=page:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
	desc:SetPoint("TOPLEFT",12,-38); desc:SetWidth(430); desc:SetJustifyH("LEFT")
	desc:SetText("Your own row uses the Spell Columns theme. Other party members get class palettes with alternate hues for duplicate classes. Click Start or End to customize; right-click to restore that endpoint. Health bars match the gradient midpoint.")
	local rows={}
	for i=1,4 do
		local unit="party"..i
		local row=CreateFrame("Frame",nil,page)
		row:SetSize(430,56); row:SetPoint("TOPLEFT",12,-112-(i-1)*63)
		row.name=row:CreateFontString(nil,"OVERLAY","GameFontNormal")
		row.name:SetPoint("TOPLEFT",0,0); row.name:SetWidth(420); row.name:SetJustifyH("LEFT")
		row.chips={}; row.buttons={}
		for j,label in ipairs({"Start","End"}) do
			local endpoint=j
			local button=CreateFrame("Button",nil,row,"UIPanelButtonTemplate")
			button:SetSize(100,25); button:SetPoint("BOTTOMLEFT",(j-1)*108,3); button:SetText("    "..label)
			local chip=button:CreateTexture(nil,"OVERLAY")
			chip:SetSize(15,15); chip:SetPoint("LEFT",9,0); chip:SetTexture("Interface/AddOns/BabasHealium/retail/HealiumCircle.tga")
			row.chips[j]=chip; row.buttons[j]=button
			button:RegisterForClicks("LeftButtonUp","RightButtonUp")
			button:SetScript("OnClick",function(_,mouse)
				local member=Healium_GetPartyMember(unit)
				if not member or not member.key then return end
				local key=member.key
				if mouse=="RightButton" then
					Healium_SetPartyEndpoint(key,endpoint,nil); Healium_RefreshDotColors(); return
				end
				OpenHealiumColorEditor((member.name or unit).." - "..label,Healium_GetPartyEndpoint(member,endpoint),function(rgb)
					Healium_SetPartyEndpoint(key,endpoint,rgb)
				end)
			end)
		end
		row.health=row:CreateTexture(nil,"ARTWORK")
		row.health:SetPoint("BOTTOMLEFT",222,8); row.health:SetSize(92,14)
		local reset=CreateFrame("Button",nil,row,"UIPanelButtonTemplate")
		reset:SetSize(86,25); reset:SetPoint("BOTTOMLEFT",324,3); reset:SetText("Reset")
		reset:SetScript("OnClick",function()
			local member=Healium_GetPartyMember(unit)
			if member and member.key then
				Healium_GetAppearance().PartyColors[member.key]=nil
				Healium_RefreshDotColors()
			end
		end)
		row.reset=reset; rows[i]=row
	end
	function Healium_RefreshPartyColorSettings()
		for i,row in ipairs(rows) do
			local member=Healium_GetPartyMember("party"..i)
			if member then
				local name=member.name or ("Party member "..i)
				if member.realm and member.realm~="" then name=name.."-"..member.realm end
				local custom=member.key and Healium_GetAppearance().PartyColors[member.key]
				row.name:SetText(name.."  ("..(member.class or "Unknown")..")"..(custom and " - custom" or ""))
				for j,chip in ipairs(row.chips) do chip:SetVertexColor(unpack(Healium_GetPartyEndpoint(member,j))) end
				local r,g,b=Healium_GetUnitPaletteColor("party"..i)
				row.health:SetColorTexture(r,g,b,1)
			else
				row.name:SetText("Party slot "..i.." - empty")
				for _,chip in ipairs(row.chips) do chip:SetVertexColor(.22,.22,.22) end
				row.health:SetColorTexture(.15,.15,.15,1)
			end
			for _,button in ipairs(row.buttons) do button:SetEnabled(member and member.key~=nil or false) end
			row.reset:SetEnabled(member and member.key~=nil or false)
		end
	end
	page:SetScript("OnShow",function() Healium_RefreshPartyRoster(); Healium_RefreshDotColors() end)
	Healium_RefreshPartyColorSettings()
end

function Healium_CreateConfigPanel(Class, Version)
	configPanelReady = false
	local Profile = Healium_GetProfile()
	
	local panel = CreateFrame("Frame", nil, UIParent)
	Healium_ConfigPanel = panel
	panel.name = Healium_AddonName
	panel.okay = function (frame)frame.originalValue = MY_VARIABLE end    -- [[ When the player clicks okay, set the original value to the current setting ]] --
	panel.cancel = function (frame) MY_VARIABLE = frame.originalValue end    -- [[ When the player clicks cancel, set the current setting to the original value ]] --
	
	local layout
	Healium_ConfigPanel_Category, layout = Settings.RegisterCanvasLayoutCategory(panel, panel.name);
	--Healium_ConfigPanel_CategoryID = Healium_ConfigPanel_Category:GetID()
	Settings.RegisterAddOnCategory(Healium_ConfigPanel_Category);
	local spellsPage = AddSettingsPage(Healium_ConfigPanel_Category, "Spell Columns", "SpellSettings", 730)
	CreatePartyColorsPage(AddSettingsPage(Healium_ConfigPanel_Category, "Party Colors", "PartyColors", 410))
	local framesPage = AddSettingsPage(Healium_ConfigPanel_Category, "Visible Frames", "FrameSettings", 580)
	Healium_CreateKeybindSettings(AddSettingsPage(Healium_ConfigPanel_Category, "Healer Keybinds", "KeySettings", 600))
	local aurasPage = AddSettingsPage(Healium_ConfigPanel_Category, "Auras and Dispels", "AuraSettings", 285)
	local updatesPage = AddSettingsPage(Healium_ConfigPanel_Category, "Range and Cooldowns", "UpdateSettings", 200)
	CreateProfilesPanel(Healium_ConfigPanel_Category)
	CreateFrameLayoutsPanel(Healium_ConfigPanel_Category)


	local scrollframe = CreateFrame("ScrollFrame", "HealiumPanelScrollFrame", panel, "UIPanelScrollFrameTemplate") 
	scrollframe:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -25)
	scrollframe:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -25,0)	
	scrollframe:Show()
	
    scrollframe.scrollbar = _G["HealiumPanelScrollFrameScrollBar"]   
	
	if (BackdropTemplateMixin) then 
		Mixin(scrollframe.scrollbar, BackdropTemplateMixin)
	end

    scrollframe.scrollbar:SetBackdrop({   
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",   
        edgeSize = 8,   
        tileSize = 32,   
        insets = { left = 0, right =0, top =5, bottom = 5 }})   
	
	
	local scrollchild = CreateFrame("Frame", "$parentScrollChild", scrollframe)
	scrollframe:SetScrollChild(scrollchild)	
	scrollchild:SetSize(460, 625) 
	scrollchild:SetPoint("TOPRIGHT", -30, 0)
	scrollchild:Show()
	
	-- Title text
	local TitleText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalLarge")
	TitleText:SetJustifyH("LEFT")
	TitleText:SetPoint("TOPLEFT", 10, -10)
	TitleText:SetText(Healium_AddonColoredName .. Version)
	-- Title subtext
	local TitleSubText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalSmall")
	TitleSubText:SetJustifyH("LEFT")
	TitleSubText:SetPoint("TOPLEFT", 10, -30)
	TitleSubText:SetText("Appearance and interaction settings")
	TitleSubText:SetTextColor(1,1,1,1) 
  
	-- Create the Class Icon 
  	local HealiumClassIcon = CreateFrame("Frame", "HealiumClassIcon", scrollchild)
	HealiumClassIcon:SetPoint("TOPRIGHT", scrollframe, -35, 0)
	HealiumClassIconTexture = HealiumClassIcon:CreateTexture(nil, "BACKGROUND")
	HealiumClassIconTexture:SetAllPoints()
	HealiumClassIconTexture:SetTexture("Interface/Glues/CHARACTERCREATE/UI-CHARACTERCREATE-CLASSES")
	local coords = CLASS_ICON_TCOORDS[Class];
	HealiumClassIconTexture:SetTexCoord(coords[1], coords[2], coords[3], coords[4]);	
	HealiumClassIcon:SetHeight(60)
	HealiumClassIcon:SetWidth(60)
	HealiumClassIcon.Text = HealiumClassIcon:CreateFontString(nil, "OVERLAY","GameFontNormalLarge")
	HealiumClassIcon.Text:SetText(strupper(Class))
	HealiumClassIcon.Text:SetPoint("CENTER",0,-38)
	HealiumClassIcon.Text:SetTextColor(1,1,0.2,1)

 	
	-- ToolTips Check Button
    local TooltipsCheck = CreateFrame("CheckButton","$parentShowTooltipCheckButton",scrollchild,"ChatConfigCheckButtonTemplate")
	TooltipsCheck:SetPoint("TOPLEFT",5,-70)	
    
    TooltipsCheck.Text = TooltipsCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
	TooltipsCheck.Text:SetPoint("LEFT", TooltipsCheck, "RIGHT", 0)
    TooltipsCheck.Text:SetText("Show Button ToolTips")
	
    TooltipsCheck:SetScript("OnClick", TooltipsCheck_OnClick)
	TooltipsCheck.tooltipText = "Shows spell tooltips when hovering the mouse over the " .. Healium_AddonColoredName .. " buttons."

	-- ShowMana Check Button
	local ShowManaCheck = CreateCheck("$parentShowManaCheckButton",scrollchild,TooltipsCheck, "Shows the unit's mana.", "Show Mana")
	ShowManaCheck:SetScript("OnClick", ShowManaCheck_OnClick)
	
	-- Percentage Check button
	local PercentageCheck = CreateCheck("$parentShowPercentageCheckButton", scrollchild, ShowManaCheck,
		"Shows the unit's health as a percentage on the right side of the health bar.", "Show Health Percentage")
	PercentageCheck:SetScript("OnClick", PercentageCheck_OnClick)

	-- ClassColor Check button
	local ClassColorCheck = CreateCheck("$parentClassColorCheckButton",scrollchild,PercentageCheck,
	"Party and self always use their palettes. This option colors other frames by class rather than green.", "Class Colors (other frames)")
    ClassColorCheck:SetScript("OnClick", ClassColorCheck_OnClick)

	-- Opaque healthbar background check button
	local OpaqueHealthbarBackgroundCheck = CreateCheck("$parentOpaqueHealthbarBackgroundCheckButton", scrollchild, ClassColorCheck,
		"Displays a solid dark background behind the healthbar, making missing health and player names easier to see.", "Opaque Healthbar Background")
	OpaqueHealthbarBackgroundCheck:SetScript("OnClick", OpaqueHealthbarBackgroundCheck_OnClick)
	
	-- Hide Close Check button
	local HideCloseButtonCheck = CreateCheck("$parentHideCloseCheckButton",scrollchild,OpaqueHealthbarBackgroundCheck,
		"Hides the X (close) button on the upper-right of the " .. Healium_AddonColoredName ..	" caption bar.", "Hide Close Buttons")		
	HideCloseButtonCheck:SetScript("OnClick", HideCloseButtonCheck_OnClick)	

	-- Hide Captions Check button
	local HideCaptionsCheck = CreateCheck("$parentHideCaptionsCheckButton",scrollchild,HideCloseButtonCheck,
		"Automatically hides the caption bar of " .. Healium_AddonColoredName .. " frames when the mouse leaves the caption.", "Hide Captions")		
	HideCaptionsCheck:SetScript("OnClick", HideCaptionsCheck_OnClick)	
	
	-- Lock Frame Positions Check button
	local LockFramePositionsCheck = CreateCheck("$parentLockFramePositionsCheckButton",scrollchild,HideCaptionsCheck, "Prevents dragging of any " .. Healium_AddonColoredName .. " frames.", "Lock Frame Positions")		
	LockFramePositionsCheck:SetScript("OnClick", LockFramePositionsCheck_OnClick)	
	
	-- Enable Clique check button
	local EnableCliqueCheck = CreateCheck("$parentEnableCliqueCheckButton",scrollchild,LockFramePositionsCheck,
		"Allows use of the Clique addon on the healthbar.  Clique will override the ability to LeftClick to target the unit unless you configure Clique to do that, which it can.", "Enable Clique Support")		
	EnableCliqueCheck:SetScript("OnClick", EnableCliqueCheck_OnClick)	
	
	-- Show Threat check button
	local ShowThreatCheck = CreateCheck("$parentShowThreatCheckButton",scrollchild,EnableCliqueCheck,	"Shows a threat indicator that displays if the unit has threat on any mob.", "Show Threat")	
	ShowThreatCheck:SetScript("OnClick", ShowThreatCheck_OnClick)	

	-- Show Role check button
	local ShowRoleCheck	= CreateCheck("$parentShowRoleCheckButton",scrollchild,ShowThreatCheck,
		"Shows unit's role icon (healer, tank, damage) when in random dungeons.  Will override Health Percentage text when unit is assigned a role.", "Show Role Icons")
	ShowRoleCheck:SetScript("OnClick", ShowRoleCheck_OnClick)	

	-- Show Incoming Heals check button
	local ShowIncomingHealsCheck = CreateCheck("$parentShowIncomingHealsCheckButton",scrollchild,ShowRoleCheck,
		"Shows incoming heals as a dark green bar extending from the unit's current health.", "Show Incoming Heals")
	ShowIncomingHealsCheck:SetScript("OnClick", ShowIncomingHealsCheck_OnClick)

	-- Show Raid Icons check button
	local ShowRaidIconsCheck = CreateCheck("$parentShowRaidIconsCheckButton",scrollchild,ShowIncomingHealsCheck, "Shows the raid icon assigned to this unit.", "Show Raid Icons")
	ShowRaidIconsCheck:SetScript("OnClick", ShowRaidIconsCheck_OnClick)	
	
	-- Uppercase names check button
	local UppercaseNamesCheck = CreateCheck("$parentShowUppercaseNamesCheckButton",scrollchild,ShowRaidIconsCheck, "Shows names in UPPERCASE text.", "UPPERCASE names")
	UppercaseNamesCheck:SetScript("OnClick", UppercaseNamesCheck_OnClick)

	-- Show minimap button check
	local ShowMinimapButtonCheck = CreateCheck("$parentShowMinimapButtonCheckButton",scrollchild,UppercaseNamesCheck, "Shows the Minimap button", "Show Minimap button")
	ShowMinimapButtonCheck:SetScript("OnClick", ShowMinimapButtonCheck_OnClick)

	local generalPage = scrollchild
	scrollchild = framesPage
	PartyFrameOrderDropDown = CreateFrame("Frame", "$parentPartyFrameOrderDropDown", scrollchild, "Lib_UIDropDownMenuTemplate")
	PartyFrameOrderDropDown:SetPoint("TOPLEFT", 138, -47)
	Lib_UIDropDownMenu_SetWidth(PartyFrameOrderDropDown, 150)
	PartyFrameOrderDropDown.Text = PartyFrameOrderDropDown:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	PartyFrameOrderDropDown.Text:SetPoint("RIGHT", PartyFrameOrderDropDown, "LEFT", -5, 0)
	PartyFrameOrderDropDown.Text:SetText("Party Frame Order")
	PartyFrameOrderDropDown.tooltipText = "Controls ordering only in the Party frame."
	Lib_UIDropDownMenu_Initialize(PartyFrameOrderDropDown, PartyFrameOrderDropDown_Init)
	
	scrollchild = spellsPage
	
	-- Dropdown menus
	local ButtonConfigTitleText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalLarge")
	ButtonConfigTitleText:SetJustifyH("LEFT")
	ButtonConfigTitleText:SetPoint("TOPLEFT", 10, -10)
	ButtonConfigTitleText:SetText("Spell Columns")	
	
	local ButtonConfigTitleSubText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalSmall")
	ButtonConfigTitleSubText:SetJustifyH("LEFT")
	ButtonConfigTitleSubText:SetPoint("TOPLEFT", ButtonConfigTitleText, "BOTTOMLEFT", 0, 0)
	ButtonConfigTitleSubText:SetText("Choose a learned spell and rank, or drag a spell from your spellbook.")
	ButtonConfigTitleSubText:SetTextColor(1, 1, 1)

	AddSpellSizeSlider(spellsPage, "Header icon size", "SpellHeaderSize", 50, 20, 100, -130, true)
	AddSpellSizeSlider(spellsPage, "Colored dot size", "SpellDotSize", 30, 10, 100, -187, false)

	local themeMenu = CreateFrame("DropdownButton", nil, spellsPage, "WowStyle1DropdownTemplate")
	themeMenu:SetSize(170, 24)
	themeMenu:SetPoint("TOPLEFT", 84, -225)
	local themeLabel = spellsPage:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	themeLabel:SetPoint("RIGHT", themeMenu, "LEFT", -10, 0)
	themeLabel:SetText("My theme")
	themeMenu:SetupMenu(function(_, root)
		for _, theme in ipairs({"Holy", "Discipline", "Shadow", "Custom"}) do
			root:CreateRadio(theme, function(value) return (Healium_GetAppearance().DotTheme or "Holy") == value end,
				function(value) Healium_GetAppearance().DotTheme = value; Healium_RefreshDotColors() end, theme)
		end
	end)
	local swatches = {}
	local endpoints = {}
	for index, title in ipairs({"Start", "End"}) do
		local endpoint = index
		local button = CreateFrame("Button", nil, spellsPage)
		button:SetSize(62, 24)
		button:SetPoint("LEFT", themeMenu, "RIGHT", 12 + (index - 1) * 67, 0)
		local chip = button:CreateTexture(nil, "ARTWORK")
		chip:SetSize(16, 16)
		chip:SetPoint("LEFT")
		chip:SetTexture("Interface/AddOns/BabasHealium/retail/HealiumCircle.tga")
		endpoints[index] = chip
		chip:SetVertexColor(unpack(Healium_GetThemeEndpoint(Healium_GetAppearance().DotTheme or "Holy", index)))
		local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		label:SetPoint("LEFT", chip, "RIGHT", 4, 0)
		label:SetText(title)
		button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		button:SetScript("OnClick", function(_, mouse)
			local theme = Healium_GetAppearance().DotTheme or "Holy"
			local function Apply(color)
				local all=Healium_GetAppearance().DotThemeEndpoints
				all[theme]=all[theme] or {}
				all[theme][endpoint]=color
			end
			if mouse == "RightButton" then Apply(nil); Healium_RefreshDotColors(); return end
			OpenHealiumColorEditor(theme.." - "..title,Healium_GetThemeEndpoint(theme,endpoint),Apply)
		end)
	end
	function Healium_RefreshDotSwatches()
		themeMenu:Update()
		for index, chip in ipairs(endpoints) do
			chip:SetVertexColor(unpack(Healium_GetThemeEndpoint(Healium_GetAppearance().DotTheme or "Holy", index)))
		end
		for index, texture in ipairs(swatches) do texture:SetVertexColor(Healium_GetDotColor(index)) end
	end
	for i = 1, Healium_MaxButtons do
		local column = i
		local dropdown = CreateSpellDropdown(spellsPage, i)
		dropdown:SetPoint("TOPLEFT", 84, -264 - (i - 1) * 29)
		local swatch = CreateFrame("Button", nil, spellsPage)
		swatch:SetPoint("LEFT", dropdown, "RIGHT", 7, 0)
		swatch:SetSize(24, 24)
		local chip = swatch:CreateTexture(nil, "ARTWORK")
		chip:SetPoint("CENTER")
		chip:SetSize(16, 16)
		chip:SetTexture("Interface/AddOns/BabasHealium/retail/HealiumCircle.tga")
		swatches[i] = chip
		chip:SetVertexColor(Healium_GetDotColor(i))
		swatch:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		swatch:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText("Column " .. column .. " dot color")
			GameTooltip:AddLine("Click to customize. Right-click to restore the theme color.")
			GameTooltip:Show()
		end)
		swatch:SetScript("OnLeave", function() GameTooltip:Hide() end)
		swatch:SetScript("OnClick", function(_, mouse)
			local theme = Healium_GetAppearance().DotTheme or "Holy"
			local function Apply(color)
				local all=Healium_GetAppearance().DotColors
				all[theme]=all[theme] or {}
				all[theme][column]=color
			end
			if mouse=="RightButton" then Apply(nil); Healium_RefreshDotColors(); return end
			OpenHealiumColorEditor(theme.." - Column "..column,{Healium_GetDotColor(column)},Apply)
		end)
		local direct = CreateFrame("CheckButton", nil, spellsPage, "UICheckButtonTemplate")
		direct:SetSize(22, 22)
		direct:SetPoint("LEFT", swatch, "RIGHT", 3, 0)
		local directLabel = direct:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		directLabel:SetPoint("LEFT", direct, "RIGHT", 1, 0)
		directLabel:SetText("Cast directly")
		local function RefreshDirect()
			local p = Healium_GetProfile()
			local name = p.SpellNames[column]
			local isSpell = name and (not p.SpellTypes[column] or p.SpellTypes[column] == Healium_Type_Spell)
			direct:SetEnabled(isSpell and true or false)
			direct:SetChecked(isSpell and Healium_IsDirectSpell(name) or false)
		end
		direct:SetScript("OnShow", RefreshDirect)
		direct:SetScript("OnClick", function(self)
			if InCombatLockdown() then RefreshDirect(); return end
			local name = Healium_GetProfile().SpellNames[column]
			if not name then return end
			Healium.DirectSpellOverrides = Healium.DirectSpellOverrides or {}
			Healium.DirectSpellOverrides[name] = self:GetChecked() and true or false
			Healium_UpdateButtonAttributes()
			Healium_Update_ConfigPanel()
		end)
		dropdown.RefreshDirect = RefreshDirect
		HealiumDropDown[i] = dropdown
	end

	-- Slider for controlling how many buttons to show
    HealiumMaxButtonSlider = CreateSliderFrame("$parentMaxButtonSlider",scrollchild)
    HealiumMaxButtonSlider:SetWidth(128)
    HealiumMaxButtonSlider:SetHeight(16)
          
    HealiumMaxButtonSlider:SetPoint("TOPLEFT", 20, -74)
      
    HealiumMaxButtonSlider:SetMinMaxValues(0,Healium_MaxButtons)
--	HealiumMaxButtonSlider:SetStepsPerPage(1)	
    HealiumMaxButtonSlider:SetValueStep(1)
    HealiumMaxButtonSlider:SetValue(Healium_GetProfile().ButtonCount)
	HealiumMaxButtonSlider.tooltipText = "How many " .. Healium_AddonColoredName .. " buttons to show."
      
    HealiumMaxButtonSlider.Text = HealiumMaxButtonSlider:CreateFontString(nil, "BACKGROUND","GameFontNormalLarge")
    HealiumMaxButtonSlider.Text:SetPoint("CENTER", 0, 17)
    HealiumMaxButtonSlider.Text:SetText("Show |cFFFFFFFF"..HealiumMaxButtonSlider:GetValue().. "|r Buttons")
      
	HealiumMaxButtonSlider.Low:SetText("0")
	HealiumMaxButtonSlider.High:SetText(Healium_MaxButtons)
    --_G[HealiumMaxButtonSlider:GetName().."Low"]:SetText("0")
    --_G[HealiumMaxButtonSlider:GetName().."High"]:SetText(Healium_MaxButtons)
      
    HealiumMaxButtonSlider:SetScript("OnValueChanged",MaxButtonSlider_Update)
    HealiumMaxButtonSlider:Show()
  
	scrollchild = generalPage
    -- Slider for Scaling
    local ScaleSlider = CreateSliderFrame("HealiumScaleSlider",scrollchild)
    ScaleSlider:SetWidth(100)
    ScaleSlider:SetHeight(16)
    
	ScaleSlider.Low:SetText("Small")
	ScaleSlider.High:SetText("Large")
    --_G[ScaleSlider:GetName().."Low"]:SetText("Small")
    --_G[ScaleSlider:GetName().."High"]:SetText("Large")
    
    ScaleSlider:SetMinMaxValues(0.6,5.0)
    ScaleSlider:SetValueStep(0.1)
    ScaleSlider:SetValue(Healium.Scale)
    
    ScaleSlider:SetPoint("TOPLEFT", ShowMinimapButtonCheck, "BOTTOMLEFT", 15, -28)
    
    ScaleSlider.Text = ScaleSlider:CreateFontString(nil, "BACKGROUND","GameFontNormalLarge")
    ScaleSlider.Text:SetPoint("CENTER", -5, 17)
    ScaleSlider.Text:SetText("Scale: |cFFFFFFFF".. format("%.1f",ScaleSlider:GetValue()))
 
    ScaleSlider:SetScript("OnValueChanged", ScaleSlider_OnValueChanged)
	ScaleSlider.tooltipText = "Sets the scale of all " .. Healium_AddonColoredName .. " frames."

	scrollchild = framesPage
	-- Show Frames Settings
	local ShowFramesTitleText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalLarge")
	ShowFramesTitleText:SetJustifyH("LEFT")
	ShowFramesTitleText:SetPoint("TOPLEFT", 10, -10)
	ShowFramesTitleText:SetText("Show Frames")	
	
	local ShowFramesTitleSubText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalSmall")
	ShowFramesTitleSubText:SetJustifyH("LEFT")
	ShowFramesTitleSubText:SetPoint("TOPLEFT", ShowFramesTitleText, "BOTTOMLEFT", 0, 0)
	ShowFramesTitleSubText:SetText("Check each frame to show.")
	ShowFramesTitleSubText:SetTextColor(1,1,1,1) 
	
	-- Show Party Check
    Healium_ShowPartyCheck = CreateFrame("CheckButton","$parentShowPartyCheckButton",scrollchild,"ChatConfigCheckButtonTemplate")
    Healium_ShowPartyCheck:SetPoint("TOPLEFT", 10, -84)
	Healium_ShowPartyCheck.tooltipText = "Shows the Party " .. Healium_AddonColoredName .. " frame."
    Healium_ShowPartyCheck.Text = Healium_ShowPartyCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
    Healium_ShowPartyCheck.Text:SetPoint("LEFT", Healium_ShowPartyCheck, "RIGHT", 0)
    Healium_ShowPartyCheck.Text:SetText("Party")
    
    Healium_ShowPartyCheck:SetScript("OnClick",function()
        Healium.ShowPartyFrame = Healium_ShowPartyCheck:GetChecked() or false
		Healium_ShowHidePartyFrame()
    end)

	-- Show Pets Check
	Healium_ShowPetsCheck = CreateCheck("$parentShowPetsCheckButton",scrollchild,Healium_ShowPartyCheck, "Shows the Pets " .. Healium_AddonColoredName .. " frame.", "Pets")
    
    Healium_ShowPetsCheck:SetScript("OnClick",function()
        Healium.ShowPetsFrame = Healium_ShowPetsCheck:GetChecked() or false
		Healium_ShowHidePetsFrame()
    end)

	-- Show Me Check
	Healium_ShowMeCheck = CreateCheck("$parentShowMeCheckButton",scrollchild,Healium_ShowPetsCheck, "Shows the Me " .. Healium_AddonColoredName .. " frame.", "Me")
    
    Healium_ShowMeCheck:SetScript("OnClick",function()
        Healium.ShowMeFrame = Healium_ShowMeCheck:GetChecked() or false
		Healium_ShowHideMeFrame()
    end)
	
	-- Show Friends Check
	Healium_ShowFriendsCheck = CreateCheck("$parentShowFriendsCheckButton",scrollchild,Healium_ShowMeCheck, "Shows the Friends " .. Healium_AddonColoredName .. " frame.", "Friends")
    
    Healium_ShowFriendsCheck:SetScript("OnClick",function()
        Healium.ShowFriendsFrame = Healium_ShowFriendsCheck:GetChecked() or false
		Healium_ShowHideFriendsFrame()
    end)	
	
	-- Show Target Check
	Healium_ShowTargetCheck = CreateCheck("$parentShowTargetCheckButton",scrollchild,Healium_ShowFriendsCheck, "Shows the Target " .. Healium_AddonColoredName .. " frame.", "Target")
    
    Healium_ShowTargetCheck:SetScript("OnClick",function()
        Healium.ShowTargetFrame = Healium_ShowTargetCheck:GetChecked() or false
		Healium_ShowHideTargetFrame()
    end)		
	
	-- Show Focus Check
	Healium_ShowFocusCheck = CreateCheck("$parentShowFocusCheckButton",scrollchild,Healium_ShowTargetCheck, "Shows the Focus " .. Healium_AddonColoredName .. " frame.", "Focus")
	
	Healium_ShowFocusCheck:SetScript("OnClick",function()
		Healium.ShowFocusFrame = Healium_ShowFocusCheck:GetChecked() or false
		Healium_ShowHideFocusFrame()
	end)		

	
	-- Show Group 1 Check
	local Group1Parent = Healium_ShowFocusCheck
	Healium_ShowGroup1Check = CreateCheck("$parentShowGroup1CheckButton",scrollchild,Group1Parent, "Shows the Group 1 " .. Healium_AddonColoredName .. " frame.", "Group 1")
    
    Healium_ShowGroup1Check:SetScript("OnClick",function()
        Healium.ShowGroupFrames[1] = Healium_ShowGroup1Check:GetChecked() or false
		Healium_ShowHideGroupFrame(1)		
    end)	
	
	-- Show Group 2 Check
	Healium_ShowGroup2Check = CreateCheck("$parentShowGroup2CheckButton",scrollchild,Healium_ShowGroup1Check, "Shows the Group 2 " .. Healium_AddonColoredName .. " frame.", "Group 2")
    
    Healium_ShowGroup2Check:SetScript("OnClick",function()
        Healium.ShowGroupFrames[2] = Healium_ShowGroup2Check:GetChecked() or false
		Healium_ShowHideGroupFrame(2)
    end)		
	
	-- Show Group 3 Check
	Healium_ShowGroup3Check = CreateCheck("$parentShowGroup3CheckButton",scrollchild,Healium_ShowGroup2Check, "Shows the Group 3 " .. Healium_AddonColoredName .. " frame.", "Group 3")
    
    Healium_ShowGroup3Check:SetScript("OnClick",function()
        Healium.ShowGroupFrames[3] = Healium_ShowGroup3Check:GetChecked() or false
		Healium_ShowHideGroupFrame(3)		
    end)		

	-- Show Group 4 Check
	Healium_ShowGroup4Check = CreateCheck("$parentShowGroup4CheckButton",scrollchild,Healium_ShowGroup3Check, "Shows the Group 4 " .. Healium_AddonColoredName .. " frame.", "Group 4")
    
    Healium_ShowGroup4Check:SetScript("OnClick",function()
        Healium.ShowGroupFrames[4]= Healium_ShowGroup4Check:GetChecked() or false
		Healium_ShowHideGroupFrame(4)		
    end)			
	
	-- Show Group 5 Check
    Healium_ShowGroup5Check = CreateCheck("$parentShowGroup5CheckButton",scrollchild,Healium_ShowGroup4Check, "Shows the Group 5 " .. Healium_AddonColoredName .. " frame.", "Group 5")
    
    Healium_ShowGroup5Check:SetScript("OnClick",function()
        Healium.ShowGroupFrames[5] = Healium_ShowGroup5Check:GetChecked() or false
		Healium_ShowHideGroupFrame(5)
    end)		

	-- Show Group 6 Check
    Healium_ShowGroup6Check = CreateCheck("$parentShowGroup6CheckButton",scrollchild,Healium_ShowGroup5Check, "Shows the Group 6 " .. Healium_AddonColoredName .. " frame.", "Group 6")
    
    Healium_ShowGroup6Check:SetScript("OnClick",function()
        Healium.ShowGroupFrames[6] = Healium_ShowGroup6Check:GetChecked() or false
		Healium_ShowHideGroupFrame(6)
    end)	
	
	-- Show Group 7 Check
    Healium_ShowGroup7Check = CreateCheck("$parentShowGroup7CheckButton",scrollchild,Healium_ShowGroup6Check, "Shows the Group 7 " .. Healium_AddonColoredName .. " frame.", "Group 7")
    
    Healium_ShowGroup7Check:SetScript("OnClick",function()
        Healium.ShowGroupFrames[7] = Healium_ShowGroup7Check:GetChecked() or false
		Healium_ShowHideGroupFrame(7)		
    end)	
	
	-- Show Group 8 Check
    Healium_ShowGroup8Check = CreateCheck("$parentShowGroup8CheckButton",scrollchild,Healium_ShowGroup7Check, "Shows the Group 8 " .. Healium_AddonColoredName .. " frame.", "Group 8")
    
    Healium_ShowGroup8Check:SetScript("OnClick",function()
        Healium.ShowGroupFrames[8] = Healium_ShowGroup8Check:GetChecked() or false
		Healium_ShowHideGroupFrame(8)
    end)		
-- TODO DAMAGERS/HEALERS frame

	-- Show Damagers Check
    Healium_ShowDamagersCheck = CreateCheck("$parentShowDamagersCheckButton",scrollchild,Healium_ShowGroup8Check, "Shows the Damagers " .. Healium_AddonColoredName .. " frame.", "Damagers")
	
    Healium_ShowDamagersCheck:SetScript("OnClick",function()
        Healium.ShowDamagersFrame = Healium_ShowDamagersCheck:GetChecked() or false
		Healium_ShowHideDamagersFrame()
    end)			

	-- Show Healers Check
    Healium_ShowHealersCheck = CreateCheck("$parentShowHealersCheckButton",scrollchild,Healium_ShowDamagersCheck, "Shows the Healers " .. Healium_AddonColoredName .. " frame.", "Healers")
	
    Healium_ShowHealersCheck:SetScript("OnClick",function()
        Healium.ShowHealersFrame = Healium_ShowHealersCheck:GetChecked() or false
		Healium_ShowHideHealersFrame()
    end)				

	-- Show Tanks Check
    Healium_ShowTanksCheck = CreateCheck("$parentShowTanksCheckButton",scrollchild,Healium_ShowHealersCheck, "Shows the Tanks " .. Healium_AddonColoredName .. " frame.", "Tanks")
    
    Healium_ShowTanksCheck:SetScript("OnClick",function()
        Healium.ShowTanksFrame = Healium_ShowTanksCheck:GetChecked() or false
		Healium_ShowHideTanksFrame()
    end)			
	
	scrollchild = aurasPage
	-- Debuff Warnings
	local DebuffWarningsTitleText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalLarge")
	DebuffWarningsTitleText:SetJustifyH("LEFT")
	DebuffWarningsTitleText:SetPoint("TOPLEFT", 10, -10)
	DebuffWarningsTitleText:SetText("Debuff Warnings")
	
	local DebuffWarningsSubText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalSmall")
	DebuffWarningsSubText:SetJustifyH("LEFT")
	DebuffWarningsSubText:SetPoint("TOPLEFT", DebuffWarningsTitleText, "BOTTOMLEFT", 0, 0)
	DebuffWarningsSubText:SetText("Debuff warnings are visual indicators that|nnotify you when you can cure a debuff on a player.")
	DebuffWarningsSubText:SetTextColor(1,1,1,1) 

	
	-- Enable Debuffs check button
    local EnableDebuffsCheck = CreateFrame("CheckButton","$parentEnableDebuffsCheckButton",scrollchild,"ChatConfigCheckButtonTemplate")
	EnableDebuffsCheck.children = { }
    EnableDebuffsCheck:SetPoint("TOPLEFT", DebuffWarningsSubText, "BOTTOMLEFT", 0, -10)
    
    EnableDebuffsCheck.Text = EnableDebuffsCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
	EnableDebuffsCheck.Text:SetPoint("LEFT", EnableDebuffsCheck, "RIGHT", 0)
    EnableDebuffsCheck.Text:SetText("Enable Debuff Warnings")

	EnableDebuffsCheck:SetScript("OnClick", EnableDebuffsCheck_OnClick)	
	EnableDebuffsCheck.tooltipText = "Enables debuff warnings"

	-- Enable Debuff Healthbar coloring check button 
	local EnableDebufHealthbarColoringCheck	= CreateFrame("CheckButton","$parentEnableDebuffHealthbarColoringCheckButton",scrollchild,"ChatConfigCheckButtonTemplate")
    EnableDebufHealthbarColoringCheck:SetPoint("TOPLEFT", EnableDebuffsCheck, "BOTTOMLEFT", 20, 0)
    
    EnableDebufHealthbarColoringCheck.Text = EnableDebufHealthbarColoringCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
	EnableDebufHealthbarColoringCheck.Text:SetPoint("LEFT", EnableDebufHealthbarColoringCheck, "RIGHT", 0)
    EnableDebufHealthbarColoringCheck.Text:SetText("Healthbar Coloring")
	table.insert(EnableDebuffsCheck.children, EnableDebufHealthbarColoringCheck.Text)
	
	EnableDebufHealthbarColoringCheck:SetScript("OnClick", EnableDebuffHealthbarColoringCheck_OnClick)	
	EnableDebufHealthbarColoringCheck.tooltipText = "Enables coloring of the healthbar of a player that has a debuff which you can cure"
	
	
	-- Enable Debuff Healthbar highlighting check button
    local EnableDebuffHealthbarHighlightingCheck = CreateFrame("CheckButton","$parentEnableDebuffHealthbarHighlightingCheck",scrollchild,"ChatConfigCheckButtonTemplate")
    EnableDebuffHealthbarHighlightingCheck:SetPoint("TOPLEFT", EnableDebufHealthbarColoringCheck, "BOTTOMLEFT", 0, 0)
    
    EnableDebuffHealthbarHighlightingCheck.Text = EnableDebuffHealthbarHighlightingCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
	EnableDebuffHealthbarHighlightingCheck.Text:SetPoint("LEFT", EnableDebuffHealthbarHighlightingCheck, "RIGHT", 0)
    EnableDebuffHealthbarHighlightingCheck.Text:SetText("Healthbar Highlight Warning")
	table.insert(EnableDebuffsCheck.children, EnableDebuffHealthbarHighlightingCheck.Text)
	
	EnableDebuffHealthbarHighlightingCheck:SetScript("OnClick", EnableDebuffHealthbarHighlightingCheck_OnClick)	
	EnableDebuffHealthbarHighlightingCheck.tooltipText = "Enables highlighting of the healthbar of a player that has a debuff which you can cure"


	-- Enable Debuff Button highlighting check button
    local EnableDebuffButtonHighlightingCheck = CreateFrame("CheckButton","$parentEnableDebuffButtonHighlightingCheck",scrollchild,"ChatConfigCheckButtonTemplate")
    EnableDebuffButtonHighlightingCheck:SetPoint("TOPLEFT", EnableDebuffHealthbarHighlightingCheck, "BOTTOMLEFT", 0, 0)
    
    EnableDebuffButtonHighlightingCheck.Text = EnableDebuffButtonHighlightingCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
	EnableDebuffButtonHighlightingCheck.Text:SetPoint("LEFT", EnableDebuffButtonHighlightingCheck, "RIGHT", 0)
    EnableDebuffButtonHighlightingCheck.Text:SetText("Button Highlight Warning")
	table.insert(EnableDebuffsCheck.children, EnableDebuffButtonHighlightingCheck.Text)
	
	EnableDebuffButtonHighlightingCheck:SetScript("OnClick", EnableDebuffButtonHighlightingCheck_OnClick)	
	EnableDebuffButtonHighlightingCheck.tooltipText = "Enables highlighting of buttons which have been assigned a spell that can cure a debuff on a player"

	local ShowDebuffIconCheck = CreateFrame("CheckButton", "$parentShowDebuffIconCheck", scrollchild, "ChatConfigCheckButtonTemplate")
	ShowDebuffIconCheck:SetPoint("TOPLEFT", EnableDebuffButtonHighlightingCheck, "BOTTOMLEFT", 0, 0)
	ShowDebuffIconCheck.Text = ShowDebuffIconCheck:CreateFontString(nil, "BACKGROUND", "GameFontNormal")
	ShowDebuffIconCheck.Text:SetPoint("LEFT", ShowDebuffIconCheck, "RIGHT", 0)
	ShowDebuffIconCheck.Text:SetText("Show Debuff Icon")
	table.insert(EnableDebuffsCheck.children, ShowDebuffIconCheck.Text)
	ShowDebuffIconCheck:SetScript("OnClick", ShowDebuffIconCheck_OnClick)
	ShowDebuffIconCheck.tooltipText = "Shows a Blizzard-managed debuff icon over each configured cure button that can remove it"

	-- CPU Intensive Settings text
	scrollchild = updatesPage
	local UpdatingTitleText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalLarge")
	UpdatingTitleText:SetJustifyH("LEFT")
	UpdatingTitleText:SetPoint("TOPLEFT", 10, -10)
	UpdatingTitleText:SetText("CPU Intensive Settings")

	local UpdatingTitleSubText = scrollchild:CreateFontString(nil, "OVERLAY","GameFontNormalSmall")
	UpdatingTitleSubText:SetJustifyH("LEFT")
	UpdatingTitleSubText:SetPoint("TOPLEFT", UpdatingTitleText, "BOTTOMLEFT", 0, 0)
	UpdatingTitleSubText:SetText("Enabling these settings may cause extra lag.")
	UpdatingTitleSubText:SetTextColor(1,1,1,1) 
	
    -- EnableColldowns Check Button
    local EnableCooldownsCheck = CreateFrame("CheckButton","$parentEnableCooldownsCheckButton",scrollchild,"ChatConfigCheckButtonTemplate")
    EnableCooldownsCheck:SetPoint("TOPLEFT", UpdatingTitleSubText, "BOTTOMLEFT", 0, -10)
    EnableCooldownsCheck.tooltipText = "Enables cooldown animations on the " .. Healium_AddonColoredName .. " buttons."
	
    EnableCooldownsCheck.Text = EnableCooldownsCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
    EnableCooldownsCheck.Text:SetPoint("LEFT", EnableCooldownsCheck, "RIGHT", 0)
    EnableCooldownsCheck.Text:SetText("Enable Cooldowns")
    EnableCooldownsCheck:SetScript("OnClick", EnableCooldownsCheck_OnClick)
	

	-- RangeCheck Check Button
    local RangeCheckCheck = CreateFrame("CheckButton","$parentRangeCheckButton",scrollchild,"ChatConfigCheckButtonTemplate")
    RangeCheckCheck:SetPoint("TOPLEFT",EnableCooldownsCheck, "BOTTOMLEFT", 0, 0)
    RangeCheckCheck.tooltipText = "Enables range checks on the " .. Healium_AddonColoredName .. " buttons."
	
    RangeCheckCheck.Text = RangeCheckCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
    RangeCheckCheck.Text:SetPoint("LEFT", RangeCheckCheck, "RIGHT", 0)
    RangeCheckCheck.Text:SetText("Enable Range Checks")
    RangeCheckCheck:SetScript("OnClick",RangeCheckCheck_OnClick)
	
	-- RangeCheck Slider
	local RangeCheckSlider = CreateSliderFrame("$parentRangeCheckSlider", scrollchild)
    RangeCheckSlider:SetWidth(180)
    RangeCheckSlider:SetHeight(16)
    
	RangeCheckSlider.Low:SetText("Slower\n(Less CPU)")
	RangeCheckSlider.High:SetText("Faster\n(More CPU)")
    --_G[RangeCheckSlider:GetName().."Low"]:SetText("Slower\n(Less CPU)")
    --_G[RangeCheckSlider:GetName().."High"]:SetText("Faster\n(More CPU)")
    
    RangeCheckSlider:SetMinMaxValues(.5,5.0)
    RangeCheckSlider:SetValueStep(0.1)
    RangeCheckSlider:SetValue(1.0/Healium.RangeCheckPeriod)
    
    RangeCheckSlider:SetPoint("TOPLEFT", RangeCheckCheck.Text, "TOPRIGHT", 15, 0)
    RangeCheckSlider.tooltipText = "Controls how often to do range checks.  The further to the right, the more often range checks are performed and the more CPU it will use."
	
    RangeCheckSlider.Text = RangeCheckSlider:CreateFontString(nil, "BACKGROUND","GameFontNormalSmall")
    RangeCheckSlider.Text:SetPoint("CENTER", -5, 17)
    UpdateRangeCheckSliderText(RangeCheckSlider)
    
    RangeCheckSlider:SetScript("OnValueChanged", RangeCheckSlider_OnValueChanged)
	
	
	scrollchild = aurasPage
	-- ShowBuffs check
	local ShowBuffsCheck = CreateFrame("CheckButton","$parentShowBuffsCheckButton",scrollchild,"ChatConfigCheckButtonTemplate")
    ShowBuffsCheck:SetPoint("TOPLEFT", EnableDebuffsCheck, "TOPLEFT", 0, -135)
    ShowBuffsCheck.tooltipText = "Shows the buffs and HOTs you have personally cast on the player to the left of the healthbar.  It will only show spells that are configured in " .. Healium_AddonColoredName .. "."
	
    ShowBuffsCheck.Text = ShowBuffsCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
    ShowBuffsCheck.Text:SetPoint("LEFT", ShowBuffsCheck, "RIGHT", 0)
    ShowBuffsCheck.Text:SetText("Show Buffs")
	ShowBuffsCheck:SetScript("OnClick", ShowBuffsCheck_OnClick);

	-- [Local edit 2026-11-19] ShowAllDebuffs check
	local ShowAllDebuffsCheck = CreateFrame("CheckButton","$parentShowAllDebuffsCheckButton",scrollchild,"ChatConfigCheckButtonTemplate")
	ShowAllDebuffsCheck:SetPoint("TOPLEFT",ShowBuffsCheck, "BOTTOMLEFT", 0, 0)
	ShowAllDebuffsCheck.tooltipText = "Shows every debuff on the player (curable or not) to the right of the heal buttons."
	ShowAllDebuffsCheck.Text = ShowAllDebuffsCheck:CreateFontString(nil, "BACKGROUND","GameFontNormal")
	ShowAllDebuffsCheck.Text:SetPoint("LEFT", ShowAllDebuffsCheck, "RIGHT", 0)
	ShowAllDebuffsCheck.Text:SetText("Show All Debuffs")
	ShowAllDebuffsCheck:SetScript("OnClick", function(self)
		Healium.ShowAllDebuffs = self:GetChecked() or false
		Healium_RefreshAuraContainers()
	end)


    scrollchild = generalPage
    -- About Frame
    local AboutTitle = CreateFrame("Frame","",scrollchild)
--    AboutTitle:SetFrameStrata("TOOLTIP")
    AboutTitle:SetWidth(160)
    AboutTitle:SetHeight(20)
    
    AboutTitle.Text = AboutTitle:CreateFontString(nil, "BACKGROUND","GameFontNormalLarge")
    AboutTitle.Text:SetPoint("TOPLEFT", ScaleSlider, "BOTTOMLEFT", -10, -35) -- [Local edit 2026-11-19] was ShowBuffsCheck
    AboutTitle.Text:SetText("About " .. Healium_AddonColoredName)
    
    local AboutFrame = CreateFrame("Frame","AboutHealium",scrollchild,BackdropTemplateMixin and "BackdropTemplate")
    AboutFrame:SetWidth(340)
    AboutFrame:SetHeight(80)
    AboutFrame:SetPoint("TOPLEFT", AboutTitle.Text, "BOTTOMLEFT", 0, 0)

    AboutFrame:SetBackdrop({bgFile = "",
    edgeFile = "Interface/Tooltips/UI-Tooltip-Border", 
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 }})

    AboutFrame.Text = AboutFrame:CreateFontString(nil, "BACKGROUND","GameFontNormal")
    AboutFrame.Text:SetWidth(330)
    AboutFrame.Text:SetJustifyH("LEFT")
    AboutFrame.Text:SetPoint("TOPLEFT", 7,-10)
    AboutFrame.Text:SetText(Healium_AddonColoredName .. Version .. " |cFFFFFFFFCreated by Engee of Durotan.|n|n|cFFFFFFFFOriginally based on FB Heal Box, which was created by Dourd of Argent Dawn EU.")

	UpdateSettingsControls = function()
	TooltipsCheck:SetChecked(Healium.ShowToolTips)		
	ShowManaCheck:SetChecked(Healium.ShowMana)
	PercentageCheck:SetChecked(Healium.ShowPercentage)
	ClassColorCheck:SetChecked(Healium.UseClassColors)
	OpaqueHealthbarBackgroundCheck:SetChecked(Healium.OpaqueHealthbarBackground)
	RangeCheckCheck:SetChecked(Healium.DoRangeChecks)
	ShowBuffsCheck:SetChecked(Healium.ShowBuffs)
	ShowAllDebuffsCheck:SetChecked(Healium.ShowAllDebuffs ~= false) -- [Local edit 2026-11-19]
	EnableCooldownsCheck:SetChecked(Healium.EnableCooldowns)	
	HideCloseButtonCheck:SetChecked(Healium.HideCloseButton)
	HideCaptionsCheck:SetChecked(Healium.HideCaptions)
	LockFramePositionsCheck:SetChecked(Healium.LockFrames)
	EnableDebuffsCheck:SetChecked(Healium.EnableDebufs)	
	EnableCliqueCheck:SetChecked(Healium.EnableClique)
			
	ShowThreatCheck:SetChecked(Healium.ShowThreat)

	ShowRoleCheck:SetChecked(Healium.ShowRole)	
	ShowIncomingHealsCheck:SetChecked(Healium.ShowIncomingHeals)
	Healium_ShowFocusCheck:SetChecked(Healium.ShowFocusFrame)		
	
	ShowRaidIconsCheck:SetChecked(Healium.ShowRaidIcons)
	UppercaseNamesCheck:SetChecked(Healium.UppercaseNames)
	ShowMinimapButtonCheck:SetChecked(Healium.ShowMinimapButton)
	
	EnableDebuffHealthbarHighlightingCheck:SetChecked(Healium.EnableDebufHealthbarHighlighting)
	EnableDebuffButtonHighlightingCheck:SetChecked(Healium.EnableDebufButtonHighlighting)
	ShowDebuffIconCheck:SetChecked(Healium.ShowDebuffIcon)
	EnableDebufHealthbarColoringCheck:SetChecked(Healium.EnableDebufHealthbarColoring)
	
	Healium_ShowPartyCheck:SetChecked(Healium.ShowPartyFrame)
	Healium_ShowPetsCheck:SetChecked(Healium.ShowPetsFrame)
	Healium_ShowMeCheck:SetChecked(Healium.ShowMeFrame)
	Healium_ShowFriendsCheck:SetChecked(Healium.ShowFriendsFrame)

-- TODO DAMAGERS/HEALERS frame	
	Healium_ShowDamagersCheck:SetChecked(Healium.ShowDamagersFrame)	
	Healium_ShowHealersCheck:SetChecked(Healium.ShowHealersFrame)		
	Healium_ShowTanksCheck:SetChecked(Healium.ShowTanksFrame)
	Healium_ShowTargetCheck:SetChecked(Healium.ShowTargetFrame)
	Healium_ShowGroup1Check:SetChecked(Healium.ShowGroupFrames[1])
	Healium_ShowGroup2Check:SetChecked(Healium.ShowGroupFrames[2])
	Healium_ShowGroup3Check:SetChecked(Healium.ShowGroupFrames[3])
	Healium_ShowGroup4Check:SetChecked(Healium.ShowGroupFrames[4])
	Healium_ShowGroup5Check:SetChecked(Healium.ShowGroupFrames[5])
	Healium_ShowGroup6Check:SetChecked(Healium.ShowGroupFrames[6])
	Healium_ShowGroup7Check:SetChecked(Healium.ShowGroupFrames[7])
	Healium_ShowGroup8Check:SetChecked(Healium.ShowGroupFrames[8])
	
	ScaleSlider:SetValue(Healium.Scale)
	RangeCheckSlider:SetValue(1.0/Healium.RangeCheckPeriod)
	
	UpdateEnableDebuffsControls(EnableDebuffsCheck)
	end

	configPanelReady = true
	Healium_Update_ConfigPanel()
end
