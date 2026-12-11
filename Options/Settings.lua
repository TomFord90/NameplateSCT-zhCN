--------------------------------------------------------------------------------
-- NameplateSCT options: settings window
--------------------------------------------------------------------------------
-- One self-contained settings window in this addon's own brand palette (sampled from
-- logo.png): cool near-black surfaces, one logo-orange accent, logo red for danger.
-- Every key in the saved-variable schema is reachable here, and the dashboard reports
-- the live combat-event path, because the usual "nothing shows up" failure is a silent
-- event-source problem rather than a styling one.

local NS = _G.NameplateSCT
if not NS then return end

local W = NS.W
if not W then return end
local C = W.C

local L = NS.L
local function tr(key)
	return (L and rawget(L, key)) or key
end

local function asciiLower(value)
	return (tostring(value or ""):gsub("[A-Z]", string.lower))
end

local WINDOW_WIDTH, WINDOW_HEIGHT = 1200, 800
local SIDEBAR_WIDTH, HEADER_HEIGHT = 232, 76
-- Chrome: a page header above the scroll area and a status bar under it, so the window
-- reads as an application rather than one long list.
local CONTENT_TOP = HEADER_HEIGHT + 66
local FOOTER_HEIGHT = 32
local VIEWPORT_HEIGHT = WINDOW_HEIGHT - CONTENT_TOP - FOOTER_HEIGHT - 10
local PAD_LEFT, PAD_RIGHT = 32, 24
local CONTENT_WIDTH = WINDOW_WIDTH - SIDEBAR_WIDTH - PAD_LEFT - PAD_RIGHT - 14
local ROW = 44
local SLIDER_ROW = 54
local SECTION_GAP = 26

local LOGO = "Interface\\AddOns\\NameplateSCT\\logo"

local frame
local ensurePage
local selectedPageId
local refreshables = {}
local pageRefreshHooks = {}
local pageById = {}
local currentSection = { title = "", rawTitle = "" }

local SEARCH_SYNONYMS = {
	{ triggers = { "姓名板", "nameplate" }, extra = "血条 名条 血條 名條" },
	{ triggers = { "暴击", "暴擊", "crit" }, extra = "爆击 致命一击 爆擊 致命一擊" },
	{ triggers = { "未命中", "miss", "avoidance" }, extra = "闪避 躲闪 招架 格挡 免疫 抵抗 吸收 偏斜 閃避 躲閃 格擋" },
	{ triggers = { "自动攻击", "自動攻擊", "auto attack", "auto-attack", "melee" }, extra = "平砍 白字 普攻 近战 近戰" },
	{ triggers = { "持续伤害", "持續傷害", "damage over time", "periodic", "dot" }, extra = "dot 流血 跳字 周期伤害 週期傷害" },
	{ triggers = { "缩写", "縮寫", "number style", "truncate", "thousands" }, extra = "单位 單位 万 萬 k m w 简写 簡寫 格式化 千分位 逗号 逗號" },
	{ triggers = { "轮廓", "輪廓", "阴影", "陰影", "outline", "shadow", "font" }, extra = "描边 描邊 阴影 陰影 字体 字體 字号 字號" },
	{ triggers = { "层级", "層級", "layering", "strata" }, extra = "框体层级 框架層級 遮挡 遮擋 置顶 置頂" },
	{ triggers = { "屏幕", "螢幕", "screen" }, extra = "固定位置 屏幕区域 螢幕區域" },
	{ triggers = { "暴雪", "blizzard" }, extra = "原生 自带 內建 系统伤害数字 系統傷害數字 fct sct" },
}

local function buildSearchText(record)
	local parts = {
		record.label,
		record.rawLabel,
		record.path,
		record.tip,
		record.rawTip,
		record.section,
		record.rawSection,
		record.keywords,
	}
	local page = record.page and pageById[record.page]
	if page then
		parts[#parts + 1] = page.title
		parts[#parts + 1] = page.rawTitle
		parts[#parts + 1] = page.group
		parts[#parts + 1] = page.rawGroup
	end
	if type(record.options) == "table" then
		for _, opt in ipairs(record.options) do
			parts[#parts + 1] = opt.text
			parts[#parts + 1] = opt.rawText
		end
	end
	if record.kind == "hex" then
		parts[#parts + 1] = "颜色 色彩 顏色 色值 hex"
	end

	local buf = {}
	for i = 1, #parts do
		local item = parts[i]
		if item and item ~= "" then
			buf[#buf + 1] = tostring(item)
		end
	end
	local lower = asciiLower(table.concat(buf, " "))
	for _, entry in ipairs(SEARCH_SYNONYMS) do
		for _, trigger in ipairs(entry.triggers) do
			if lower:find(trigger, 1, true) then
				lower = lower .. " " .. asciiLower(entry.extra)
				break
			end
		end
	end
	return lower
end

-- Every control records the profile path it owns and the setter the widget drives. The test
-- harness uses this to prove, in both directions, that each saved key has a control and
-- each control writes exactly that key - a text match cannot show either.
local controls = {}
local buildingPage
NS.settingsControls = controls

-- Settings only the combat log can honour. Forever and Midnight hide the combat log, so
-- these rows are shown disabled with the reason in the label instead of quietly saving a
-- value nothing reads. NS.cleuOnlySettings is the contract the harness checks.
local CLEU_ONLY = {
	personalOnly = true,
	showAbsorbDamage = true,
	shouldDisplayOverkill = true,
	-- Pet damage is identifiable only in the combat log: UNIT_COMBAT reports the victim and
	-- the action, never the source.
	showPetDamage = true,
	-- Everything that needs the amount itself stays combat-log only: a secret amount cannot be
	-- compared, averaged or split.
	["sizing.smallHits"] = true,
	["sizing.smallHitsHide"] = true,
	["sizing.smallHitsScale"] = true,
}
NS.cleuOnlySettings = CLEU_ONLY

local RESTRICTED_ONLY = {
	attributionMode = true,
	attributePlayerDots = true,
	attributeAoeCasts = true,
	attributePetTargets = true,
}

local function declareControl(kind, path, setter, extra)
	local record = { kind = kind, path = path, set = setter, page = buildingPage }
	if extra then
		for key, value in pairs(extra) do record[key] = value end
	end
	record.searchText = buildSearchText(record)
	controls[#controls + 1] = record
end

-- A control change can enable or disable other rows (a dependent option), so the window is
-- refreshed once per change instead of on a timer. Guarded: refreshing a slider writes its
-- value back through OnValueChanged.
local refreshing = false
local lastRefreshAt = 0

-- The window is refreshed on change so dependent rows can enable or disable themselves.
-- Sliders are dragged, so they pass a minimum interval: a hundred refreshes per second of
-- eighty controls is real frame cost, and the value itself is already displayed by the
-- slider while it moves.
local function refreshSoon(minInterval)
	if refreshing or not frame or not frame:IsShown() then return end
	if minInterval then
		local now = GetTime()
		if (now - lastRefreshAt) < minInterval then return end
		lastRefreshAt = now
	end
	refreshing = true
	if NS.RefreshSettings then NS:RefreshSettings() end
	refreshing = false
end

local function db()
	return NS.db and NS.db.profile
end

local pathCache = {}

local function parsePath(path)
	local parts = pathCache[path]
	if not parts then
		parts = {}
		for part in string.gmatch(path, "[^.]+") do parts[#parts + 1] = part end
		pathCache[path] = parts
	end
	return parts
end

local function GetPath(path)
	local node = db()
	for _, part in ipairs(parsePath(path)) do
		if node == nil then return nil end
		node = node[part]
	end
	return node
end

local function SetPath(path, value)
	local node = db()
	if not node then return end
	local parts = parsePath(path)
	for index = 1, #parts - 1 do
		node = node[parts[index]]
		if node == nil then return end
	end
	node[parts[#parts]] = value
end

local function hasCombatLog()
	return not NS.hasCombatRestrictions
end

--- Is this row usable on the running client?
local function usable(path)
	return function() return hasCombatLog() end
end

--- Does the setting this row depends on currently apply?
local function when(path)
	return function() return GetPath(path) and true or false end
end

--- Screen areas only exist in screen mode.
local function screenMode()
	return function() return GetPath("displayMode") == "screen" end
end

--- The heal crit colour only matters while healing is drawn and the crit colour is on.
local function healCritColor()
	return function()
		return GetPath("showHealing") and GetPath("useHealCritColor") and true or false
	end
end

--- Restricted-client attribution controls only apply when CLEU is unavailable.
local function restrictedOnly()
	return function() return not hasCombatLog() end
end

local function restrictedAttributionSub()
	return function()
		return (not hasCombatLog()) and GetPath("attributionMode") ~= "all"
	end
end

-- A gated row says in its own label why it is not available.
local function presentLabel(label, path)
	if CLEU_ONLY[path] and not hasCombatLog() then
		return label .. tr("  ·  combat log only")
	end
	if RESTRICTED_ONLY[path] and hasCombatLog() then
		return label .. tr("  ·  Forever / Midnight only")
	end
	return label
end

-- The default for one dotted path, straight from the schema. Used by the page reset and by
-- the backup import, which validates every line against it.
local function defaultValue(path)
	local node = NS.defaults and NS.defaults.profile
	for part in path:gmatch("[^.]+") do
		if type(node) ~= "table" then return nil end
		node = node[part]
	end
	return node
end

local function track(control)
	if control and control.Refresh then refreshables[#refreshables + 1] = control end
	return control
end

local function addonVersion()
	local meta = _G.GetAddOnMetadata or (C_AddOns and C_AddOns.GetAddOnMetadata)
	if not meta then return "" end
	local ok, version = pcall(meta, "NameplateSCT", "Version")
	if ok and version then return version end
	return ""
end

local function rgbOf(color)
	return color[1], color[2], color[3]
end

local function rawClientLabel()
	if NS.isForever then return "Forever (Camelot)" end
	if NS.isMidnight then return "Retail" end
	return "Classic"
end

local function clientLabel()
	if NS.isForever then return tr("Forever (Camelot)") end
	if NS.isMidnight then return tr("Retail") end
	return tr("Classic client")
end

local function sourceLabel()
	if NS.hasCombatRestrictions then return "UNIT_COMBAT" end
	return tr("Combat log (CLEU)")
end

--------------------------------------------------------------------------------
-- Row helpers: each returns the next y so a builder reads as a list
--------------------------------------------------------------------------------

-- Rows follow ROW_WIDTH so a page can lay two columns out side by side; every builder runs
-- once, single-threaded, so a temporarily narrower width is safe.
local ROW_WIDTH = CONTENT_WIDTH

local function section(content, y, titleKey)
	if y < 0 then y = y - SECTION_GAP end
	local title = tr(titleKey)
	currentSection = { title = title, rawTitle = titleKey }
	W.Section(content, title, y, ROW_WIDTH)
	return y - 26
end

local function toggle(content, y, labelKey, path, tipKey, onChange, enabledWhen)
	local function apply(value)
		SetPath(path, value)
		if onChange then onChange(value) end
		refreshSoon()
	end
	local label = presentLabel(tr(labelKey), path)
	local tip = tipKey and tr(tipKey) or nil
	declareControl("toggle", path, apply, {
		label = label, rawLabel = labelKey,
		tip = tip, rawTip = tipKey,
		section = currentSection.title, rawSection = currentSection.rawTitle,
		enabled = enabledWhen, gated = enabledWhen ~= nil,
	})
	local _, control = W.ToggleRow(content, y, label,
		function() return GetPath(path) end, apply, ROW_WIDTH, tip, enabledWhen)
	controls[#controls].control = control
	track(control)
	return y - ROW
end

local function slider(content, y, labelKey, path, minimum, maximum, step, formatter, enabledWhen)
	local function apply(value)
		SetPath(path, value)
		refreshSoon(0.1)
	end
	local label = presentLabel(tr(labelKey), path)
	declareControl("slider", path, apply, {
		label = label, rawLabel = labelKey,
		section = currentSection.title, rawSection = currentSection.rawTitle,
		min = minimum, max = maximum, step = step,
		formatter = formatter, enabled = enabledWhen, gated = enabledWhen ~= nil,
	})
	local _, control = W.SliderRow(content, y, label, minimum, maximum, step,
		function() return GetPath(path) end, apply, ROW_WIDTH, formatter, enabledWhen)
	controls[#controls].control = control
	track(control)
	return y - SLIDER_ROW
end

-- One value from a list. The widget opens the shared selection menu; see W.SelectRow.
local function select(content, y, labelKey, path, options, onChange, enabledWhen)
	local function apply(value)
		SetPath(path, value)
		if onChange then onChange(value) end
		refreshSoon()
	end
	local label = presentLabel(tr(labelKey), path)
	declareControl("select", path, apply, {
		label = label, rawLabel = labelKey,
		section = currentSection.title, rawSection = currentSection.rawTitle,
		options = options, enabled = enabledWhen, gated = enabledWhen ~= nil,
	})
	local _, control = W.SelectRow(content, y, label, options,
		function() return GetPath(path) end, apply, ROW_WIDTH, enabledWhen)
	controls[#controls].control = control
	track(control)
	return y - ROW
end

-- A hex colour field. The widget validates before it commits and keeps the box focused
-- with an inline error while the value is wrong, so a typo never lands in the profile.
local function normalizeHex(value)
	value = tostring(value or ""):gsub("#", ""):lower():gsub("%s", "")
	if #value == 6 and value:match("^%x+$") then return value end
	return nil
end

local function hexField(content, y, labelKey, path, enabledWhen)
	local function apply(value)
		local normalized = normalizeHex(value)
		if normalized then
			SetPath(path, normalized)
			refreshSoon()
		end
	end
	local label = presentLabel(tr(labelKey), path)
	declareControl("hex", path, apply, {
		label = label, rawLabel = labelKey,
		section = currentSection.title, rawSection = currentSection.rawTitle,
		normalize = normalizeHex, enabled = enabledWhen, gated = enabledWhen ~= nil,
	})
	local _, box, swatch = W.ColourRow(content, y, label,
		function() return GetPath(path) end, apply, ROW_WIDTH, normalizeHex, enabledWhen)
	controls[#controls].control = box
	controls[#controls].swatch = swatch
	track(box)
	track(swatch)
	return y - SLIDER_ROW
end

--------------------------------------------------------------------------------
-- Option lists
--------------------------------------------------------------------------------

local ANIMATION_ORDER = { "verticalUp", "verticalDown", "fountain", "rainfall", "fireworks", "arc", "sway", "wave", "classic", "classicnumbers", "disabled" }

local ANIMATION_FALLBACK = {
	verticalUp = "Vertical Up",
	verticalDown = "Vertical Down",
	fountain = "Fountain",
	rainfall = "Rainfall",
	fireworks = "Fireworks",
	arc = "Arc",
	sway = "Sway",
	wave = "Wave",
	classic = "Classic",
	classicnumbers = "ClassicNumbers",
	disabled = "Disabled",
}

local function animationOptions()
	local labels = NS.animationValues or {}
	local options = {}
	for _, key in ipairs(ANIMATION_ORDER) do
		local rawText = ANIMATION_FALLBACK[key] or key
		options[#options + 1] = { value = key, text = labels[key] or tr(rawText), rawText = rawText }
	end
	return options
end

local function fontOptions()
	local SharedMedia = LibStub and LibStub("LibSharedMedia-3.0", true)
	local names = SharedMedia and SharedMedia:List("font") or {}
	local options = {}
	for _, name in ipairs(names) do
		options[#options + 1] = { value = name, text = name, rawText = name }
	end
	if #options == 0 then
		options[1] = { value = "Friz Quadrata TT", text = "Friz Quadrata TT", rawText = "Friz Quadrata TT" }
	end
	return options
end

local STRATA_LABELS = {
	BACKGROUND = "Background",
	LOW = "Low",
	MEDIUM = "Medium",
	HIGH = "High",
	DIALOG = "Dialog",
	TOOLTIP = "Tooltip",
}

local function strataOptions()
	local names = NS.strataNames or {}
	local options = {}
	for index, name in ipairs(names) do
		local labelKey = STRATA_LABELS[name] or name
		options[#options + 1] = { value = index, text = tr(labelKey), rawText = name }
	end
	return options
end

local DISPLAY_MODE_OPTIONS = {
	{ value = "nameplates", text = tr("Nameplates"), rawText = "Nameplates" },
	{ value = "screen", text = tr("Screen"), rawText = "Screen" },
}

local ATTRIBUTION_MODE_OPTIONS = {
	{ value = "strict", text = tr("Strict (your hits & heals only)"), rawText = "Strict (your hits & heals only)" },
	{ value = "balanced", text = tr("Balanced (allow untargeted AoE)"), rawText = "Balanced (allow untargeted AoE)" },
	{ value = "all", text = tr("Everything nearby (all sources)"), rawText = "Everything nearby (all sources)" },
}

local TRUNCATE_OPTIONS = {
	{ value = "NONE", text = tr("Full number"), rawText = "Full number" },
	{ value = "WESTERN", text = tr("k / M"), rawText = "k / M" },
	{ value = "EASTASIA", text = tr("East Asian (w)"), rawText = "East Asian (w)" },
}

local FLAG_OPTIONS = {
	{ value = "OUTLINE", text = tr("Outline"), rawText = "Outline" },
	{ value = "THICKOUTLINE", text = tr("Thick outline"), rawText = "Thick outline" },
	{ value = "", text = tr("Plain"), rawText = "Plain" },
}

local PERSONAL_ANCHOR_OPTIONS = {
	{ value = "screen", text = tr("Screen area"), rawText = "Screen area" },
	{ value = "unitframe", text = tr("Your unit frame"), rawText = "Your unit frame" },
}

local ICON_POSITION_OPTIONS = {
	{ value = "LEFT", text = tr("Left"), rawText = "Left" },
	{ value = "RIGHT", text = tr("Right"), rawText = "Right" },
	{ value = "TOP", text = tr("Top"), rawText = "Top" },
	{ value = "BOTTOM", text = tr("Bottom"), rawText = "Bottom" },
}

--------------------------------------------------------------------------------
-- Pages
--------------------------------------------------------------------------------

local pages = {}
local buildSearch
local searchHint

local function newPage(id, titleKey, descriptionKey, groupKey, hidden)
	pages[#pages + 1] = {
		id = id,
		title = tr(titleKey),
		rawTitle = titleKey,
		description = descriptionKey and descriptionKey ~= "" and tr(descriptionKey) or "",
		rawDescription = descriptionKey or "",
		group = groupKey and groupKey ~= "" and tr(groupKey) or "",
		rawGroup = groupKey or "",
		hidden = hidden == true,
	}
	return pages[#pages]
end

--------------------------------------------------------------------------------
-- Dashboard
--------------------------------------------------------------------------------

local function formatUptime(seconds)
	seconds = math.max(0, math.floor(seconds or 0))
	if seconds >= 3600 then
		return (tr("%dh %02dm")):format(math.floor(seconds / 3600), math.floor((seconds % 3600) / 60))
	elseif seconds >= 60 then
		return (tr("%dm %02ds")):format(math.floor(seconds / 60), seconds % 60)
	end
	return (tr("%ds")):format(seconds)
end

local function buildDashboard(content)
	local y = 0

	local sourceShort = NS.hasCombatRestrictions and "UNIT_COMBAT" or "CLEU"

	local function diagnostics()
		return NS.diagnostics or {}
	end

	local function droppedTotal()
		local total = 0
		for _, count in pairs(diagnostics().dropped or {}) do total = total + count end
		return total
	end

	-- KPI tiles -------------------------------------------------------------
	local tileGap = 10
	local tileWidth = math.floor((CONTENT_WIDTH - tileGap * 3) / 4)
	local tiles = {
		{
			label = tr("EVENTS"),
			hint = tr("received"),
			color = C.yellow,
			getter = function() return tostring(diagnostics().events or 0) end,
		},
		{
			label = tr("NUMBERS"),
			hint = tr("drawn"),
			color = C.good,
			getter = function() return tostring(diagnostics().drawn or 0) end,
		},
		{
			label = tr("DROPPED"),
			hint = tr("not drawn"),
			color = C.muted,
			getter = function() return tostring(droppedTotal()) end,
		},
		{ label = tr("SOURCE"), hint = tr("damage feed"), color = C.text, getter = function() return sourceShort end },
	}

	local statTexts = {}
	for index, tile in ipairs(tiles) do
		local card = CreateFrame("Frame", nil, content)
		card:SetSize(tileWidth, 80)
		card:SetPoint("TOPLEFT", content, "TOPLEFT", (index - 1) * (tileWidth + tileGap), y)
		W.Panel(card, C.card, C.line)

		W.Upper(card, tile.label, 14, -12, C.dim)
		local value = W.Text(card, "", 14, -28, tileWidth - 28, "semibold", 20, tile.color)
		W.Text(card, tile.hint, 14, -56, tileWidth - 28, "regular", 11, C.dim)

		statTexts[#statTexts + 1] = { region = value, getter = tile.getter }
	end
	y = y - 80 - 12

	-- Status strip ----------------------------------------------------------
	local strip = CreateFrame("Frame", nil, content)
	strip:SetSize(CONTENT_WIDTH, 46)
	strip:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
	W.Panel(strip, C.card, C.line)

	local dot = strip:CreateTexture(nil, "ARTWORK")
	dot:SetSize(8, 8)
	dot:SetPoint("LEFT", 16, 0)
	dot:SetColorTexture(C.good[1], C.good[2], C.good[3])

	local statusText = W.Text(strip, "", nil, 0, CONTENT_WIDTH - 44, "medium", 13, C.text)
	statusText:SetPoint("LEFT", strip, "LEFT", 32, 0)
	statusText:SetJustifyV("MIDDLE")
	y = y - 46 - 12

	-- Actions ---------------------------------------------------------------
	local function sampleUnit()
		if C_NamePlate and C_NamePlate.GetNamePlates then
			local plates = C_NamePlate.GetNamePlates()
			if plates and plates[1] and plates[1].name then return plates[1].name end
		end
		return (UnitExists and UnitExists("target")) and "target" or "player"
	end

	local actions = {
		{
			label = tr("Test number"),
			style = "accent",
			tooltip = tr("Draw one number on a nameplate to test the layout"),
			onClick = function()
				NS:DisplayText(nil, "1,234", GetPath("formatting.size") or 20,
					GetPath("animations.ability") or "verticalUp", nil, false, nil, sampleUnit())
				NS:SetStatus(tr("Drew one test number."), "good")
			end,
		},
		{
			label = tr("Test on you"),
			tooltip = tr("Draw one number where damage you take appears"),
			onClick = function()
				NS:DisplayText(nil, "987", GetPath("formatting.size") or 20,
					GetPath("animationsPersonal.normal") or "verticalUp", nil, false, nil, "player")
				NS:SetStatus(tr("Drew one test number on you."), "good")
			end,
		},
		{
			label = tr("Reset counters"),
			tooltip = tr("Set every diagnostic counter back to zero"),
			onClick = function()
				local d = NS.diagnostics
				if not d then return end
				d.events, d.drawn, d.misses, d.secret = 0, 0, 0, 0
				d.duplicates, d.refused = 0, 0
				d.swings, d.procs = 0, 0
				d.swingLagSum, d.swingLagCount = 0, 0
				d.swingLagBuckets, d.swingLagOverflow = {}, 0
				d.actions = {}
				d.dropped = {}
				d.lastDrop = nil
				NS:SetStatus(tr("Counters reset."), "good")
			end,
		},
		{
			label = tr("Window probe"),
			tooltip = tr("Narrow both swing windows to 0.05 s for one solo fight: if the numbers stop, the damage follows your swing stamp a tick later. Copy details carries the histogram either way"),
			onClick = function()
				if not NS.SetSwingProbe then return end
				local tight = NS:SetSwingProbe() <= 0.06
				local window = NS:SetSwingProbe(tight and "normal" or "tight")
				NS:SetStatus((tr("Swing window %.2f s — %s")):format(window,
					tight and tr("back to shipping") or tr("probe on: fight solo, then Copy details")), "good")
			end,
		},
		{
			label = tr("Copy details"),
			tooltip = tr("Print a one-line diagnostic report to chat"),
			onClick = function()
				local d = diagnostics()
				local pools, active = 0, 0
				if NS.GetPoolStats then pools, active = NS:GetPoolStats() end
				local steered, stillOn = 0, 0
				if NS.GetBlizzardFCTState then steered, stillOn = NS:GetBlizzardFCTState() end
				local fct = "?"
				if NS.GetBlizzardFCTStatus then
					local stopped, reason = NS:GetBlizzardFCTStatus()
					fct = stopped and "off" or ("on: " .. tostring(reason))
				end
				-- Which actions the client actually reports is the one fact that cannot be read
				-- off the addon's own code: `WOUND` and `SPELL` mean different admission paths.
				local actionList = {}
				for action, count in pairs(d.actions or {}) do
					actionList[#actionList + 1] = ("%s:%d"):format(tostring(action), count)
				end
				table.sort(actionList)
				-- The measured stamp -> damage delay, next to the client's own latency figure: the
				-- two together decide whether the swing window should start at the latency instead
				-- of at zero.
				local swingLag = 0
				if (d.swingLagCount or 0) > 0 then
					swingLag = math.floor(((d.swingLagSum or 0) / d.swingLagCount) * 1000 + 0.5)
				end
				-- The distribution behind the mean: ten 20 ms buckets then the overflow, so a spike
				-- at 0 and a cluster at the latency look different instead of averaging together.
				local lagHistogram = {}
				for bucket = 1, 10 do
					lagHistogram[bucket] = tostring((d.swingLagBuckets or {})[bucket] or 0)
				end
				local netLatency = "?"
				local netOK, _, _, homeLatency, worldLatency = pcall(GetNetStats)
				if netOK and type(homeLatency) == "number" then
					netLatency = ("%d/%d"):format(homeLatency, worldLatency or 0)
				end
				-- The window in force is part of the report: the probe can leave it at 0.05 s.
				local swingWindow = 0
				if NS.SetSwingProbe then swingWindow = NS:SetSwingProbe() or 0 end
				local message = ("NameplateSCT %s | %s | mode=%s | filter=%s | source=%s | win=%.2fs | events=%d drawn=%d dropped=%d | secret=%d refused=%d | swings=%d procs=%d | swinglag=%dms n=%d hist=%s+%d net=%s | pool=%d/%d | fct=%s | fctvars=%d/%d | actions=%s")
					:format(addonVersion(), rawClientLabel(), tostring(GetPath("displayMode")),
						tostring(GetPath("attributionMode")),
						tostring(d.path or "?"), swingWindow, d.events or 0, d.drawn or 0, droppedTotal(),
						d.secret or 0, d.refused or 0, d.swings or 0, d.procs or 0,
						swingLag, d.swingLagCount or 0, table.concat(lagHistogram, ","),
						d.swingLagOverflow or 0, netLatency,
						active, pools, fct, stillOn, steered,
						#actionList > 0 and table.concat(actionList, ",") or "none")
				if NS.Print then NS:Print(message) end
				if db() then db().lastDiagnostics = message end
				NS:SetStatus(tr("Diagnostic line printed to chat."), "good")
			end,
		},
	}

	for index, action in ipairs(actions) do
		local button = W.Button(content, action.label, 148, 30, action.onClick, action.style)
		button:SetPoint("TOPLEFT", content, "TOPLEFT", (index - 1) * 156, y)
		button.tooltip = action.tooltip
	end
	y = y - 30 - 22

	-- Diagnostics: checks on the left, counters on the right -----------------
	y = section(content, y, "DIAGNOSTICS")

	local cardHeight = 204
	local checksWidth = 524

	local checksCard = CreateFrame("Frame", nil, content)
	checksCard:SetSize(checksWidth, cardHeight)
	checksCard:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
	W.Panel(checksCard, C.card, C.line)

	W.Upper(checksCard, tr("WHAT THE ADDON CHECKS"), 14, -10, C.dim)

	local checks = {
		{
			label = tr("Addon enabled"),
			hint = tr("turn it on below"),
			pass = function()
				local profile = db()
				return profile ~= nil and profile.enabled == true
			end,
		},
		{
			label = tr("Event source subscribed"),
			hint = tr("reload the UI"),
			pass = function() return diagnostics().registered == true end,
		},
		{
			label = tr("Enemy nameplates visible"),
			hint = tr("enable enemy nameplates"),
			pass = function()
				if GetPath("displayMode") == "screen" then return true end
				local value = GetCVar and GetCVar("nameplateShowEnemies")
				if value == nil then return true end
				return value == "1"
			end,
		},
		{
			label = tr("Combat events arriving"),
			hint = tr("hit something"),
			pass = function()
				local d = diagnostics()
				return (d.lastEvent or 0) > 0 and (GetTime() - d.lastEvent) < 15
			end,
		},
		{
			label = tr("Numbers reaching the screen"),
			hint = tr("read the last drop reason"),
			pass = function()
				local d = diagnostics()
				return (d.lastDraw or 0) > 0 and (GetTime() - d.lastDraw) < 15
			end,
		},
		{
			label = tr("Blizzard text not doubling up"),
			hint = function()
				local state = NS.diagnostics or {}
				if (state.fctFailed or 0) > 0 then
					return tr("this client refused the CVar change")
				end
				local profile = db()
				if not profile or not profile.hideBlizzardFCT then
					return tr("turn on Hide Blizzard's own numbers")
				end
				if NS.GetBlizzardFCTStatus then
					local stopped, reason, localizedReason = NS:GetBlizzardFCTStatus()
					if not stopped and (localizedReason or reason) then return localizedReason or reason end
				end
				return tr("reload the UI")
			end,
			pass = function()
				local profile = db()
				if not profile or not profile.hideBlizzardFCT then return true end
				-- Read the client's own state, not the CVar we wrote: the whole 1.64 failure was
				-- a green check over a client that was still drawing.
				if not NS.GetBlizzardFCTStatus then return true end
				local stopped = NS:GetBlizzardFCTStatus()
				return stopped == true
			end,
		},
		{
			label = tr("No other addon drawing numbers"),
			hint = function()
				local rivals = NS.GetNumberRivals and NS:GetNumberRivals() or {}
				if #rivals == 0 then return tr("disable the other addon") end
				return (tr("%s is also drawing")):format(table.concat(rivals, ", "))
			end,
			pass = function()
				if not NS.GetNumberRivals then return true end
				return #NS:GetNumberRivals() == 0
			end,
		},
	}

	local checkRows = {}
	for index, check in ipairs(checks) do
		local rowY = -34 - (index - 1) * 23
		local stateDot = checksCard:CreateTexture(nil, "ARTWORK")
		stateDot:SetSize(7, 7)
		stateDot:SetPoint("TOPLEFT", 16, rowY - 3)
		W.Text(checksCard, check.label, 30, rowY, 300, "regular", 12, C.text)
		local state = W.Text(checksCard, "", 0, rowY, checksWidth - 40, "medium", 11, C.dim)
		state:SetPoint("TOPRIGHT", checksCard, "TOPRIGHT", -14, rowY)
		state:SetJustifyH("RIGHT")
		checkRows[#checkRows + 1] = { dot = stateDot, label = check.label, state = state, check = check }
	end

	local countersCard = CreateFrame("Frame", nil, content)
	countersCard:SetSize(CONTENT_WIDTH - checksWidth - 16, cardHeight)
	countersCard:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y)
	W.Panel(countersCard, C.card, C.line)

	local uptimeLabel = W.Upper(countersCard, tr("COUNTERS"), 14, -10, C.dim)

	local counters = {
		{ tr("Events received"), function() return tostring(diagnostics().events or 0) end },
		{ tr("Numbers drawn"), function() return tostring(diagnostics().drawn or 0) end },
		{ tr("Misses drawn"), function() return tostring(diagnostics().misses or 0) end },
		{ tr("Duplicates collapsed"), function() return tostring(diagnostics().duplicates or 0) end },
		{ tr("Secret amounts"), function() return tostring(diagnostics().secret or 0) end },
		{ tr("Client refusals"), function() return tostring(diagnostics().refused or 0) end },
		{
			tr("Active / pooled"),
			function()
				if not NS.GetPoolStats then return "-" end
				local pooled, active = NS:GetPoolStats()
				return ("%d / %d"):format(active, pooled)
			end,
		},
	}

	local counterRows = {}
	for index, entry in ipairs(counters) do
		local rowY = -34 - (index - 1) * 19
		W.Text(countersCard, entry[1], 14, rowY, 150, "regular", 11, C.dim)
		local value = W.Text(countersCard, "", 0, rowY, 100, "medium", 11, C.text)
		value:SetPoint("TOPRIGHT", countersCard, "TOPRIGHT", -14, rowY)
		value:SetJustifyH("RIGHT")
		counterRows[#counterRows + 1] = { region = value, getter = entry[2] }
	end

	local lastDropText = W.Text(countersCard, "", 14, -34 - 7 * 19 - 4, countersCard:GetWidth() - 28,
		"regular", 11, C.muted)

	y = y - cardHeight - 22

	-- Shadow and quick settings, in two columns ------------------------------
	local columnTop = y
	local columnWidth = math.floor((CONTENT_WIDTH - 16) / 2)
	ROW_WIDTH = columnWidth

	local leftY = section(content, columnTop, "TEXT SHADOW")
	leftY = toggle(content, leftY, "Text shadow", "textShadow",
		"Draws a shadow behind every number")
	leftY = slider(content, leftY, "Size", "shadow.size", 0.5, 2, 0.05,
		function(value) return ("%d%%"):format(math.floor(value * 100 + 0.5)) end, when("textShadow"))
	leftY = slider(content, leftY, "Distance", "shadow.distance", 0, 12, 0.5,
		function(value) return ("%.1f px"):format(value) end, when("textShadow"))
	leftY = slider(content, leftY, "Angle", "shadow.angle", 0, 360, 15,
		function(value) return ("%d°"):format(value) end, when("textShadow"))

	local rightColumn = CreateFrame("Frame", nil, content)
	rightColumn:SetPoint("TOPLEFT", content, "TOPLEFT", columnWidth + 16, columnTop)
	rightColumn:SetSize(columnWidth, 244)

	local rightY = section(rightColumn, 0, "QUICK SETTINGS")
	rightY = toggle(rightColumn, rightY, "Addon enabled", "enabled", "Turns all numbers on or off",
		function(value)
			if value then NS:Enable() else NS:Disable() end
		end)
	rightY = select(rightColumn, rightY, "Display mode", "displayMode", DISPLAY_MODE_OPTIONS, function()
		NS:RefreshScreenAnchors()
		NS:ApplyBlizzardFCT()
	end)
	rightY = select(rightColumn, rightY, "Combat filter", "attributionMode", ATTRIBUTION_MODE_OPTIONS,
		nil, restrictedOnly())
	rightY = toggle(rightColumn, rightY, "Hide Blizzard's own numbers", "hideBlizzardFCT",
		"Turns off all of Blizzard's own floating combat text, healing included: this client has no per-category switch. Untick, or disable the addon, to hand your settings back",
		function() NS:ApplyBlizzardFCT() end)

	ROW_WIDTH = CONTENT_WIDTH

	y = math.min(leftY, columnTop + rightY - 22)

	-- Exposed for the harness: it checks the status line and the check rows react.
	NS.settingsDashboard = { status = statusText, checks = checkRows, tiles = statTexts }

	-- Refresh ---------------------------------------------------------------
	pageRefreshHooks[#pageRefreshHooks + 1] = function()
		for _, entry in ipairs(statTexts) do
			entry.region:SetText(tostring(entry.getter() or ""))
		end
		for _, entry in ipairs(counterRows) do
			entry.region:SetText(tostring(entry.getter() or "0"))
		end
		uptimeLabel:SetText((tr("COUNTERS  ·  UP %s")):format(formatUptime(GetTime() - ((diagnostics()).startedAt or GetTime()))))

		local d = diagnostics()
		for _, row in ipairs(checkRows) do
			local passed = row.check.pass() and true or false
			local color = passed and C.good or C.warningText
			row.dot:SetColorTexture(color[1], color[2], color[3])
			local hint = row.check.hint
			if type(hint) == "function" then hint = hint() end
			row.state:SetText(passed and tr("OK") or hint)
			row.state:SetTextColor(color[1], color[2], color[3])
		end

		local failed = 0
		for _, row in ipairs(checkRows) do
			if not row.check.pass() then failed = failed + 1 end
		end

		local profile = db()
		local events = d.events or 0
		local drawn = d.drawn or 0

		local tone, message
		if not profile or not profile.enabled then
			tone, message = C.red, tr("The addon is disabled. Turn it on below.")
		elseif d.registered ~= true then
			tone, message = C.red, tr("No event source is subscribed. Reload the UI; if that fails, post the error log.")
		elseif events == 0 then
			tone = C.yellow
			message = tr("No combat events yet. Hit something; if this stays at zero, the event source is the problem.")
		elseif drawn == 0 then
			tone = C.yellow
			local dropLabel = NS.FormatDropReason and NS:FormatDropReason(d.lastDrop or "unknown") or tostring(d.lastDrop or "unknown")
			message = (tr("Events arrive but nothing is drawn. Last drop: %s.")):format(dropLabel)
		elseif failed > 0 then
			tone = C.yellow
			message = (tr("Working (%d events, %d numbers), but %d check(s) need attention.")):format(events, drawn, failed)
		else
			tone = C.good
			message = (tr("Working: %d events received, %d numbers drawn, %d dropped.")):format(events, drawn, droppedTotal())
		end

		dot:SetColorTexture(tone[1], tone[2], tone[3])
		statusText:SetText(message)
		statusText:SetTextColor(rgbOf(tone))

		if d.lastDrop then
			local count = (d.dropped or {})[d.lastDrop] or 0
			local dropLabel = NS.FormatDropReason and NS:FormatDropReason(d.lastDrop) or tostring(d.lastDrop)
			lastDropText:SetText((tr("Last drop: %s (%d)")):format(dropLabel, count))
		else
			lastDropText:SetText(tr("Nothing dropped."))
		end
	end

	return y
end

--------------------------------------------------------------------------------
-- General
--------------------------------------------------------------------------------

local function buildGeneral(content)
	local y = 0
	y = section(content, y, "WHERE NUMBERS APPEAR")

	y = select(content, y, "Display mode", "displayMode", DISPLAY_MODE_OPTIONS, function()
		NS:RefreshScreenAnchors()
		NS:ApplyBlizzardFCT()
	end)

	y = toggle(content, y, "Show text that is not on your target", "displayOffTargetText")
	y = toggle(content, y, "Use a separate off-target look", "useOffTargetAppearance")
	y = toggle(content, y, "Hide Blizzard's own numbers", "hideBlizzardFCT",
		"Turns off all of Blizzard's own floating combat text, healing included: this client has no per-category switch. Untick, or disable the addon, to hand your settings back",
		function() NS:ApplyBlizzardFCT() end)

	y = section(content, y, "WHAT COUNTS")

	y = toggle(content, y, "Show damage you take", "personal")
	y = toggle(content, y, "Only damage you deal or take", "personalOnly",
		"Ignores damage other players do to your target", nil, usable("personalOnly"))
	y = toggle(content, y, "Show misses and avoidance", "showMisses")

	y = section(content, y, "PLAYER ATTRIBUTION")

	y = select(content, y, "Damage & heal filter", "attributionMode", ATTRIBUTION_MODE_OPTIONS,
		nil, restrictedOnly())
	y = toggle(content, y, "Include your DoTs on off-targets", "attributePlayerDots",
		"Tracks Flame Shock, Serpent Sting, and other HARMFUL|PLAYER debuffs on non-target nameplates",
		nil, restrictedAttributionSub())
	y = toggle(content, y, "Include AoE on engaged mobs", "attributeAoeCasts",
		"Allows your AoE and ground spells to hit enemies you have threat on",
		nil, restrictedAttributionSub())
	y = toggle(content, y, "Include your pet's target", "attributePetTargets",
		"Attributes physical hits and misses on your pet's current target",
		nil, restrictedAttributionSub())

	y = section(content, y, "KINDS OF HIT")
	y = toggle(content, y, "Melee damage", "showMeleeDamage")
	y = toggle(content, y, "Spell damage", "showSpellDamage")
	y = toggle(content, y, "Ranged damage", "showRangedDamage")
	y = toggle(content, y, "Damage over time", "showPeriodicDamage")
	y = toggle(content, y, "Healing you cast", "showHealing",
		"Only shows heals from your own healing casts on friendly targets and yourself")
	y = toggle(content, y, "Pet damage", "showPetDamage",
		"Only the combat log names the source, so this switch does nothing on Forever", nil,
		usable("showPetDamage"))
	y = toggle(content, y, "Include absorbed amount", "showAbsorbDamage", nil, nil,
		usable("showAbsorbDamage"))
	y = toggle(content, y, "Show overkill amount", "shouldDisplayOverkill", nil, nil,
		usable("shouldDisplayOverkill"))

	y = slider(content, y, "Ignore hits below", "minDamage", 0, 5000, 10,
		function(value) return ("%d"):format(value) end)

	return y
end

--------------------------------------------------------------------------------
-- Numbers
--------------------------------------------------------------------------------

local function buildNumbers(content)
	local y = 0
	y = section(content, y, "FORMATTING")

	y = select(content, y, "Number style", "truncateMethod", TRUNCATE_OPTIONS)
	y = toggle(content, y, "Thousands separator", "commaSeperate")
	y = toggle(content, y, "Abbreviation letter (k / M)", "truncateLetter")

	y = section(content, y, "SIZE")

	y = slider(content, y, "Font size", "formatting.size", 5, 72, 1,
		function(value) return ("%d px"):format(value) end)
	y = slider(content, y, "Off-target size", "offTargetFormatting.size", 5, 72, 1,
		function(value) return ("%d px"):format(value) end, when("useOffTargetAppearance"))
	y = slider(content, y, "Text opacity", "formatting.alpha", 0.1, 1, 0.05,
		function(value) return ("%d%%"):format(math.floor(value * 100 + 0.5)) end)
	y = slider(content, y, "Off-target opacity", "offTargetFormatting.alpha", 0.1, 1, 0.05,
		function(value) return ("%d%%"):format(math.floor(value * 100 + 0.5)) end,
		when("useOffTargetAppearance"))

	y = section(content, y, "HIT FILTERING")

	y = slider(content, y, "Ignore hits below (static)", "sizing.hideSmallHitsThreshold", 0, 5000, 10,
		function(value) return ("%d"):format(value) end)
	y = toggle(content, y, "Scale down small hits", "sizing.smallHits",
		"Shrinks hits below your recent average damage", nil, usable("sizing.smallHits"))
	y = toggle(content, y, "Hide small hits entirely", "sizing.smallHitsHide", nil, nil,
		usable("sizing.smallHitsHide"))
	y = slider(content, y, "Small hit scale", "sizing.smallHitsScale", 0.1, 1, 0.05,
		function(value) return ("%.2fx"):format(value) end, usable("sizing.smallHitsScale"))

	y = section(content, y, "SIZE MODIFIERS")

	y = toggle(content, y, "Embiggen crits", "sizing.crits", nil, nil, nil)
	y = slider(content, y, "Crit scale", "sizing.critsScale", 1, 3, 0.05,
		function(value) return ("%.2fx"):format(value) end, nil)
	y = toggle(content, y, "Crit sizing for auto attacks", "sizing.autoattackcritsizing", nil, nil,
		nil)
	y = toggle(content, y, "Embiggen misses", "sizing.miss")
	y = slider(content, y, "Miss scale", "sizing.missScale", 1, 3, 0.05,
		function(value) return ("%.2fx"):format(value) end, when("sizing.miss"))

	return y
end

--------------------------------------------------------------------------------
-- Appearance
--------------------------------------------------------------------------------

-- Live preview: the same font, outline, size, colour and shadow the render path uses, so a
-- shadow can be tuned by looking at it instead of guessing. Both styles are shown because
-- off-target numbers use their own size and opacity.
local function buildPreview(content, y)
	local box = CreateFrame("Frame", nil, content)
	box:SetSize(CONTENT_WIDTH, 104)
	box:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
	W.Panel(box, C.field, C.line)

	local function sample(x, title, sizePath, alphaPath)
		local panel = CreateFrame("Frame", nil, box)
		panel:SetSize(280, 74)
		panel:SetPoint("TOPLEFT", box, "TOPLEFT", 14 + x, -8)
		W.Upper(panel, title, 0, 0, C.dim)

		local shadow = panel:CreateFontString(nil, "ARTWORK")
		local text = panel:CreateFontString(nil, "OVERLAY")
		text:SetPoint("CENTER", panel, "CENTER", 0, -10)
		shadow:SetPoint("CENTER", text, "CENTER", 0, 0)

		return { text = text, shadow = shadow, sizePath = sizePath, alphaPath = alphaPath }
	end

	local samples = {
		sample(0, tr("ON YOUR TARGET"), "formatting.size", "formatting.alpha"),
		sample(292, tr("OFF-TARGET"), "offTargetFormatting.size", "offTargetFormatting.alpha"),
	}

	W.Text(box, tr("Preview only. Numbers on screen use the same font, outline, colour and shadow."), nil, 0, CONTENT_WIDTH - 28, "regular", 11, C.dim)
		:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 14, 8)

	local function refreshSample(entry)
		local path = NS.GetFontPath and NS.GetFontPath(GetPath("font")) or (STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")
		local flags = GetPath("fontFlag") or ""
		-- Clamped so a 72px setting still fits the box; the real size is what draws.
		local size = math.min(tonumber(GetPath(entry.sizePath)) or 20, 32)
		local red, green, blue = NS.hexToRGB(GetPath("defaultColor") or "ffff00")

		entry.text:SetFont(path, size, flags)
		entry.text:SetText("1,234")
		entry.text:SetTextColor(red, green, blue)
		entry.text:SetAlpha(tonumber(GetPath(entry.alphaPath)) or 1)

		local shadow = entry.shadow
		if GetPath("textShadow") then
			local scale = tonumber(GetPath("shadow.size")) or 1
			local distance = tonumber(GetPath("shadow.distance")) or 0
			local angle = math.rad(tonumber(GetPath("shadow.angle")) or 315)
			local sr, sg, sb = NS.hexToRGB(GetPath("shadow.color") or "000000")

			shadow:SetFont(path, size * scale, flags)
			shadow:SetText("1,234")
			shadow:SetTextColor(sr, sg, sb)
			shadow:SetAlpha((tonumber(GetPath("shadow.alpha")) or 1) * (tonumber(GetPath(entry.alphaPath)) or 1))
			shadow:ClearAllPoints()
			shadow:SetPoint("CENTER", entry.text, "CENTER", distance * math.cos(angle), distance * math.sin(angle))
			shadow:Show()
		else
			shadow:SetAlpha(0)
			shadow:Hide()
		end
	end

	NS.settingsPreview = samples
	pageRefreshHooks[#pageRefreshHooks + 1] = function()
		for _, entry in ipairs(samples) do refreshSample(entry) end
	end
	for _, entry in ipairs(samples) do refreshSample(entry) end

	return y - 104 - 16
end

local function buildAppearance(content)
	local y = buildPreview(content, 0)
	y = section(content, y, "TYPE")

	y = select(content, y, "Font", "font", fontOptions(), function() NS:ResetFontPathCache() end)
	y = select(content, y, "Outline", "fontFlag", FLAG_OPTIONS)
	y = toggle(content, y, "Text shadow", "textShadow",
		"Draws a shadow behind every number, sized and placed below")

	y = section(content, y, "TEXT SHADOW")

	y = slider(content, y, "Shadow size", "shadow.size", 0.5, 2, 0.05,
		function(value) return ("%d%%"):format(math.floor(value * 100 + 0.5)) end, when("textShadow"))
	y = slider(content, y, "Shadow distance", "shadow.distance", 0, 12, 0.5,
		function(value) return ("%.1f px"):format(value) end, when("textShadow"))
	y = slider(content, y, "Shadow angle", "shadow.angle", 0, 360, 15,
		function(value) return ("%d°"):format(value) end, when("textShadow"))
	y = slider(content, y, "Shadow opacity", "shadow.alpha", 0, 1, 0.05,
		function(value) return ("%d%%"):format(math.floor(value * 100 + 0.5)) end, when("textShadow"))
	y = hexField(content, y, "Shadow colour (hex)", "shadow.color", when("textShadow"))

	y = section(content, y, "SPELL ICONS")

	y = toggle(content, y, "Show spell icons", "showIcon")
	y = toggle(content, y, "Icons only, no numbers", "showIconOnly", nil, nil, when("showIcon"))
	y = toggle(content, y, "Remove icon border", "removeBorder", nil, nil, when("showIcon"))
	y = slider(content, y, "Icon scale", "iconScale", 0.5, 2, 0.05,
		function(value) return ("%.2fx"):format(value) end, when("showIcon"))
	y = select(content, y, "Icon position", "iconPosition", ICON_POSITION_OPTIONS, nil, when("showIcon"))

	-- Always shown: without Masque it stays on the page, disabled, instead of vanishing and
	-- leaving the player hunting for a setting that is not there.
	local masque = LibStub and LibStub("Masque", true)
	y = toggle(content, y, "Let Masque style the icons", "enableMSQ",
		masque and "Masque styles the spell icons" or "Requires the Masque addon",
		nil, function() return masque ~= nil and GetPath("showIcon") and true or false end)

	y = section(content, y, "COLOURS")

	y = toggle(content, y, "Colour damage by school", "damageColor",
		"Only used when the ability colour is off", nil, function() return not GetPath("useAbilityColor") end)
	y = toggle(content, y, "Auto-attacks always white", "whiteAutoAttacks",
		"Draw melee swings, Auto Shot, and wand shots in white (#FFFFFF); turn off to use yellow physical school colour")
	y = toggle(content, y, "Use an ability colour", "useAbilityColor",
		"Draw abilities in one colour instead of their spell school colour", nil, nil)
	y = hexField(content, y, "Ability colour (hex)", "abilityColor", when("useAbilityColor"))
	y = hexField(content, y, "Normal hit colour (hex)", "defaultColor",
		function() return not GetPath("damageColor") and not GetPath("useAbilityColor") end)
	y = toggle(content, y, "Colour damage you take", "damageColorPersonal")
	y = hexField(content, y, "Your damage taken (hex)", "defaultColorPersonal",
		function() return not GetPath("damageColorPersonal") end)

	y = section(content, y, "CRIT AND MISS COLOURS")

	y = toggle(content, y, "Use a crit colour", "useCritColor",
		"Off: a crit keeps the colour of the hit (swings stay white, abilities keep their school colour)",
		nil, nil)
	y = hexField(content, y, "Crit colour (hex)", "critColor", when("useCritColor"))
	y = toggle(content, y, "Use a miss colour", "useMissColor")
	y = hexField(content, y, "Miss colour (hex)", "missColor", when("useMissColor"))
	y = toggle(content, y, "Use a miss colour on you", "useMissColorPersonal")
	y = hexField(content, y, "Miss colour on you (hex)", "missColorPersonal",
		when("useMissColorPersonal"))

	y = section(content, y, "HEALING COLOURS")

	y = hexField(content, y, "Heal colour (hex)", "healColor", when("showHealing"))
	y = toggle(content, y, "Use a heal crit colour", "useHealCritColor", nil, nil,
		when("showHealing"))
	y = hexField(content, y, "Heal crit colour (hex)", "healCritColor", healCritColor())

	return y
end

--------------------------------------------------------------------------------
-- Animations
--------------------------------------------------------------------------------

local function buildAnimations(content)
	local options = animationOptions()
	local y = 0

	y = section(content, y, "OUTGOING")

	y = select(content, y, "Ability hits", "animations.ability", options)
	y = select(content, y, "Critical hits", "animations.crit", options, nil, nil)
	y = select(content, y, "Auto attacks", "animations.autoattack", options, nil,
		nil)
	y = select(content, y, "Auto attack crits", "animations.autoattackcrit", options, nil,
		nil)
	y = select(content, y, "Miss / dodge / parry", "animations.miss", options)

	y = section(content, y, "ON YOU")

	y = select(content, y, "Damage you take", "animationsPersonal.normal", options)
	y = select(content, y, "Critical hits on you", "animationsPersonal.crit", options, nil,
		nil)
	y = select(content, y, "Misses on you", "animationsPersonal.miss", options)

	y = section(content, y, "HEALING")

	y = select(content, y, "Heals", "animations.heal", options)
	y = select(content, y, "Heal crits", "animations.healCrit", options)

	y = section(content, y, "TIMING")

	y = slider(content, y, "Animation speed", "animations.animationspeed", 0.2, 5, 0.1,
		function(value) return ("%.1fs"):format(value) end)
	y = slider(content, y, "Fireworks radius", "animations.fireworksRadius", 20, 300, 5,
		function(value) return ("%d"):format(value) end)
	y = slider(content, y, "Fireworks duration", "animations.fireworksDuration", 0.2, 5, 0.1,
		function(value) return ("%.1fs"):format(value) end)

	return y
end

--------------------------------------------------------------------------------
-- Position
--------------------------------------------------------------------------------

local function buildPosition(content)
	local y = 0
	y = section(content, y, "NAMEPLATE OFFSET")

	y = slider(content, y, "Horizontal", "xOffset", -300, 300, 1, function(value) return ("%d"):format(value) end)
	y = slider(content, y, "Vertical", "yOffset", -300, 300, 1, function(value) return ("%d"):format(value) end)

	y = section(content, y, "ON YOU")

	y = select(content, y, "Where they are mounted", "personalAnchor", PERSONAL_ANCHOR_OPTIONS,
		function()
			if NS.RefreshScreenAnchors then NS:RefreshScreenAnchors() end
		end)

	y = section(content, y, "OFFSET ON YOU")

	y = slider(content, y, "Horizontal", "xOffsetPersonal", -600, 600, 1, function(value) return ("%d"):format(value) end)
	y = slider(content, y, "Vertical", "yOffsetPersonal", -600, 600, 1, function(value) return ("%d"):format(value) end)

	y = section(content, y, "SCATTER")

	y = slider(content, y, "Horizontal variance", "xVariance", 0, 120, 1, function(value) return ("%d"):format(value) end)
	y = slider(content, y, "Vertical variance", "yVariance", 0, 120, 1, function(value) return ("%d"):format(value) end)

	y = section(content, y, "SCREEN AREAS")
	W.Text(content, tr("Used when the display mode is Screen."), 0, y, CONTENT_WIDTH, "regular", 12, C.muted)
	y = y - 22

	y = slider(content, y, "Outgoing horizontal", "screen.outgoingX", -900, 900, 5,
		function(value) return ("%d"):format(value) end, screenMode())
	y = slider(content, y, "Outgoing vertical", "screen.outgoingY", -600, 600, 5,
		function(value) return ("%d"):format(value) end, screenMode())
	y = slider(content, y, "Incoming horizontal", "screen.incomingX", -900, 900, 5,
		function(value) return ("%d"):format(value) end, screenMode())
	y = slider(content, y, "Incoming vertical", "screen.incomingY", -600, 600, 5,
		function(value) return ("%d"):format(value) end, screenMode())

	y = section(content, y, "ICON OFFSET")

	y = slider(content, y, "Icon horizontal", "xOffsetIcon", -100, 100, 1, function(value) return ("%d"):format(value) end)
	y = slider(content, y, "Icon vertical", "yOffsetIcon", -100, 100, 1, function(value) return ("%d"):format(value) end)

	y = section(content, y, "LAYERING")

	y = select(content, y, "Target numbers", "strata.target", strataOptions())
	y = select(content, y, "Off-target numbers", "strata.offTarget", strataOptions(), nil,
		function() return not GetPath("modOffTargetStrata") end)
	y = toggle(content, y, "Keep off-target one layer below", "modOffTargetStrata",
		"Off-target numbers are drawn one stratum under the target's")

	return y
end

--------------------------------------------------------------------------------
-- Filters
--------------------------------------------------------------------------------

local function buildFilters(content)
	local y = 0
	y = section(content, y, "SPELL FILTER")

	y = toggle(content, y, "Enable the spell filter", "filterEnabled")
	y = toggle(content, y, "Hide listed spells instead of allowing them", "inverseSpellFilter")

	W.Text(content, tr("One spell name or ID per line. Use 'melee' for white swings and 'missed' for misses/avoidance."), 0, y, CONTENT_WIDTH, "regular", 12, C.muted)
	y = y - 22

	local box = CreateFrame("EditBox", nil, content)
	box:SetSize(CONTENT_WIDTH - 8, 110)
	box:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
	box:SetMultiLine(true)
	box:SetAutoFocus(false)
	box:SetMaxLetters(65535)
	W.SetFont(box, "regular", 13)
	box:SetTextInsets(8, 8, 6, 6)
	box:SetTextColor(C.text[1], C.text[2], C.text[3])
	W.Panel(box, C.field, C.edge)
	box:SetText(GetPath("filter") or "")
	box:SetScript("OnEditFocusLost", function(self)
		NS:updateFilterTable(self:GetText() or "")
	end)
	function box:Refresh()
		self:SetText(GetPath("filter") or "")
	end
	do
		local function apply(value)
			NS:updateFilterTable(tostring(value or ""))
		end
		declareControl("text", "filter", apply, {
			label = tr("Spell filter list"),
			rawLabel = "Spell filter list",
			tip = tr("One spell name or ID per line. Use 'melee' for white swings and 'missed' for misses/avoidance."),
			rawTip = "One spell name or ID per line. Use 'melee' for white swings and 'missed' for misses/avoidance.",
			section = currentSection.title,
			rawSection = currentSection.rawTitle,
			multiline = true,
			keywords = "melee missed 平砍 白字 未命中 技能过滤 法術過濾",
		})
	end
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	track(box)
	y = y - 122

	y = section(content, y, "NPC FILTER")

	y = toggle(content, y, "Hide listed NPCs instead of allowing them", "inverseNPCFilter")

	W.Text(content, tr("One NPC ID per line (e.g. 23682)."), 0, y, CONTENT_WIDTH, "regular", 12, C.muted)
	y = y - 22

	local npcBox = CreateFrame("EditBox", nil, content)
	npcBox:SetSize(CONTENT_WIDTH - 8, 80)
	npcBox:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
	npcBox:SetMultiLine(true)
	npcBox:SetAutoFocus(false)
	npcBox:SetMaxLetters(65535)
	W.SetFont(npcBox, "regular", 13)
	npcBox:SetTextInsets(8, 8, 6, 6)
	npcBox:SetTextColor(C.text[1], C.text[2], C.text[3])
	W.Panel(npcBox, C.field, C.edge)
	npcBox:SetText(GetPath("npcFilter") or "")
	npcBox:SetScript("OnEditFocusLost", function(self)
		NS:updateNPCFilterTable(self:GetText() or "")
	end)
	function npcBox:Refresh()
		self:SetText(GetPath("npcFilter") or "")
	end
	do
		local function apply(value)
			NS:updateNPCFilterTable(tostring(value or ""))
		end
		declareControl("text", "npcFilter", apply, {
			label = tr("NPC filter list"),
			rawLabel = "NPC filter list",
			tip = tr("One NPC ID per line (e.g. 23682)."),
			rawTip = "One NPC ID per line (e.g. 23682).",
			section = currentSection.title,
			rawSection = currentSection.rawTitle,
			multiline = true,
			keywords = "npc 怪物 首领 首領 过滤 過濾",
		})
	end
	npcBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	track(npcBox)
	y = y - 92

	return y
end

--------------------------------------------------------------------------------
-- About
--------------------------------------------------------------------------------

local function buildAbout(content)
	W.Image(content, LOGO, 132, 132, 0, -6)

	local x = 152
	W.Text(content, "NameplateSCT", x, -14, CONTENT_WIDTH - x, "semibold", 20, C.bright)
	W.Text(content, (tr("Version %s")):format(addonVersion()), x, -42, CONTENT_WIDTH - x, "regular", 13, C.muted)
	W.Text(content, tr("Scrolling combat text driven from nameplates."), x, -62, CONTENT_WIDTH - x, "regular", 13, C.dim)

	local displayModeValue = GetPath("displayMode") or "nameplates"
	local displayModeText = displayModeValue == "screen" and tr("Screen") or tr("Nameplates")

	local y = -94
	local rows = {
		{ tr("Client"), clientLabel() },
		{ tr("Combat source"), sourceLabel() },
		{ tr("Display mode"), displayModeText },
		{ tr("Settings"), "/nsct" },
		{ tr("Profiles"), tr("AceDB profiles, managed below") },
	}

	for _, entry in ipairs(rows) do
		W.Text(content, entry[1], x, y, 120, "medium", 13, C.dim)
		W.Text(content, entry[2], x + 126, y, CONTENT_WIDTH - x - 126, "medium", 13, C.text)
		y = y - 24
	end

	y = -268
	y = section(content, y, "PROFILE")

	local resetArmed = false
	local resetButton
	resetButton = W.Button(content, tr("Reset this profile to defaults"), 250, 32, function()
		-- Destructive and immediate: the first click asks, the second one acts.
		if not resetArmed then
			resetArmed = true
			resetButton.label:SetText(tr("Click again to confirm"))
			if NS.SetStatus then NS:SetStatus(tr("This erases every setting in the current profile."), "warning") end
			return
		end
		resetArmed = false
		resetButton.label:SetText(tr("Reset this profile to defaults"))
		if not (NS.db and NS.db.ResetProfile) then return end
		NS.db:ResetProfile()
		if NS.Print then NS:Print(tr("NameplateSCT: profile reset to defaults.")) end
		NS:RefreshScreenAnchors()
		NS:ApplyBlizzardFCT()
		NS:RefreshSettings()
		if NS.SetStatus then NS:SetStatus(tr("Profile reset to defaults."), "good") end
	end)
	resetButton:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)

	local profilesButton = W.Button(content, tr("Manage profiles (AceDB)"), 250, 32, function()
		if NS.OpenLegacyOptions then NS:OpenLegacyOptions() end
	end, "quiet")
	profilesButton:SetPoint("TOPLEFT", content, "TOPLEFT", 262, y)

	y = y - 48
	W.Text(content, tr("Default colours are also used when school colouring is off."), 0, y, CONTENT_WIDTH, "regular", 12, C.dim)
	y = y - 20

	return y - 40
end


--------------------------------------------------------------------------------
-- Backup: export and import
--------------------------------------------------------------------------------
-- A plain `path=value` block, one setting per line. Import only ever writes keys that exist
-- in the schema and whose stored type matches the default, so a pasted block cannot inject a
-- key or a type - and nothing is ever executed the way loadstring would.

local BACKUP_HEADER = "NameplateSCT settings v1"

local function collectPaths(node, prefix, out)
	for key, value in pairs(node) do
		local path = prefix == "" and key or (prefix .. "." .. key)
		if type(value) == "table" then
			collectPaths(value, path, out)
		else
			out[#out + 1] = path
		end
	end
	return out
end

local function escapeValue(value)
	local text = tostring(value)
	text = text:gsub("\\", "\\\\"):gsub("\r", ""):gsub("\n", "\\n")
	return text
end

local function unescapeValue(text)
	text = text:gsub("\\n", "\n")
	text = text:gsub("\\\\", "\\")
	return text
end

--- Serialise the current profile, one setting per line.
---@return string
function NS:ExportSettings()
	local defaultsProfile = NS.defaults and NS.defaults.profile
	if not defaultsProfile then return BACKUP_HEADER end

	local paths = collectPaths(defaultsProfile, "", {})
	table.sort(paths)

	local lines = { BACKUP_HEADER }
	for _, path in ipairs(paths) do
		local value = GetPath(path)
		if value ~= nil then
			lines[#lines + 1] = path .. "=" .. escapeValue(value)
		end
	end
	return table.concat(lines, "\n")
end

--- Apply a settings block. Returns how many were applied and how many were refused.
---@param text string?
---@return number applied, number refused
function NS:ImportSettings(text)
	local defaultsProfile = NS.defaults and NS.defaults.profile
	if not defaultsProfile or type(text) ~= "string" then return 0, 0 end

	local lines = {}
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		lines[#lines + 1] = (line:gsub("\r", ""))
	end

	if (lines[1] or "") ~= BACKUP_HEADER then return 0, -1 end

	local applied, refused = 0, 0
	for index = 2, #lines do
		local path, raw = lines[index]:match("^([%w_%.]+)=(.*)$")
		local fallback = path and defaultValue(path)
		-- `false` and `0` are real defaults, so only nil means "not a setting of ours".
		if fallback == nil then
			refused = refused + 1
		else
			-- Some keys change representation at runtime (the strata settings hold an index
			-- number while their default is the name), so the live value's type wins.
			local current = GetPath(path)
			local expect = current ~= nil and type(current) or type(fallback)

			local value
			if expect == "boolean" then
				if raw == "true" or raw == "false" then value = raw == "true" end
			elseif expect == "number" then
				value = tonumber(raw)
			else
				value = unescapeValue(raw)
			end

			if value == nil then
				refused = refused + 1
			else
				SetPath(path, value)
				applied = applied + 1
			end
		end
	end

	return applied, refused
end

local function buildBackup(content)
	local y = 0
	y = section(content, y, "EXPORT")

	W.Text(content, tr("Keep a copy of your look, or share it. Select the block and press Ctrl+C to copy it."),
		0, y, ROW_WIDTH, "regular", 12, C.muted)
	y = y - 22

	local exportBox = CreateFrame("EditBox", nil, content)
	exportBox:SetSize(ROW_WIDTH - 8, 150)
	exportBox:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
	exportBox:SetMultiLine(true)
	exportBox:SetAutoFocus(false)
	exportBox:SetMaxLetters(65535)
	W.SetFont(exportBox, "regular", 12)
	exportBox:SetTextInsets(8, 8, 6, 6)
	exportBox:SetTextColor(C.text[1], C.text[2], C.text[3])
	W.Panel(exportBox, C.field, C.edge)
	exportBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	y = y - 158

	local generate = W.Button(content, tr("Generate"), 140, 28, function()
		exportBox:SetText(NS:ExportSettings())
		exportBox:SetFocus()
		exportBox:HighlightText()
		NS:SetStatus(tr("Settings block generated and selected; press Ctrl+C."), "good")
	end, "accent")
	generate:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)

	local copy = W.Button(content, tr("Select all"), 140, 28, function()
		exportBox:SetFocus()
		exportBox:HighlightText()
	end, "quiet")
	copy:SetPoint("TOPLEFT", content, "TOPLEFT", 148, y)

	y = y - 28 - 22
	y = section(content, y, "IMPORT")

	W.Text(content, tr("Paste a block above into this box and press Import. Only settings this addon knows are applied."),
		0, y, ROW_WIDTH, "regular", 12, C.muted)
	y = y - 22

	local importBox = CreateFrame("EditBox", nil, content)
	importBox:SetSize(ROW_WIDTH - 8, 150)
	importBox:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
	importBox:SetMultiLine(true)
	importBox:SetAutoFocus(false)
	importBox:SetMaxLetters(65535)
	W.SetFont(importBox, "regular", 12)
	importBox:SetTextInsets(8, 8, 6, 6)
	importBox:SetTextColor(C.text[1], C.text[2], C.text[3])
	W.Panel(importBox, C.field, C.edge)
	importBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	y = y - 158

	local armed = false
	local importButton
	importButton = W.Button(content, tr("Import"), 140, 28, function()
		if not armed then
			armed = true
			importButton.label:SetText(tr("Click again"))
			NS:SetStatus(tr("Importing overwrites the current profile."), "warning")
			return
		end
		armed = false
		importButton.label:SetText(tr("Import"))

		local applied, refused = NS:ImportSettings(importBox:GetText() or "")
		if refused < 0 then
			NS:SetStatus(tr("That does not look like a NameplateSCT settings block."), "warning")
			return
		end

		NS:updateFilterTable(GetPath("filter") or "")
		NS:updateNPCFilterTable(GetPath("npcFilter") or "")
		NS:ResetFontPathCache()
		NS:RefreshScreenAnchors()
		NS:ApplyBlizzardFCT()
		NS:RefreshSettings()
		NS:SetStatus((tr("Imported %d settings, ignored %d.")):format(applied, refused),
			refused > 0 and "warning" or "good")
	end)
	importButton:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)

	y = y - 28 - 18

	return y
end

-- The search page is only a container; its rows are the live controls, added by
-- NS:SearchSettings as the query changes.
buildSearch = function(content)
	searchHint = W.Text(content, tr("Type to search every setting."), 0, -4, CONTENT_WIDTH, "regular", 13, C.dim)
	return 0
end

newPage("dashboard", "Dashboard", "Live counters, the usual causes when nothing draws, and the settings you change most.", "OVERVIEW").build = buildDashboard
newPage("general", "General", "Where numbers appear and which hits are counted.", "DISPLAY").build = buildGeneral
newPage("numbers", "Numbers", "Formatting, size and the filters that drop small hits.", "DISPLAY").build = buildNumbers
newPage("appearance", "Appearance", "Type, spell icons and colours.", "DISPLAY").build = buildAppearance
newPage("animations", "Animations", "Which animation each kind of hit uses.", "DISPLAY").build = buildAnimations
newPage("position", "Position", "Offsets, scatter and the two screen areas.", "DISPLAY").build = buildPosition
newPage("filters", "Filters", "Spell and NPC lists the addon should ignore.", "DATA").build = buildFilters
newPage("about", "About", "Version, client details and profile management.", "ABOUT").build = buildAbout
newPage("backup", "Backup", "Copy your settings, or paste a block back in.", "DATA").build = buildBackup
newPage("search", "Search", "Every setting that matches what you type in the box above.", "", true).build = buildSearch

for _, page in ipairs(pages) do pageById[page.id] = page end

--------------------------------------------------------------------------------
-- Search
--------------------------------------------------------------------------------
-- One live row per setting, created the first time it matches and then only moved and shown
-- or hidden. Typing cannot leak frames, and every result is the real control, not a copy.

local searchRows = {}
local pageBeforeSearch = "dashboard"

NS.settingsSearchRows = searchRows

local function searchRowFor(content, control)
	local height = ROW
	local row, widget

	if control.kind == "slider" then
		height = SLIDER_ROW
		row, widget = W.SliderRow(content, 0, control.label, control.min or 0, control.max or 100,
			control.step or 1, function() return GetPath(control.path) end, control.set,
			CONTENT_WIDTH, control.formatter, control.enabled)
	elseif control.kind == "select" then
		row, widget = W.SelectRow(content, 0, control.label, control.options or {},
			function() return GetPath(control.path) end, control.set, CONTENT_WIDTH, control.enabled)
	elseif control.kind == "hex" then
		height = SLIDER_ROW
		row, widget = W.ColourRow(content, 0, control.label,
			function() return GetPath(control.path) end, control.set, CONTENT_WIDTH,
			control.normalize, control.enabled)
	elseif control.kind == "text" and control.multiline then
		height = 122
		row = CreateFrame("Frame", nil, content)
		row:SetSize(CONTENT_WIDTH, height)
		row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)

		W.Text(row, control.label, 0, -6, CONTENT_WIDTH, "medium", 14, C.text)
		local box = CreateFrame("EditBox", nil, row)
		box:SetSize(CONTENT_WIDTH - 8, 82)
		box:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -30)
		box:SetMultiLine(true)
		box:SetAutoFocus(false)
		box:SetMaxLetters(65535)
		W.SetFont(box, "regular", 13)
		box:SetTextInsets(8, 8, 6, 6)
		box:SetTextColor(C.text[1], C.text[2], C.text[3])
		W.Panel(box, C.field, C.edge)
		box:SetScript("OnEscapePressed", function(self)
			self:ClearFocus()
			self:SetText(GetPath(control.path) or "")
		end)
		box:SetScript("OnEditFocusLost", function(self)
			control.set(self:GetText() or "")
		end)
		function box:Refresh()
			self:SetText(GetPath(control.path) or "")
		end
		box:Refresh()
		widget = box
	elseif control.kind == "text" then
		height = SLIDER_ROW
		row, widget = W.EditRow(content, 0, control.label,
			function() return GetPath(control.path) end, control.set, CONTENT_WIDTH, nil, control.enabled)
	else
		row, widget = W.ToggleRow(content, 0, control.label,
			function() return GetPath(control.path) end, control.set, CONTENT_WIDTH, control.tip, control.enabled)
	end

	track(widget)
	return { row = row, widget = widget, height = height }
end

local function matchesQuery(control, tokens)
	local text = control.searchText or asciiLower(tostring(control.label or "") .. " " .. tostring(control.path or ""))
	for _, token in ipairs(tokens) do
		if not text:find(token, 1, true) then return false end
	end
	return true
end

--- Show every setting matching a query. Returns the number of matches.
---@param query string?
---@return number
function NS:SearchSettings(query)
	if not frame or not frame.pages or not frame.pages.search then return 0 end

	local viewport = ensurePage("search")
	if not viewport or not viewport.content then return 0 end

	local content = viewport.content
	local tokens = {}
	for token in asciiLower(query or ""):gmatch("%S+") do tokens[#tokens + 1] = token end

	for _, entry in pairs(searchRows) do entry.row:Hide() end

	local found, y = 0, 0
	if #tokens > 0 then
		for _, page in ipairs(pages) do
			if not page.hidden and page.id ~= "search" then
				ensurePage(page.id)
			end
		end

		local orderedControls = {}
		local byPath = {}
		for _, control in ipairs(NS.settingsControls or {}) do
			local existing = byPath[control.path]
			if not existing then
				byPath[control.path] = control
				orderedControls[#orderedControls + 1] = control
			elseif existing.page == "dashboard" and control.page ~= "dashboard" then
				for index, item in ipairs(orderedControls) do
					if item == existing then
						orderedControls[index] = control
						break
					end
				end
				byPath[control.path] = control
			end
		end

		for _, control in ipairs(orderedControls) do
			if matchesQuery(control, tokens) then
				local entry = searchRows[control.path]
				if not entry then
					entry = searchRowFor(content, control)
					searchRows[control.path] = entry
				end

				entry.row:ClearAllPoints()
				entry.row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
				entry.row:Show()
				if entry.widget.Refresh then entry.widget:Refresh() end
				y = y - entry.height
				found = found + 1
			end
		end
	end

	if searchHint then
		if found > 0 then
			searchHint:Hide()
		else
			searchHint:Show()
			searchHint:SetText(#tokens == 0 and tr("Type to search every setting.")
				or tr("No setting matches that."))
		end
	end

	viewport:SetContentHeight(-y + 24)
	if viewport.ResetScroll then viewport:ResetScroll() end
	return found
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------

local function createFrame()
	local created = CreateFrame("Frame", "NameplateSCTSettingsFrame", UIParent)
	created:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
	created:SetPoint("CENTER")
	created:SetFrameStrata("DIALOG")
	created:SetToplevel(true)
	created:SetClampedToScreen(true)
	created:SetMovable(true)
	created:EnableMouse(true)

	-- The layout is designed at 1200x800. On a smaller screen the whole window scales down
	-- rather than running off the edge; on a larger one it stays at design size.
	local screenWidth = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 0
	local screenHeight = (UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 0
	local fit = 1
	if screenWidth > 0 and screenHeight > 0 then
		fit = math.min(1, (screenWidth - 60) / WINDOW_WIDTH, (screenHeight - 80) / WINDOW_HEIGHT)
		if fit < 0.6 then fit = 0.6 end
	end
	created:SetScale(fit)
	created.fitScale = fit
	created:RegisterForDrag("LeftButton")
	created:SetScript("OnDragStart", created.StartMoving)
	created:SetScript("OnDragStop", created.StopMovingOrSizing)
	created:Hide()
	created:SetScript("OnShow", function() NS:SetDashboardTicker(true) end)
	created:SetScript("OnHide", function()
		NS:SetDashboardTicker(false)
		if W.CloseSelect then W.CloseSelect() end
	end)
	W.Panel(created, C.window, C.edge)

	-- Title bar -------------------------------------------------------------
	local titleBar = CreateFrame("Frame", nil, created)
	titleBar:SetPoint("TOPLEFT", 1, -1)
	titleBar:SetPoint("TOPRIGHT", -1, -1)
	titleBar:SetHeight(HEADER_HEIGHT)
	W.Panel(titleBar, C.sidebar, nil)

	W.Image(titleBar, LOGO, 36, 36, 18, -16)

	local version = addonVersion()
	local subtitleText = clientLabel() .. "  ·  " .. sourceLabel() .. (version ~= "" and ("  ·  v" .. version) or "")
	W.Text(titleBar, "NameplateSCT", 66, -12, nil, "semibold", 19, C.bright)
	created.subtitle = W.Text(titleBar, subtitleText, 66, -38, 500, "regular", 12, C.dim)

	local close = W.CloseButton(titleBar, function() created:Hide() end)
	close:SetPoint("RIGHT", titleBar, "RIGHT", -14, 0)

	-- Search lives in the title bar, where an application puts it.
	local searchBox = CreateFrame("EditBox", nil, titleBar)
	searchBox:SetSize(300, 26)
	searchBox:SetPoint("RIGHT", close, "LEFT", -16, 0)
	searchBox:SetAutoFocus(false)
	W.SetFont(searchBox, "regular", 13)
	searchBox:SetTextColor(C.text[1], C.text[2], C.text[3])
	searchBox:SetTextInsets(10, 10, 0, 0)
	searchBox:SetMaxLetters(64)
	W.Panel(searchBox, C.field, C.edge)
	created.searchBox = searchBox

	local searchPlaceholder = W.Text(titleBar, tr("Search settings..."), nil, 0, 260, "regular", 13, C.dim)
	searchPlaceholder:SetPoint("LEFT", searchBox, "LEFT", 11, 0)
	searchPlaceholder:SetJustifyV("MIDDLE")
	created.searchPlaceholder = searchPlaceholder

	local function updatePlaceholder()
		if (searchBox:GetText() or "") == "" then
			searchPlaceholder:Show()
		else
			searchPlaceholder:Hide()
		end
	end

	searchBox:SetScript("OnTextChanged", function(self)
		updatePlaceholder()
		local text = self:GetText() or ""
		if text ~= "" and selectedPageId ~= "search" then
			pageBeforeSearch = selectedPageId or "dashboard"
			created:SelectPage("search")
		end
		NS:SearchSettings(text)
	end)
	searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	searchBox:SetScript("OnEscapePressed", function(self)
		self:SetText("")
		self:ClearFocus()
		updatePlaceholder()
		NS:SearchSettings("")
		if selectedPageId == "search" then
			created:SelectPage(pageBeforeSearch or "dashboard")
		end
	end)
	searchBox:SetScript("OnEditFocusGained", function() if searchBox._ring then searchBox._ring:SetVertexColor(C.accent[1], C.accent[2], C.accent[3]) end end)
	searchBox:SetScript("OnEditFocusLost", function() if searchBox._ring then searchBox._ring:SetVertexColor(C.edge[1], C.edge[2], C.edge[3]) end end)
	updatePlaceholder()

	local rule = titleBar:CreateTexture(nil, "ARTWORK")
	rule:SetColorTexture(C.accent[1], C.accent[2], C.accent[3])
	rule:SetHeight(1)
	rule:SetAlpha(0.5)
	rule:SetPoint("BOTTOMLEFT", titleBar, "BOTTOMLEFT", 0, 0)
	rule:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT", 0, 0)

	-- Sidebar ---------------------------------------------------------------
	local sidebar = CreateFrame("Frame", nil, created)
	sidebar:SetPoint("TOPLEFT", 1, -HEADER_HEIGHT)
	sidebar:SetPoint("BOTTOMLEFT", 1, 1)
	sidebar:SetWidth(SIDEBAR_WIDTH)
	W.Panel(sidebar, C.sidebar, nil)

	local sideRule = sidebar:CreateTexture(nil, "ARTWORK")
	sideRule:SetColorTexture(C.line[1], C.line[2], C.line[3])
	sideRule:SetWidth(1)
	sideRule:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, 0)
	sideRule:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", 0, 0)

	created.navButtons = {}
	local navY = -14
	local lastGroup
	for _, page in ipairs(pages) do
		if not page.hidden and page.group ~= "" and page.group ~= lastGroup then
			lastGroup = page.group
			W.Upper(sidebar, page.group, 14, navY, C.dim)
			navY = navY - 20
		end
		if not page.hidden then
			local button = W.NavButton(sidebar, page.title, SIDEBAR_WIDTH - 20, 32, function()
				created:SelectPage(page.id)
			end)
			button:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 10, navY)
			created.navButtons[page.id] = button
			navY = navY - 34
		end
	end

	local hint = W.Text(sidebar, tr("/nsct  ·  ESC to close"), 14, 0, SIDEBAR_WIDTH - 28, "regular", 11, C.dim)
	hint:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 14, 28)

	if version ~= "" then
		local build = W.Text(sidebar, "v" .. version, 14, 0, SIDEBAR_WIDTH - 28, "regular", 11, C.disabledText)
		build:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 14, 12)
	end

	-- Page header: every page states what it is for.
	local contentHeader = CreateFrame("Frame", nil, created)
	contentHeader:SetPoint("TOPLEFT", created, "TOPLEFT", SIDEBAR_WIDTH + PAD_LEFT, -HEADER_HEIGHT - 12)
	contentHeader:SetPoint("TOPRIGHT", created, "TOPRIGHT", -PAD_RIGHT - 18, -HEADER_HEIGHT - 12)
	contentHeader:SetHeight(46)

	created.pageTitle = W.Text(contentHeader, "", 0, 0, CONTENT_WIDTH - 120, "semibold", 18, C.bright)
	created.pageDescription = W.Text(contentHeader, "", 0, -24, CONTENT_WIDTH - 110, "regular", 12, C.muted)

	local resetPage = W.Button(contentHeader, tr("Reset page"), 96, 24, function()
		if NS.ResetPage then NS:ResetPage(selectedPageId) end
	end, "quiet")
	resetPage:SetPoint("TOPRIGHT", contentHeader, "TOPRIGHT", 0, 2)
	resetPage.tooltip = tr("Set every option on this page back to its default")
	created.resetPageButton = resetPage

	-- Footer: a status line. A control that rejects a value has to say so somewhere the
	-- player is already looking.
	local footer = CreateFrame("Frame", nil, created)
	footer:SetPoint("BOTTOMLEFT", created, "BOTTOMLEFT", 1, 1)
	footer:SetPoint("BOTTOMRIGHT", created, "BOTTOMRIGHT", -1, 1)
	footer:SetHeight(FOOTER_HEIGHT)
	W.Panel(footer, C.sidebar, nil)

	local footerRule = footer:CreateTexture(nil, "ARTWORK")
	footerRule:SetColorTexture(C.line[1], C.line[2], C.line[3])
	footerRule:SetHeight(1)
	footerRule:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 0)
	footerRule:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, 0)

	created.statusText = W.Text(footer, tr("Changes apply immediately."), nil, 0, CONTENT_WIDTH, "regular", 12, C.muted)
	created.statusText:SetPoint("LEFT", footer, "LEFT", SIDEBAR_WIDTH + PAD_LEFT - 1, 0)
	created.statusText:SetJustifyV("MIDDLE")

	local footerInfo = W.Text(footer, clientLabel() .. "  ·  " .. sourceLabel(), nil, 0, 260, "regular", 12, C.dim)
	footerInfo:SetPoint("RIGHT", footer, "RIGHT", -PAD_RIGHT - 18, 0)
	footerInfo:SetJustifyH("RIGHT")

	-- Content ---------------------------------------------------------------
	created.pages = {}
	for _, page in ipairs(pages) do
		local viewport = W.ScrollPage(created, CONTENT_WIDTH + 12, VIEWPORT_HEIGHT)
		viewport:SetPoint("TOPLEFT", created, "TOPLEFT", SIDEBAR_WIDTH + PAD_LEFT, -CONTENT_TOP)
		viewport:Hide()
		created.pages[page.id] = viewport
	end

	created.SelectPage = function(self, id)
		ensurePage(id)
		for pageId, viewport in pairs(self.pages) do
			if pageId == id then viewport:Show() else viewport:Hide() end
		end
		for pageId, button in pairs(self.navButtons) do
			button:SetSelected(pageId == id)
		end

		local page = pageById[id]
		if page then
			self.pageTitle:SetText(page.title)
			self.pageDescription:SetText(page.description)
		end
		self.resetPageButton:Show()

		selectedPageId = id
		if self.pages[id] and self.pages[id].ResetScroll then self.pages[id]:ResetScroll() end
		if W.CloseSelect then W.CloseSelect() end
		NS:RefreshSettings()
	end

	return created
end

--------------------------------------------------------------------------------
-- Page construction, lazily and once
--------------------------------------------------------------------------------

function ensurePage(id)
	if not frame then return end
	local viewport = frame.pages[id]
	local page = pageById[id]
	if not viewport or not page or viewport.built then return viewport end

	buildingPage = id
	local used = page.build(viewport.content)
	buildingPage = nil
	viewport:SetContentHeight(-used + 24)
	viewport.built = true
	return viewport
end

--- One line of feedback in the footer. Every path that validates input reports here.
function NS:SetStatus(text, tone)
	if not frame or not frame.statusText then return end
	frame.statusText:SetText(text)
	local color = tone == "warning" and C.warningText or (tone == "good" and C.good) or C.muted
	frame.statusText:SetTextColor(color[1], color[2], color[3])
end

--- Put every setting owned by one page back to its default. The page a control belongs to
-- is recorded while that page is built, so this cannot drift from what is on screen.
function NS:ResetPage(id)
	if not id or not NS.defaults then return end

	local reset = 0
	refreshing = true
	for _, control in ipairs(NS.settingsControls) do
		if control.page == id then
			local value = defaultValue(control.path)
			if value ~= nil then
				control.set(value)
				reset = reset + 1
			end
		end
	end
	refreshing = false

	NS:RefreshSettings()
	NS:SetStatus(reset > 0 and (tr("Reset %d setting(s) on this page.")):format(reset)
		or tr("This page has nothing to reset."), reset > 0 and "good" or nil)
end

function NS:RefreshSettings()
	for _, control in ipairs(refreshables) do
		control:Refresh()
	end
	for _, hook in ipairs(pageRefreshHooks) do
		hook()
	end
end

function NS:OpenDashboard()
	if not NS.db then return end

	if not frame then
		frame = createFrame()
		_G.NameplateSCTSettingsFrame = frame
		if UISpecialFrames then
			local listed = false
			for _, name in ipairs(UISpecialFrames) do
				if name == "NameplateSCTSettingsFrame" then listed = true end
			end
			if not listed then table.insert(UISpecialFrames, "NameplateSCTSettingsFrame") end
		end
	end

	if NS.db.profile and NS.db.profile.displayMode then
		NS:RefreshScreenAnchors()
	end

	frame:Show()
	if frame.Raise then frame:Raise() end
	frame:SelectPage(selectedPageId or "dashboard")
end

-- The dashboard reads live counters, so refresh it on a slow tick. The ticker is only
-- attached while the window is actually shown: a permanently running OnUpdate is pure
-- frame cost for a window that is almost always closed.
local ticker = CreateFrame("Frame")
local elapsed = 0

local function tick(_, delta)
	elapsed = elapsed + delta
	if elapsed < 0.25 then return end
	elapsed = 0
	if frame and selectedPageId == "dashboard" then
		NS:RefreshSettings()
	end
end

function NS:SetDashboardTicker(enabled)
	ticker:SetScript("OnUpdate", enabled and tick or nil)
end
