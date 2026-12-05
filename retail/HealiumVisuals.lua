local circle = "Interface/AddOns/BabasHealium/retail/HealiumCircle.tga"
local themes = {
	Holy = {{1, 1, 1}, {1, 0.9, 0.05}},
	Custom = {{1, 1, 1}, {1, 0.9, 0.05}},
	Discipline = {{1, 0.84, 0.14}, {0.84, 0.28, 0.02}},
	Shadow = {{0.48, 0.14, 0.72}, {0.80, 0.43, 1}},
}
local previewDot

-- Character settings are the canonical persisted store. Migrate the older
-- separate SavedVariable once, after ADDON_LOADED, without aliasing its tables.
function Healium_GetAppearance()
	if type(Healium.Appearance) ~= "table" then
		local legacy = type(BabasHealiumAppearance) == "table" and BabasHealiumAppearance or Healium
		Healium.Appearance = {
			DotTheme = legacy.DotTheme or "Holy",
			DotThemeEndpoints = Healium_DeepCopy(legacy.DotThemeEndpoints or {}),
			DotColors = Healium_DeepCopy(legacy.DotColors or {}),
			PartyColors = Healium_DeepCopy(legacy.PartyColors or {}),
		}
	end
	local a = Healium.Appearance
	if not themes[a.DotTheme] then a.DotTheme = "Holy" end
	for _, key in ipairs({"DotThemeEndpoints", "DotColors", "PartyColors"}) do
		if type(a[key]) ~= "table" then a[key] = {} end
	end
	return a
end

function Healium_GetThemeEndpoint(theme, index)
	local saved = Healium_GetAppearance().DotThemeEndpoints[theme]
	return (saved and saved[index]) or (themes[theme] or themes.Holy)[index]
end

-- Party identities are captured from readable roster data, never indexed by
-- secret combat values. Custom palettes follow characters, not frame positions.
local party = {}
local function readable(value)
	return not issecretvalue or not issecretvalue(value)
end
local fallback = {
	WARRIOR={.78,.61,.43}, PALADIN={.96,.55,.73}, HUNTER={.67,.83,.45},
	ROGUE={1,.96,.41}, PRIEST={1,1,1}, SHAMAN={0,.44,.87}, MAGE={.25,.78,.92},
	WARLOCK={.53,.53,.93}, DRUID={1,.49,.04}, DEATHKNIGHT={.77,.12,.23},
	MONK={0,1,.59}, DEMONHUNTER={.64,.19,.79}, EVOKER={.20,.58,.50},
}
-- Distinct backup base hues for the second through fourth members of a class.
local variants = {
	WARRIOR={{.75,.39,.18},{.69,.67,.40},{.87,.74,.57}},
	PALADIN={{.88,.24,.53},{.72,.38,.80},{1,.69,.57}},
	HUNTER={{.24,.69,.26},{.42,.78,.68},{.75,.77,.24}},
	ROGUE={{1,.67,.12},{.76,.81,.22},{.96,.85,.58}},
	PRIEST={{.65,.83,1},{.85,.68,1},{1,.80,.62}},
	SHAMAN={{.19,.67,1},{.30,.32,.88},{.10,.75,.70}},
	MAGE={{.14,.55,.90},{.48,.86,.83},{.56,.64,1}},
	WARLOCK={{.72,.32,.90},{.39,.31,.71},{.78,.54,.75}},
	DRUID={{.93,.29,.12},{1,.73,.20},{.72,.39,.18}},
	DEATHKNIGHT={{.90,.29,.40},{.65,.16,.45},{.96,.49,.28}},
	MONK={{.12,.70,.48},{.29,.87,.82},{.57,.91,.32}},
	DEMONHUNTER={{.83,.34,.93},{.43,.30,.71},{.65,.45,.90}},
	EVOKER={{.16,.76,.62},{.35,.65,.85},{.50,.72,.35}},
}
local function defaultPalette(class, ordinal)
	local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	local base = color and {color.r,color.g,color.b} or fallback[class] or {.65,.70,.76}
	if ordinal > 1 then
		base = (variants[class] or {{.80,.55,.25},{.35,.70,.75},{.70,.45,.85}})[math.min(ordinal-1,3)]
	end
	local a,b = {},{}
	for i=1,3 do a[i]=base[i]+(1-base[i])*.22; b[i]=base[i]*.72 end
	return {a,b}
end

function Healium_RefreshPartyRoster(rosterChanged)
	local counts, nextParty = {}, {}
	for i=1,4 do
		local unit = "party"..i
		local exists = UnitExists(unit)
		if readable(exists) and exists then
			local guid = UnitGUID(unit)
			local name, realm = UnitName(unit)
			local _, class = UnitClass(unit)
			local old = party[unit]
			local safeGUID = readable(guid) and guid or nil
			local safeName = readable(name) and name or nil
			local safeRealm = readable(realm) and realm or nil
			local safeClass = readable(class) and class or nil
			local key = safeGUID
			-- Preserve cached identity when only a non-roster refresh encounters a
			-- restricted GUID. Never reuse an identity after a roster change.
			if not readable(guid) and not rosterChanged and old then key = old.key end
			-- Names are display-only; GUIDs prevent applying one player's colors to another.
			if old and key and key == old.key then
				safeName = safeName or old.name
				safeRealm = safeRealm or old.realm
				safeClass = safeClass or old.class
			end
			local bucket = safeClass or "UNKNOWN"
			counts[bucket] = (counts[bucket] or 0) + 1
			nextParty[unit] = {key=key, name=safeName, realm=safeRealm, class=safeClass,
				default=defaultPalette(bucket, counts[bucket])}
		elseif not readable(exists) and not rosterChanged then
			nextParty[unit] = party[unit]
		end
	end
	party = nextParty
end

function Healium_GetPartyMember(unit)
	return party[unit]
end

local function partyMember(unit)
	if not unit then return nil end
	if party[unit] then return party[unit] end
	if unit:match("^party%d+$") then return nil end
	-- Also match target/focus/raid aliases of current party members, when readable.
	for i=1,4 do
		local token = "party"..i
		if party[token] then
			local same = UnitIsUnit(unit, token)
			if readable(same) and same then return party[token] end
		end
	end
end

local function isSelf(unit)
	if unit == "player" then return true end
	if not unit then return false end
	local same = UnitIsUnit(unit, "player")
	return readable(same) and same or false
end

function Healium_GetPartyEndpoint(member, index)
	local saved = member.key and Healium_GetAppearance().PartyColors[member.key]
	return (saved and saved[index]) or member.default[index]
end

function Healium_SetPartyEndpoint(key, index, color)
	if not key then return end
	local all = Healium_GetAppearance().PartyColors
	all[key] = all[key] or {}
	all[key][index] = color
	if not next(all[key]) then all[key] = nil end
end

local function blend(a,b,t)
	return a[1]+t*(b[1]-a[1]), a[2]+t*(b[2]-a[2]), a[3]+t*(b[3]-a[3])
end

function Healium_GetDotColor(index, unit)
	local count = Healium_GetProfile().ButtonCount or Healium_MaxButtons
	local t = math.min(1, (index - 1) / math.max(1, count - 1))
	local member = not isSelf(unit) and partyMember(unit)
	if member then return blend(Healium_GetPartyEndpoint(member,1), Healium_GetPartyEndpoint(member,2), t) end
	local appearance = Healium_GetAppearance()
	local theme = appearance.DotTheme
	local overrides = appearance.DotColors[theme]
	if overrides and overrides[index] then return unpack(overrides[index]) end
	return blend(Healium_GetThemeEndpoint(theme,1), Healium_GetThemeEndpoint(theme,2), t)
end

function Healium_GetUnitPaletteColor(unit)
	if isSelf(unit) then
		local theme = Healium_GetAppearance().DotTheme
		return blend(Healium_GetThemeEndpoint(theme,1), Healium_GetThemeEndpoint(theme,2), .5)
	end
	local member = partyMember(unit)
	if member then return blend(Healium_GetPartyEndpoint(member,1), Healium_GetPartyEndpoint(member,2), .5) end
end
local headers = {}
local dotRegions = {}

function Healium_UpdateSpellVisualSizes()
	local headerScale = (Healium.SpellHeaderSize or 50) / 100
	local dotScale = (Healium.SpellDotSize or 30) / 100
	for _, icon in ipairs(headers) do
		local size = icon.BaseSize * headerScale
		icon:SetSize(size, size)
	end
	for _, icon in ipairs(dotRegions) do
		local size = icon.BaseSize * dotScale
		icon:SetSize(size, size)
	end
end

local function InitSizedIcon(icon, baseSize, isHeader)
	icon.BaseSize = baseSize
	local regions = isHeader and headers or dotRegions
	regions[#regions + 1] = icon
	local scale = isHeader and (Healium.SpellHeaderSize or 50) or (Healium.SpellDotSize or 30)
	local size = baseSize * scale / 100
	icon:SetSize(size, size)
end

local columnHeaders = {}

function Healium_KeyLabelSize()
	return math.max(4, math.min(14, tonumber(Healium.KeyLabelSize) or 6))
end

function Healium_RefreshKeyLabelSize()
	local size = Healium_KeyLabelSize()
	for _, icons in ipairs(columnHeaders) do
		for _, icon in ipairs(icons) do
			icon.HealerKeyLabel:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
		end
	end
	for _, row in ipairs(Healium_Frames) do
		if row.HealerKeyLabel then row.HealerKeyLabel:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE") end
	end
end

function Healium_InitSpellDot(button)
	button.icon:SetTexture(circle)
	InitSizedIcon(button.icon, button:GetWidth(), false)
	button.cooldown:ClearAllPoints()
	button.cooldown:SetAllPoints(button.icon)
	button.cooldown:SetSwipeTexture(circle)
end

function Healium_TintSpellDot(button, red, green, blue)
	button.dotRed, button.dotGreen, button.dotBlue = red, green, blue
	local r, g, b = Healium_GetDotColor(button.index, button:GetParent().TargetUnit)
	button.icon:SetVertexColor(r * red, g * green, b * blue)
end

function Healium_RefreshRowColors(row)
	for _, button in pairs(row.buttons or {}) do
		Healium_TintSpellDot(button, button.dotRed or 1, button.dotGreen or 1, button.dotBlue or 1)
	end
	if row.TargetUnit then
		local exists = UnitExists(row.TargetUnit)
		if readable(exists) and exists then Healium_UpdateHealthBarColor(row.TargetUnit, row) end
	end
end

function Healium_RefreshDotColors()
	for _, row in ipairs(Healium_Frames) do
		Healium_RefreshRowColors(row)
	end
	if previewDot then previewDot:SetVertexColor(Healium_GetDotColor(1)) end
	if Healium_RefreshDotSwatches then Healium_RefreshDotSwatches() end
	if Healium_RefreshPartyColorSettings then Healium_RefreshPartyColorSettings() end
end

function Healium_SetSpellDot(button, assigned)
	button.icon.disabled = nil
	if assigned then Healium_TintSpellDot(button, 1, 1, 1) end
	button.icon:SetShown(assigned and true or false)
end

local function MaskSpellIcon(owner, icon)
	local mask = owner:CreateMaskTexture()
	mask:SetTexture(circle, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(icon)
	icon:AddMaskTexture(mask)
end

function Healium_AddSpellSizePreview(owner, isHeader)
	local icon = owner:CreateTexture(nil, "ARTWORK")
	if isHeader then
		icon:SetTexture("Interface/Icons/Spell_Holy_Renew")
		MaskSpellIcon(owner, icon)
	else
		icon:SetTexture(circle)
		previewDot = icon
		icon:SetVertexColor(Healium_GetDotColor(1))
	end
	InitSizedIcon(icon, 28, isHeader)
	return icon
end

function Healium_CreateColumnHeader(container, rowWidth, buttonWidth, spacing)
	local icons = {}
	for index = 1, Healium_MaxButtons do
		local icon = container:CreateTexture(nil, "OVERLAY")
		local offset = rowWidth + spacing + buttonWidth / 2 + (index - 1) * (buttonWidth + spacing)
		icon:SetPoint("CENTER", container, "BOTTOMLEFT", offset, 17)
		InitSizedIcon(icon, buttonWidth, true)
		MaskSpellIcon(container, icon)
		icon:Hide()
		local label = container:CreateFontString(nil, "OVERLAY")
		label:SetFont(STANDARD_TEXT_FONT, Healium_KeyLabelSize(), "OUTLINE")
		label:SetPoint("BOTTOM", icon, "TOP", 0, 1)
		icon.HealerKeyLabel = label
		icons[index] = icon
	end
	columnHeaders[#columnHeaders + 1] = icons
end

function Healium_SetColumnKey(index, key)
	for _, icons in ipairs(columnHeaders) do
		icons[index].HealerKeyLabel:SetText(key or "")
	end
end

function Healium_RefreshColumnHeaders()
	local profile = Healium_GetProfile()
	for _, icons in ipairs(columnHeaders) do
		for index, icon in ipairs(icons) do
			local assigned = index <= profile.ButtonCount and profile.SpellNames[index]
			icon:SetTexture(assigned and (profile.SpellIcons[index] or "Interface/Icons/INV_Misc_QuestionMark") or nil)
			icon:SetShown(assigned and true or false)
		end
	end
end

local function Outline(holder, red, green, blue)
	for _, side in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
		local edge = holder:CreateTexture(nil, "OVERLAY")
		edge:SetColorTexture(red, green, blue, 1)
		if side == "TOP" or side == "BOTTOM" then
			edge:SetPoint(side .. "LEFT")
			edge:SetPoint(side .. "RIGHT")
			edge:SetHeight(1.5)
		else
			edge:SetPoint("TOP" .. side)
			edge:SetPoint("BOTTOM" .. side)
			edge:SetWidth(1.5)
		end
	end
end

local priestAuras = {
	{ "Shield", "HELPFUL", -3.5, {1, 1, 1},
		{17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901, 25217, 25218, 48065, 48066} },
	{ "Renew", "HELPFUL", -5, {0.30, 1, 0.30},
		{139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315, 25221, 25222, 48067, 48068} },
	{ "WeakenedSoul", "HARMFUL", -2, {1, 0.58, 0.17}, {6788} },
}

local function AddAuraOutline(container, row, spec)
	local name, filter, padding, color, ids = unpack(spec)
	local spellIDs = {}
	for _, id in ipairs(ids) do spellIDs[id] = true end
	local slot = container:AddAuraSlot("BabasHealium" .. name, filter, {
		candidateFilters = { includeSpellIDs = spellIDs },
		initializeFrame = function(button)
			button:SetSize(row:GetWidth() + padding * 2, row:GetHeight() + padding * 2)
			button:EnableMouse(false)
			button:SetMouseMotionEnabled(false)
			Outline(button, unpack(color))
		end,
	})
	slot:SetPoint("CENTER", row)
end

function Healium_RefreshPriestOutlines(row, unit)
	local container = row.PriestOutlineContainer
	if not container then
		container = CreateFrame("AuraContainer", nil, row, "CustomAuraContainerTemplate")
		container:SetSize(1, 1)
		container:SetPoint("CENTER", row)
		container:SetFrameLevel(row:GetFrameLevel() + 26)
		for _, spec in ipairs(priestAuras) do AddAuraOutline(container, row, spec) end
		container:SetEnabled(true)
		row.PriestOutlineContainer = container
		container:SetAlpha(row.SoloPartyHidden and 0 or 1)
	end
	container:SetUnit(unit)
end

function Healium_SetAggroOutline(row, active)
	local border = row.HealerAggroOutline
	if not border then
		if not active then return end
		border = CreateFrame("Frame", nil, row)
		border:SetPoint("TOPLEFT", row, "TOPLEFT", 0.5, -0.5)
		border:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -0.5, 0.5)
		border:SetFrameLevel(row:GetFrameLevel() + 25)
		Outline(border, 1, 0.15, 0.15)
		row.HealerAggroOutline = border
		border:SetAlpha(row.SoloPartyHidden and 0 or 1)
	end
	border:SetShown(active)
end
