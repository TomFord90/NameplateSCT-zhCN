---------------
-- LIBRARIES --
---------------
---@class NameplateSCT_LibEasing
---@field InQuad fun(t: number, b: number, c: number, d: number): number
---@field OutQuad fun(t: number, b: number, c: number, d: number): number
---@field OutQuint fun(t: number, b: number, c: number, d: number): number
---@field InQuint fun(t: number, b: number, c: number, d: number): number
---@field InExpo fun(t: number, b: number, c: number, d: number): number

local AceAddon = assert(LibStub("AceAddon-3.0"), "NameplateSCT requires AceAddon-3.0")
---@type NameplateSCT_LibEasing
local LibEasing = assert(LibStub("LibEasing-1.0"), "NameplateSCT requires LibEasing-1.0")
local SharedMedia = assert(LibStub("LibSharedMedia-3.0"), "NameplateSCT requires LibSharedMedia-3.0")
local AceLocale = assert(LibStub("AceLocale-3.0"), "NameplateSCT requires AceLocale-3.0")
local L = AceLocale:GetLocale("NameplateSCT")
local MSQ = LibStub("Masque", true)

---@class NameplateSCTFrame : Frame
---@field MSQGroup any

---@class NameplateSCTIcon : Texture
---@field button Button
---@field anchorFrame Frame?
---@field unit string?
---@field guid string?

---@class NameplateSCTFontString : FontString
---@field shadow FontString?
---@field icon NameplateSCTIcon
---@field distance any
---@field arcTop any
---@field arcBottom any
---@field arcXDist any
---@field arcSweep number
---@field swayWidth number
---@field waveWidth number
---@field trajectoryDirection number
---@field rainfallX number
---@field rainfallStartY number
---@field fireworksAngle number
---@field fireworksDistance number
---@field deflection any
---@field numShakes any
---@field animation string?
---@field animatingDuration any
---@field animatingStartTime any
---@field anchorFrame any
---@field unit string?
---@field guid string?
---@field NSCTText any
---@field pow boolean?
---@field startHeight any
---@field NSCTFontSize any
---@field strata string?
---@field screenMode boolean?
---@field classicLaneX number?
---@field classicLaneY number?
---@field classicCrit boolean?
---@field targetCheckedAt number?
---@field targetValue boolean?
---@field deadCheckedAt number?
---@field deadValue boolean?

---@class NameplateSCT : AceAddon-3.0, AceConsole-3.0, AceEvent-3.0
---@field db any
---@field frame NameplateSCTFrame
---@field L table<string, string>
---@field W any palette and widget helpers, installed by Options/Widgets.lua
---@field OpenDashboard (fun(self: NameplateSCT))? installed by Options/Settings.lua
---@field screenAnchors table?
---@field migratedSettings boolean?
---@field defaultsUpdated boolean?
---@field castFrame Frame?
local NameplateSCT = AceAddon:NewAddon("NameplateSCT", "AceConsole-3.0", "AceEvent-3.0")
-- AceAddon keeps the addon table in its own registry; it does NOT publish it under the
-- addon's name. Options/Widgets.lua and Options/Settings.lua look the object up as
-- _G.NameplateSCT, so without this line both modules return at their first statement: no
-- palette, no dashboard, and /nsct silently falls through to the Blizzard AddOns panel.
_G.NameplateSCT = NameplateSCT
NameplateSCT.L = L
local addonFrame = CreateFrame("Frame", nil, UIParent)
---@cast addonFrame NameplateSCTFrame
NameplateSCT.frame = addonFrame

-------------------
-- COMPATIBILITY --
-------------------

local GetSpellTexture = C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
local _, _, _, build = GetBuildInfo()
local numericBuild = tonumber(build) or 0
local WOW_PROJECT_CAMELOT = _G.WOW_PROJECT_CAMELOT or 18
local isForever = (WOW_PROJECT_ID == WOW_PROJECT_CAMELOT) or (numericBuild >= 16000 and numericBuild < 17000)
local isMidnight = (numericBuild >= 120000)
local isModernCvar = isMidnight or isForever
local blizzardCvar = isModernCvar and "floatingCombatTextCombatDamage_v2" or "floatingCombatTextCombatDamage"
NameplateSCT.blizzardCVar = blizzardCvar

-- Blizzard has two separate floating combat-text renderers:
--
--   1. Blizzard_CombatText (Scrolling Combat Text on the player): gated by the master
--      `enableFloatingCombatText` CVar via `CombatTextUtil.UpdateEventRegistration`.
--   2. In-world 3D combat text (damage/healing/pet/mechanics over targets): rendered by the
--      engine directly and gated by the per-category `floatingCombatText*` CVars
--      (`_v2` on modern/Forever clients, plain names on Classic clients).
--
-- Turning off only `enableFloatingCombatText` + 4 `_v2` CVars left auto-attacks
-- (`floatingCombatTextCombatDamageAllAutos_v2`), pet melee/spell damage, target healing,
-- spell mechanics, and non-`_v2` CVars active on Forever, so Blizzard's world numbers kept
-- drawing alongside NameplateSCT.
local BLIZZARD_FCT_MASTER_CVAR = "enableFloatingCombatText"
NameplateSCT.blizzardFCTMasterCVar = BLIZZARD_FCT_MASTER_CVAR

-- Every boolean `floatingCombatText*` toggle exposed across supported WoW clients.
-- Any CVar the running client does not expose returns nil from GetCVar and is skipped.
local BLIZZARD_TEXT_BASENAMES = {
	"floatingCombatTextCombatDamage",
	"floatingCombatTextCombatDamageAllAutos",
	"floatingCombatTextCombatHealing",
	"floatingCombatTextCombatHealingAbsorbSelf",
	"floatingCombatTextCombatHealingAbsorbTarget",
	"floatingCombatTextCombatLogPeriodicSpells",
	"floatingCombatTextPetMeleeDamage",
	"floatingCombatTextPetSpellDamage",
	"floatingCombatTextDodgeParryMiss",
	"floatingCombatTextDamageReduction",
	"floatingCombatTextSpellMechanics",
	"floatingCombatTextSpellMechanicsOther",
	"floatingCombatTextAllSpellMechanics",
	"floatingCombatTextAuras",
	"floatingCombatTextAuraFade",
	"floatingCombatTextHonorGains",
	"floatingCombatTextEnergyGains",
	"floatingCombatTextPeriodicEnergyGains",
	"floatingCombatTextReactives",
	"floatingCombatTextFriendlyHealers",
	"floatingCombatTextComboPoints",
	"floatingCombatTextLowManaHealth",
	"floatingCombatTextRepChanges",
	"floatingCombatTextCombatState",
}

local blizzardTextCvars = {}
local blizzardFCTSet = {}
do
	blizzardFCTSet[string.lower(BLIZZARD_FCT_MASTER_CVAR)] = BLIZZARD_FCT_MASTER_CVAR
	local primarySuffix = isModernCvar and "_v2" or ""
	local secondarySuffix = isModernCvar and "" or "_v2"
	for _, base in ipairs(BLIZZARD_TEXT_BASENAMES) do
		local primary = base .. primarySuffix
		blizzardTextCvars[#blizzardTextCvars + 1] = primary
		blizzardFCTSet[string.lower(primary)] = primary
	end
	for _, base in ipairs(BLIZZARD_TEXT_BASENAMES) do
		local secondary = base .. secondarySuffix
		blizzardTextCvars[#blizzardTextCvars + 1] = secondary
		blizzardFCTSet[string.lower(secondary)] = secondary
	end
end
NameplateSCT.blizzardTextCVars = blizzardTextCvars

-- issecretvalue / canaccessvalue are documented on every supported client (live, classic,
-- classic_era, classic_anniversary and forever). Classic clients pass them through: they
-- answer "not secret" and "accessible" without caring about taint at all, so the same code
-- path is correct on both families. Both take one value and return one bool.
---@secret-guard value is-secret
---@param value any
---@return boolean
local function isSecretValue(value)
	local ok, secret = pcall(issecretvalue, value)
	-- a refused issecretvalue means "we are not allowed to know": treat it as secret
	return (not ok) or secret == true
end

-- UnitIsUnit returns a single bool and is SecretWhenUnitComparisonRestricted; a refusal
-- reads as "not the same unit". The second return is this helper's own contract and tells
-- the caller whether the client answered at all.
---@param unit1 string?
---@param unit2 string?
---@return boolean isTarget
---@return boolean answered
local function safeUnitIsUnit(unit1, unit2)
	if not unit1 or not unit2 then return false, false end

	-- UnitIsUnit returns nothing when the tokens cannot be compared
	-- (precondition CanCompareUnitTokens), so ask that first.
	local canCompare = C_Secrets and C_Secrets.CanCompareUnitTokens
	if canCompare then
		local compared, allowed = pcall(canCompare, unit1, unit2)
		if not compared or allowed ~= true then
			NameplateSCT.diagnostics.refused = NameplateSCT.diagnostics.refused + 1
			return false, false
		end
	end

	local ok, same = pcall(UnitIsUnit, unit1, unit2)
	-- The documented ReturnNothing case is a refused comparison, not a false answer.
	if not ok or same == nil or not canaccessvalue(same) then
		NameplateSCT.diagnostics.refused = NameplateSCT.diagnostics.refused + 1
		return false, false
	end
	if isSecretValue(same) then return false, false end

	return same == true, true
end

-- A unit that is a raid/group member other than you must never draw a number. UNIT_COMBAT
-- reports a party or raid member's own hits and the damage they take, so without this guard
-- every member's number is drawn. The answer is normalised to a plain boolean and cached;
-- only the post-guard answer is ever stored, never a secret.
local groupMemberCache = {}
local GROUP_MEMBER_TTL = 1.0

---@param unit string?
---@return boolean
local function unitInParty(unit)
	-- UnitInParty(unit, partyIndex) -> result: bool, Nilable = false (UnitDocumentation.lua:1637).
	if not unit or type(_G.UnitInParty) ~= "function" then return false end
	local ok, result = pcall(_G.UnitInParty, unit)
	if not ok or result == nil or not canaccessvalue(result) or isSecretValue(result) then
		return false
	end
	return result == true
end

---@param unit string?
---@return boolean
local function unitInRaid(unit)
	-- UnitInRaid(unit, partyIndex) -> result: luaIndex (a NUMBER), Nilable = true, and
	-- SecretWhenUnitIdentityRestricted (UnitDocumentation.lua:1683). It is not a boolean, so it
	-- is never compared with true/false; a nil answer means "not in this raid".
	if not unit or type(_G.UnitInRaid) ~= "function" then return false end
	local ok, result = pcall(_G.UnitInRaid, unit)
	if not ok or result == nil or not canaccessvalue(result) or isSecretValue(result) then
		return false
	end
	return type(result) == "number" and result > 0
end

---@param unit string?
---@return boolean blocked true when the unit is a group member who is not you
local function isOtherGroupMember(unit)
	if not unit then return false end
	local now = GetTime()
	local cached = groupMemberCache[unit]
	if cached and (now - cached.at) < GROUP_MEMBER_TTL then
		return cached.blocked
	end

	local blocked
	-- UnitIsUnit is RequiresComparableUnitTokens: it returns nothing when the client refuses,
	-- so a refused comparison is "unknown" and must not be read as "not you".
	local isPlayer, answered = safeUnitIsUnit(unit, "player")
	if answered and isPlayer then
		blocked = false
	else
		blocked = unitInParty(unit) or unitInRaid(unit)
	end

	groupMemberCache[unit] = { blocked = blocked, at = now }
	return blocked
end

-- UnitGUID is AllowedWhenUntainted: a secret unit token raises before it can return, and its
-- single WOWGUID return is nilable. This helper always answers the same shape -- a plain GUID
-- string, or nil when the client refused or the value is secret -- so a caller never has to
-- guess how many values came back or whether one is missing.
---@param unit string?
---@return string?
local function safeUnitGUID(unit)
	if not unit or type(_G.UnitGUID) ~= "function" then return nil end
	local ok, guid = pcall(_G.UnitGUID, unit)
	if not ok or guid == nil or not canaccessvalue(guid) or isSecretValue(guid) then
		return nil
	end
	if type(guid) ~= "string" or guid == "" then return nil end
	return guid
end

-- C_NamePlate.GetNamePlateForUnit only accepts tokens that can own a nameplate and raises
-- ("Target-of-target unit tokens are not allowed for this call") on a token that names a
-- unit's target. UNIT_COMBAT does report those aliases ("targettarget", "pettarget", ...),
-- so they are recognised here and never reach the client.
---@param unit string?
---@return boolean
local function isTargetOfTargetToken(unit)
	if type(unit) ~= "string" or unit == "target" then return false end
	return string.sub(unit, -6) == "target"
end

-- Resolve a unit token to its nameplate frame, or nil when the client must not be asked.
-- A target-of-target has no plate to resolve, so a nameplate-anchored draw is skipped for
-- it while screen mode (which needs no plate) still draws it.
-- The character unit frame, used when numbers about you are mounted there instead of a screen
-- area. PlayerFrame is the client's own frame (retail, classic and Forever all name it that);
-- returning nil keeps the number on screen instead of dropping it.
---@return Frame?
local function getPlayerUnitFrameAnchor()
	local frame = _G.PlayerFrame
	if type(frame) == "table" and type(frame.IsShown) == "function" then
		local ok, shown = pcall(frame.IsShown, frame)
		if ok and shown then return frame end
	end
	return nil
end

---@param unit string?
---@return Frame?
local function getNamePlateForUnit(unit)
	if not unit or isSecretValue(unit) or isTargetOfTargetToken(unit) then return nil end
	local namePlates = C_NamePlate
	if not namePlates or not namePlates.GetNamePlateForUnit then return nil end
	-- The documented contract is exactly one NamePlateFrame with Nilable = false: the call
	-- either hands back a frame or raises. It is therefore wrapped and its own result is
	-- returned untouched -- no nil is invented for a result the client guarantees.
	local ok, plate = pcall(namePlates.GetNamePlateForUnit, unit)
	if not ok then return nil end
	return plate
end

-- Does this build restrict combat events for addons? Forever and Midnight always do;
-- other clients answer through the predicates and are unrestricted.
local function clientHasCombatRestrictions()
	if isForever then
		return true
	end

	local ok, restricted = pcall(function()
		return (C_Secrets and C_Secrets.HasSecretRestrictions and C_Secrets.HasSecretRestrictions())
			or (C_CombatLog and C_CombatLog.IsCombatLogRestricted and C_CombatLog.IsCombatLogRestricted())
	end)

	return ok and restricted == true
end

local hasCombatRestrictions = clientHasCombatRestrictions()

NameplateSCT.hasCombatRestrictions = hasCombatRestrictions
-- Exported for the settings window, which labels the client and picks the right CVar name
-- from these. They are file locals, and a missing export is invisible until the UI shows
-- "Classic" on a Forever client.
NameplateSCT.isForever = isForever
NameplateSCT.isMidnight = isMidnight

-- Live counters read by the options dashboard, so "no numbers" can be diagnosed instead of
-- guessed: a counter that never moves points at the event source, not at the styling.
NameplateSCT.diagnostics = {
	path = hasCombatRestrictions and "unit" or "cleu",
	event = hasCombatRestrictions and "UNIT_COMBAT" or "COMBAT_LOG_EVENT_UNFILTERED",
	events = 0,
	drawn = 0,
	misses = 0,
	swings = 0,
	procs = 0,
	-- Measured delay between the client's own swing stamp and the damage event it consumed. This
	-- is what says whether the window should be centred on latency instead of starting at zero:
	-- if the damage lands a round trip after the stamp, everything before it is a blind spot where
	-- only somebody else's hit can appear.
	swingLagSum = 0,
	swingLagCount = 0,
	-- The shape of that delay, not just its mean: counts per 20 ms bucket (1 = 0-19 ms … 10 =
	-- 180-199 ms) plus an overflow. A spike in bucket 1 means the damage arrives with the stamp; a
	-- cluster around the latency means it arrives after it. Only a solo fight gives the true shape,
	-- because every hit in the window is yours there.
	swingLagBuckets = {},
	swingLagOverflow = 0,
	-- Which UNIT_COMBAT actions the client actually sends, and how often. Without an attacker
	-- field, the action is the only plain evidence of which admission path a hit belongs to.
	actions = {},
	secret = 0,
	duplicates = 0,
	refused = 0,
	lastEvent = 0,
	lastDraw = 0,
	lastDropAt = 0,
	lastDrop = nil,
	dropped = {},
	startedAt = 0,
}

-- Drop accounting: every early return in the combat paths records why, so "events arrive but
-- nothing is drawn" can be answered with a reason instead of a guess.
---@param reason string
local function countDrop(reason)
	local d = NameplateSCT.diagnostics
	if not d then return end
	d.dropped[reason] = (d.dropped[reason] or 0) + 1
	d.lastDrop = reason
	d.lastDropAt = GetTime()
end
NameplateSCT.countDrop = countDrop

---@param reason string?
---@return string
function NameplateSCT:FormatDropReason(reason)
	if not reason then return "" end
	return (L and rawget(L, reason)) or tostring(reason)
end

------------
-- LOCALS --
------------

local _
local optionsMenuName
local animating = {}
-- Per-number jitter, one { x, y } map pair per animating font string.
local randomOffset = { x = {}, y = {} }

local playerGUID
local unitToGuid = {}
local guidToUnit = {}

local animationValues = {
	-- ["shake"] = L["Shake"],
	["verticalUp"] = L["Vertical Up"],
	["verticalDown"] = L["Vertical Down"],
	["fountain"] = L["Fountain"],
	["rainfall"] = L["Rainfall"],
	["fireworks"] = L["Fireworks"],
	["arc"] = L["Arc"],
	["sway"] = L["Sway"],
	["wave"] = L["Wave"],
	["classic"] = L["Classic"],
	["classicnumbers"] = L["ClassicNumbers"],
	["disabled"] = L["Disabled"]
}

local inversePositions = {
	["BOTTOM"]      = "TOP",
	["LEFT"]        = "RIGHT",
	["TOP"]         = "BOTTOM",
	["RIGHT"]       = "LEFT",
	["TOPLEFT"]     = "BOTTOMRIGHT",
	["TOPRIGHT"]    = "BOTTOMLEFT",
	["BOTTOMLEFT"]  = "TOPRIGHT",
	["BOTTOMRIGHT"] = "TOPLEFT",
	["CENTER"]      = "CENTER"
}

--------
-- DB --
--------
if MSQ then
	NameplateSCT.frame.MSQGroup = MSQ:Group("NameplateSCT")
end

local defaultFont = "Friz Quadrata TT"
if (SharedMedia:IsValid("font", "Bazooka")) then
	defaultFont = "Bazooka"
end

-- Settings live in the AceDB *profile* namespace, so AceDB profiles (and AceDBOptions)
-- actually do something. `global` would be a single shared table across every profile.
local defaults = {
	profile = {
		enabled = true,
		shouldDisplayOverkill = false,
		showAbsorbDamage = true,
		xOffset = 0,
		yOffset = 0,
		-- Show numbers on your own nameplate for damage you take. Off keeps the same
		-- behaviour the combat-log path has always had with an unset value.
		personal = false,
		personalOnly = false,
		xOffsetPersonal = 0,
		yOffsetPersonal = -100,

		modOffTargetStrata = false,
		strata = {
			target = "HIGH",
			offTarget = "MEDIUM",
		},

		font = defaultFont,
		fontFlag = "OUTLINE",
		textShadow = false,
		-- A drop shadow drawn as a second FontString under the number. The client's own
		-- SetShadowOffset is a fixed 1px copy: no size, distance, angle or colour. The
		-- defaults here reproduce exactly that old 1px black shadow.
		shadow = {
			size = 1,
			distance = 1.5,
			angle = 315,
			color = "000000",
			alpha = 1,
		},
		damageColor = true,
		defaultColor = "ffffff",
		whiteAutoAttacks = true,
		-- Off by default: a crit keeps the colour of the hit that produced it, so a white swing
		-- crit stays white and an ability crit keeps the ability colour. Turn it on to override
		-- every crit with critColor instead.
		useCritColor = false,
		critColor = "ffff00",
		-- Abilities (everything that is not an auto-attack) draw in one colour. Turn this off to
		-- colour them by spell school instead.
		useAbilityColor = true,
		abilityColor = "ffff00",
		useMissColor = false,
		missColor = "ffffff",

		-- Restricted-client attribution controls (Forever / Midnight). Ignored when CLEU is active.
		attributionMode = "strict",
		attributePlayerDots = true,
		attributeAoeCasts = true,
		attributePetTargets = true,

		-- One switch per kind of hit the addon can draw, so every category the client reports
		-- has a control instead of a yes for some and a silent no for others.
		showMeleeDamage = true,
		showSpellDamage = true,
		showRangedDamage = true,
		showPeriodicDamage = true,
		showHealing = true,
		-- Pet damage is only distinguishable in the combat log; UNIT_COMBAT carries no source.
		showPetDamage = true,

		healColor = "00ff00",
		useHealCritColor = false,
		healCritColor = "33ff66",

		showIcon = false,
		showIconOnly = false,
		removeBorder = false,
		enableMSQ = true,
		iconScale = 1,
		iconPosition = "RIGHT",
		xOffsetIcon = 0,
		yOffsetIcon = 0,
		xVariance = 0,
		yVariance = 0,

		damageColorPersonal = false,
		defaultColorPersonal = "ff0000",
		useMissColorPersonal = false,
		missColorPersonal = "ffffff",

		truncateMethod = 'WESTERN',
		truncateLetter = true,
		commaSeperate = true,

		sizing = {
			crits = true,
			critsScale = 1.5,

			miss = false,
			missScale = 1.5,

			smallHits = true,
			smallHitsScale = 0.66,
			smallHitsHide = false,
			autoattackcritsizing = true,
			hideSmallHitsThreshold = 0,
		},

		animations = {
			ability = "fountain",
			crit = "verticalUp",
			miss = "verticalUp",
			heal = "verticalUp",
			healCrit = "verticalUp",
			autoattack = "fountain",
			autoattackcrit = "verticalUp",
			animationspeed = 1,
			fireworksRadius = 100,
			fireworksDuration = 1,
		},

		animationsPersonal = {
			normal = "rainfall",
			crit = "verticalUp",
			miss = "verticalUp",
		},

		formatting = {
			size = 20,
			alpha = 1,
		},

		-- Where numbers are drawn. "nameplates" anchors each number to its plate,
		-- "screen" anchors it to a fixed area on screen (the mode PlateSCT offers).
		displayMode = "nameplates",
		-- Where numbers about you (damage you take, heals on you) are mounted: a screen area,
		-- or your character unit frame.
		personalAnchor = "screen",
		screen = {
			outgoingX = 0,
			outgoingY = -140,
			incomingX = 0,
			incomingY = 110,
		},

		-- Suppress hits below this value outright (independent of the relative
		-- small-hit scaling below).
		minDamage = 0,
		showMisses = true,
		-- Blizzard also draws nameplate damage numbers; leave both on and they double up.
		hideBlizzardFCT = true,

		useOffTargetAppearance = true,
		displayOffTargetText = true,
		offTargetFormatting = {
			size = 15,
			alpha = 0.5,
		},
		filterEnabled = false,
		inverseSpellFilter = false,
		inverseNPCFilter = false,
		filter = "",
		npcFilter = "",
	},
}

-- The settings window resets one page at a time from this schema.
NameplateSCT.defaults = defaults

local filtersTable = {}

function NameplateSCT:updateFilterTable(filterData)
	NameplateSCT.db.profile.filter = filterData
	local splitData = { strsplit("\n", filterData) }
	filtersTable = {}
	for _, spellInfo in ipairs(splitData) do
		filtersTable[spellInfo] = true
	end
end

local npcFiltersTable = {}

function NameplateSCT:updateNPCFilterTable(npcFilterData)
	NameplateSCT.db.profile.npcFilter = npcFilterData
	local splitData = { strsplit("\n", npcFilterData) }
	npcFiltersTable = {}
	for _, npcId in ipairs(splitData) do
		npcFiltersTable[npcId] = true
	end
end

---------------------
-- LOCAL CONSTANTS --
---------------------

local SMALL_HIT_EXPIRY_WINDOW = 30
local SMALL_HIT_MULTIPIER = 0.5

local ANIMATION_VERTICAL_DISTANCE = 75
-- ClassicFCT's classic preset scrolls straight up: same distance knob style as the vertical
-- styles, but linear and over the Animation speed setting.
local ANIMATION_CLASSIC_DISTANCE = 32
-- Lateral travel for the styles that rise like the vertical style and also move sideways.
local ANIMATION_ARC_SWEEP = 30
local ANIMATION_SWAY_WIDTH = 18
local ANIMATION_WAVE_WIDTH = 22
local ANIMATION_WAVE_DECAY = 0.15

local ANIMATION_ARC_X_MIN = 50
local ANIMATION_ARC_X_MAX = 150
local ANIMATION_ARC_Y_TOP_MIN = 10
local ANIMATION_ARC_Y_TOP_MAX = 50
local ANIMATION_ARC_Y_BOTTOM_MIN = 10
local ANIMATION_ARC_Y_BOTTOM_MAX = 50

-- local ANIMATION_SHAKE_DEFLECTION = 15
-- local ANIMATION_SHAKE_NUM_SHAKES = 4

local ANIMATION_RAINFALL_X_MAX = 75
local ANIMATION_RAINFALL_Y_MIN = 50
local ANIMATION_RAINFALL_Y_MAX = 100
local ANIMATION_RAINFALL_Y_START_MIN = 5
local ANIMATION_RAINFALL_Y_START_MAX = 15

if not SCHOOL_MASK_PHYSICAL then -- XXX 9.1 PTR Support
	SCHOOL_MASK_PHYSICAL = Enum.Damageclass.MaskPhysical
	SCHOOL_MASK_HOLY = Enum.Damageclass.MaskHoly
	SCHOOL_MASK_FIRE = Enum.Damageclass.MaskFire
	SCHOOL_MASK_NATURE = Enum.Damageclass.MaskNature
	SCHOOL_MASK_FROST = Enum.Damageclass.MaskFrost
	SCHOOL_MASK_SHADOW = Enum.Damageclass.MaskShadow
	SCHOOL_MASK_ARCANE = Enum.Damageclass.MaskArcane
end


local DAMAGE_TYPE_COLORS = {
	[SCHOOL_MASK_PHYSICAL] = "FFFF00",
	[SCHOOL_MASK_HOLY] = "FFE680",
	[SCHOOL_MASK_FIRE] = "FF8000",
	[SCHOOL_MASK_NATURE] = "4DFF4D",
	[SCHOOL_MASK_FROST] = "80FFFF",
	[SCHOOL_MASK_SHADOW] = "8080FF",
	[SCHOOL_MASK_ARCANE] = "FF80FF",
	[SCHOOL_MASK_HOLY + SCHOOL_MASK_PHYSICAL] = "FFF240",                                                          -- Holystrike
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_PHYSICAL] = "FFB900",                                                          -- Flamestrike
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_HOLY] = "FFD266",                                                              -- Radiant
	[SCHOOL_MASK_NATURE + SCHOOL_MASK_PHYSICAL] = "AFFF23",                                                        -- Stormstrike
	[SCHOOL_MASK_HOLY + SCHOOL_MASK_NATURE] = "C1EF6E",                                                            -- Holystorm
	[SCHOOL_MASK_NATURE + SCHOOL_MASK_FIRE] = "AFB923",                                                            -- Volcanic
	[SCHOOL_MASK_FROST + SCHOOL_MASK_PHYSICAL] = "B3FF99",                                                         -- Froststrike
	[SCHOOL_MASK_HOLY + SCHOOL_MASK_FROST] = "CCF0B3",                                                             -- Holyfrost
	[SCHOOL_MASK_FROST + SCHOOL_MASK_FIRE] = "C0C080",                                                             -- Frostfire
	[SCHOOL_MASK_FROST + SCHOOL_MASK_NATURE] = "69FFAF",                                                           -- Froststorm
	[SCHOOL_MASK_SHADOW + SCHOOL_MASK_PHYSICAL] = "C6C673",                                                        -- Shadowstrike
	[SCHOOL_MASK_HOLY + SCHOOL_MASK_SHADOW] = "D3C2AC",                                                            -- Twilight
	[SCHOOL_MASK_SHADOW + SCHOOL_MASK_FIRE] = "B38099",                                                            -- Shadowflame
	[SCHOOL_MASK_SHADOW + SCHOOL_MASK_NATURE] = "6CB3B8",                                                          -- Plague
	[SCHOOL_MASK_SHADOW + SCHOOL_MASK_FROST] = "80C6FF",                                                           -- Shadowfrost
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_PHYSICAL] = "FFCC66",                                                        -- Spellstrike
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_HOLY] = "FFCC66",                                                            -- Divine
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_FIRE] = "FF808C",                                                            -- Spellfire
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_NATURE] = "AFB9AF",                                                          -- Astral
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_FROST] = "C0C0FF",                                                           -- Spellfrost
	[SCHOOL_MASK_ARCANE + SCHOOL_MASK_SHADOW] = "B980FF",                                                          -- Spellshadow
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_FROST + SCHOOL_MASK_NATURE] = "0070DE",                                        -- Elemental
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_FROST + SCHOOL_MASK_ARCANE + SCHOOL_MASK_NATURE + SCHOOL_MASK_SHADOW] = "C0C0C0", -- Chromatic
	[SCHOOL_MASK_FIRE + SCHOOL_MASK_FROST + SCHOOL_MASK_ARCANE + SCHOOL_MASK_NATURE + SCHOOL_MASK_SHADOW + SCHOOL_MASK_HOLY] =
	"1111FF",                                                                                                      -- Magic
	[SCHOOL_MASK_PHYSICAL + SCHOOL_MASK_FIRE + SCHOOL_MASK_FROST + SCHOOL_MASK_ARCANE + SCHOOL_MASK_NATURE + SCHOOL_MASK_SHADOW + SCHOOL_MASK_HOLY] =
	"FF1111",                                                                                                      -- Chaos
	["melee"] = "FFFFFF",
	["pet"] = "CC8400"
}

local MISS_EVENT_STRINGS = {
	["ABSORB"] = L["Absorbed"],
	["BLOCK"] = L["Blocked"],
	["DEFLECT"] = L["Deflected"],
	["DODGE"] = L["Dodged"],
	["EVADE"] = L["Evaded"],
	["IMMUNE"] = L["Immune"],
	["MISS"] = L["Missed"],
	["PARRY"] = L["Parried"],
	["REFLECT"] = L["Reflected"],
	["RESIST"] = L["Resisted"],
}


-- UnitIsDead is "AllowedWhenUntainted" on restricted clients and this is called from the
-- animation OnUpdate: a raise here would error every frame and stop all drawing, so an
-- unanswerable query is treated as "alive" and the number keeps animating.
local function safeUnitIsDead(unit)
	if not unit then return false end
	local ok, dead = pcall(UnitIsDead, unit)
	if not ok or isSecretValue(dead) then
		return false
	end
	return dead == true
end

local STRATAS = {
	"BACKGROUND",
	"LOW",
	"MEDIUM",
	"HIGH",
	"DIALOG",
	"TOOLTIP"
}

-- Exported for Options/Widgets.lua and Options/Settings.lua (loaded after this file).
NameplateSCT.animationValues = animationValues
NameplateSCT.strataNames = STRATAS

----------------
-- FONTSTRING --
----------------
local fontPathCache = {}

---@param fontName string?
---@return string
local function getFontPath(fontName)
	-- nil is a legal setting value, so it must never become a table key
	local key = fontName or ""
	local cached = fontPathCache[key]
	if cached then return cached end

	local fontPath = SharedMedia:Fetch("font", key)
	if (fontPath == nil) then
		-- The client's own default font, which is also correct on CJK and Cyrillic locales
		-- where FRIZQT has no glyphs. "Friz Quadrata TT" resolves through SharedMedia first.
		fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
	end

	fontPathCache[key] = fontPath
	return fontPath
end

-- A changed font must resolve again (the empty key covers a nil setting).
function NameplateSCT:ResetFontPathCache()
	fontPathCache = {}
end

---@param hex string
---@return number, number, number
local function hexToRGB(hex)
	-- Defensive: a profile edited by hand can hold a number where a colour used to be.
	if type(hex) ~= "string" or #hex < 6 then return 0, 0, 0 end
	return (tonumber(hex:sub(1, 2), 16) or 0) / 255,
		(tonumber(hex:sub(3, 4), 16) or 0) / 255,
		(tonumber(hex:sub(5, 6), 16) or 0) / 255
end

-- Colour travels beside the text as plain numbers and is applied with FontString:SetTextColor.
-- Inline |Cff codes cannot work on the restricted clients: the amount is a secret value that
-- may not be concatenated or formatted, so wrapping it would either raise or hand the client a
-- white number. Keeping the text plain also lets one string change colour between draws.
-- Every hit category switch is named here, literally, so a category cannot be added to the
-- client mapping without also being readable and auditable in one place.
---@param key string
---@return boolean
function NameplateSCT:IsHitCategoryEnabled(key)
	local profile = self.db.profile
	if key == "showMeleeDamage" then return profile.showMeleeDamage ~= false end
	if key == "showSpellDamage" then return profile.showSpellDamage ~= false end
	if key == "showRangedDamage" then return profile.showRangedDamage ~= false end
	if key == "showPeriodicDamage" then return profile.showPeriodicDamage ~= false end
	if key == "showPetDamage" then return profile.showPetDamage ~= false end
	if key == "showHealing" then return profile.showHealing ~= false end
	return true
end

---@param isPersonal boolean
---@param school number|string|nil
---@param spellName string|nil
---@param crit boolean|nil
---@return number, number, number
function NameplateSCT:GetTextColor(isPersonal, school, spellName, crit)
	local profile = self.db.profile
	-- A crit only changes the colour when the player asked for one crit colour. Otherwise it keeps
	-- the colour of the hit that produced it: a white swing crit stays white.
	if crit and profile.useCritColor then
		return hexToRGB(profile.critColor)
	end

	-- A secret name cannot be compared, and it is not an auto-attack we could recognise anyway.
	local autoAttack = (not isSecretValue(spellName)) and spellName == "melee"

	if isPersonal then
		if profile.damageColorPersonal and profile.whiteAutoAttacks ~= false and autoAttack and DAMAGE_TYPE_COLORS.melee then
			return hexToRGB(DAMAGE_TYPE_COLORS.melee)
		end
		if profile.damageColorPersonal and school and DAMAGE_TYPE_COLORS[school] then
			return hexToRGB(DAMAGE_TYPE_COLORS[school])
		end
		return hexToRGB(profile.defaultColorPersonal)
	end
	-- Auto-attacks are white on their own switch, so turning school colouring off cannot turn
	-- swings yellow.
	if profile.whiteAutoAttacks ~= false and autoAttack and DAMAGE_TYPE_COLORS.melee then
		return hexToRGB(DAMAGE_TYPE_COLORS.melee)
	end
	-- Everything else is an ability: one colour, unless the player wanted school colours instead.
	if profile.useAbilityColor then
		return hexToRGB(profile.abilityColor)
	end
	if profile.damageColor and school and DAMAGE_TYPE_COLORS[school] then
		return hexToRGB(DAMAGE_TYPE_COLORS[school])
	end
	return hexToRGB(profile.defaultColor)
end

---@param crit boolean|nil
---@return number, number, number
function NameplateSCT:GetHealColor(crit)
	local profile = self.db.profile
	if crit and profile.useHealCritColor then
		return hexToRGB(profile.healCritColor)
	end
	return hexToRGB(profile.healColor)
end

-- The shadow is a second FontString under the number. It carries the same string - a secret
-- amount is passed to both sinks by identity and never formatted - and takes its own size,
-- distance, angle, colour and opacity. Exactly one shadow is ever drawn: while the custom
-- one is on, the client's own offset copy is switched off.
---@param fontString NameplateSCTFontString
---@param size number?
local function applyShadow(fontString, size)
	local shadow = fontString.shadow
	if not shadow then return end

	local profile = NameplateSCT.db.profile
	if not profile.textShadow then
		fontString:SetShadowOffset(0, 0)
		shadow:SetAlpha(0)
		return
	end

	fontString:SetShadowOffset(0, 0)

	local textSize = (size or fontString.NSCTFontSize or 15) * (profile.shadow.size or 1)
	local distance = profile.shadow.distance or 0
	local angle = math.rad(profile.shadow.angle or 315)

	shadow:SetFont(getFontPath(profile.font), textSize, profile.fontFlag)
	shadow:SetText(fontString.NSCTText or "")
	local red, green, blue = hexToRGB(profile.shadow.color or "000000")
	shadow:SetTextColor(red, green, blue)
	shadow:SetAlpha((fontString:GetAlpha() or 1) * (profile.shadow.alpha or 1))
	shadow:ClearAllPoints()
	shadow:SetPoint("CENTER", fontString, "CENTER",
		distance * math.cos(angle), distance * math.sin(angle))
	shadow:Show()
end

-- Exported for the settings window, which renders its own preview with the same rules.
NameplateSCT.GetFontPath = getFontPath
NameplateSCT.hexToRGB = hexToRGB
NameplateSCT.applyShadow = applyShadow

---@type NameplateSCTFontString[]
local fontStringCache = {}
local frameCounter = 0
---@return NameplateSCTFontString
local function getFontString()
	---@type NameplateSCTFontString
	local fontString
	local fontStringFrame
	if (next(fontStringCache)) then
		fontString = table.remove(fontStringCache)
	else
		frameCounter = frameCounter + 1
		fontStringFrame = CreateFrame("Frame", nil, UIParent)
		fontStringFrame:SetFrameStrata(NameplateSCT:GetStrata(NameplateSCT.db.profile.strata.target))
		fontStringFrame:SetFrameLevel(frameCounter)
		fontString = fontStringFrame:CreateFontString() --[[@as NameplateSCTFontString]]
		fontString:SetParent(fontStringFrame)
	end

	fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), 15, NameplateSCT.db.profile.fontFlag)
	fontString:SetAlpha(1)
	fontString:SetDrawLayer("OVERLAY")
	fontString:SetText("")

	-- One shadow region per number, one layer under the text.
	if not fontString.shadow then
		fontString.shadow = fontString:GetParent():CreateFontString(nil, "ARTWORK")
	end
	applyShadow(fontString)

	fontString:Show()

	if NameplateSCT.db.profile.showIcon then
		local frame = fontString:GetParent()
		if not fontString.icon then
			fontString.icon = frame:CreateTexture(nil, "OVERLAY") --[[@as NameplateSCTIcon]]
		end
		fontString.icon:SetAlpha(1)
		fontString.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
		if NameplateSCT.db.profile.removeBorder then fontString.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
		fontString.icon:Hide()

		if MSQ and NameplateSCT.db.profile.enableMSQ then
			if not fontString.icon.button then
				local button = CreateFrame("Button", nil, fontStringFrame)
				button:EnableMouse(false)
				button:Disable()
				button:Hide()
				fontString.icon.button = button
			end
			local buttonData = {
				Icon = fontString.icon
			}
			NameplateSCT.frame.MSQGroup:AddButton(fontString.icon.button, buttonData)
		end
		if fontString.icon.button then
			fontString.icon.button:Show()
		end
	end
	return fontString
end

---@param fontString NameplateSCTFontString
local function recycleFontString(fontString)
	fontString:SetAlpha(0)
	fontString:Hide()

	animating[fontString] = nil
	randomOffset.x[fontString] = nil
	randomOffset.y[fontString] = nil

	fontString.distance = nil
	fontString.arcTop = nil
	fontString.arcBottom = nil
	fontString.arcXDist = nil
	fontString.deflection = nil
	fontString.numShakes = nil
	fontString.animation = nil
	fontString.animatingDuration = nil
	fontString.animatingStartTime = nil
	fontString.anchorFrame = nil

	fontString.unit = nil
	fontString.guid = nil
	fontString.NSCTText = nil

	fontString.pow = nil
	fontString.startHeight = nil
	fontString.NSCTFontSize = nil
	fontString.strata = nil
	fontString.screenMode = nil
	fontString.classicLaneX = nil
	fontString.classicLaneY = nil
	fontString.classicCrit = nil
	fontString.targetCheckedAt = nil
	fontString.targetValue = nil
	fontString.deadCheckedAt = nil
	fontString.deadValue = nil

	if fontString.icon then
		fontString.icon:ClearAllPoints()
		fontString.icon:SetAlpha(0)
		fontString.icon:Hide()
		if fontString.icon.button then
			NameplateSCT.frame.MSQGroup:RemoveButton(fontString.icon.button)
			fontString.icon.button:Hide()
			fontString.icon.button:ClearAllPoints()
		end

		fontString.icon.anchorFrame = nil
		fontString.icon.unit = nil
		fontString.icon.guid = nil
	end

	fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), 15, NameplateSCT.db.profile.fontFlag)
	fontString:SetShadowOffset(0, 0)
	if fontString.shadow then
		fontString.shadow:SetAlpha(0)
		fontString.shadow:Hide()
	end
	fontString:ClearAllPoints()

	table.insert(fontStringCache, fontString)
end

-- Diagnostics read this to show pool pressure without reaching into the locals above.
---@return number pooled, number active
function NameplateSCT:GetPoolStats()
	local active = 0
	for _ in pairs(animating) do active = active + 1 end
	return #fontStringCache, active
end

--------------------------------------------------------------------------------
-- DISPLAY MODE: nameplates vs a fixed screen area
--------------------------------------------------------------------------------
-- Screen mode anchors every number to one of two invisible frames instead of a plate,
-- which is the behaviour PlateSCT exposes as its "screen" layout. The frames are 1x1
-- children of UIParent so the existing animation code needs no special case beyond
-- skipping the per-target offsets.

function NameplateSCT:GetScreenAnchor(incoming)
	local global = self.db.profile
	local key = incoming and "incoming" or "outgoing"
	self.screenAnchors = self.screenAnchors or {}

	local anchor = self.screenAnchors[key]
	if not anchor then
		anchor = CreateFrame("Frame", nil, UIParent)
		anchor:SetSize(1, 1)
		self.screenAnchors[key] = anchor
	end

	local area = global.screen or {}
	anchor:ClearAllPoints()
	anchor:SetPoint("CENTER", UIParent, "CENTER", area[key .. "X"] or 0, area[key .. "Y"] or 0)
	return anchor
end

function NameplateSCT:RefreshScreenAnchors()
	if not self.screenAnchors then return end
	for key, anchor in pairs(self.screenAnchors) do
		local area = self.db.profile.screen or {}
		anchor:ClearAllPoints()
		anchor:SetPoint("CENTER", UIParent, "CENTER", area[key .. "X"] or 0, area[key .. "Y"] or 0)
	end
end

function NameplateSCT:IsScreenMode()
	return self.db and self.db.profile and self.db.profile.displayMode == "screen"
end

---@param name string
---@return string|nil
local function readBlizzardCvar(name)
	local modern = _G.C_CVar and _G.C_CVar.GetCVar
	if type(modern) == "function" then
		local ok, value = pcall(modern, name)
		if ok and value ~= nil then return value end
	end
	if type(_G.GetCVar) == "function" then
		local ok, value = pcall(_G.GetCVar, name)
		if ok then return value end
	end
	return nil
end

---@param writer function|nil
---@param name string
---@param text string
---@return boolean
local function tryWriteCvar(writer, name, text)
	if type(writer) ~= "function" then return false end
	local ok = pcall(writer, name, text)
	return ok and readBlizzardCvar(name) == text
end

-- The CVar API takes a cstring value and rejects read-only or secure CVars *without raising*
-- (CVarDocumentation: value is cstring, RequiresValidAndPublicCVar / RequiresNonReadOnlyCVar /
-- RequiresNonSecureCVar). Write the string form, then read it back to prove it landed.
---@param name string
---@param value string
---@return boolean written
local function writeBlizzardCvar(name, value)
	-- A CVar this client does not expose is not a failure, it is simply not part of that
	-- client's model. GetCVar answers nil for unknown names on every supported family.
	if readBlizzardCvar(name) == nil then return true end
	local text = tostring(value)
	local modern = _G.C_CVar and _G.C_CVar.SetCVar
	if tryWriteCvar(modern, name, text) then return true end
	if tryWriteCvar(_G.SetCVar, name, text) then return true end
	return false
end

---@return table|nil frame the client's combat-text renderer, if it is loaded
local function getCombatTextFrame()
	local frame = _G.CombatText
	if type(frame) == "table" and type(frame.IsEventRegistered) == "function" then
		return frame
	end
	return nil
end

--- Whether the client's renderer is currently receiving combat-text events.
--- This - not our own CVar write - is what decides whether numbers appear.
---@return boolean|nil registered nil when the renderer is not loaded
local function isCombatTextRegistered()
	local frame = getCombatTextFrame()
	if not frame then return nil end
	local ok, registered = pcall(frame.IsEventRegistered, frame, "COMBAT_TEXT_UPDATE")
	if not ok then return nil end
	return registered and true or false
end

--- Drive the client's own registration path, so the change lands now instead of next reload.
--- Blizzard does exactly this through CombatTextUtil.UpdateEventRegistration.
---@param enable boolean
---@return boolean applied
local function setCombatTextRegistered(enable)
	local frame = getCombatTextFrame()
	if not frame then return false end
	local util = _G.CombatTextUtil
	if util and type(util.UpdateEventRegistration) == "function" then
		local ok = pcall(util.UpdateEventRegistration, frame, enable)
		if ok then return true end
	end
	if not enable and type(frame.UnregisterAllEvents) == "function" then
		local ok = pcall(frame.UnregisterAllEvents, frame)
		if ok then return true end
	end
	return false
end

--- The value a switch should be handed back to when the addon has no record of it.
--- `GetCVarDefault` is the client's own default answer, so a lost record can never
--- leave Blizzard's text muted for good.
---@param name string
---@return string
local function blizzardCvarFallback(name)
	local modern = _G.C_CVar and _G.C_CVar.GetCVarDefault
	if type(modern) == "function" then
		local ok, value = pcall(modern, name)
		if ok and type(value) == "string" then return value end
	end
	local getter = _G.GetCVarDefault
	if type(getter) == "function" then
		local ok, value = pcall(getter, name)
		if ok and type(value) == "string" then return value end
	end
	return "1"
end

-- What the switches held before the addon muted them. Memory-only on purpose: the record is
-- per session, and `rememberBlizzardCvar` refuses to record "0", so a record lost to a reload
-- still hands the text back instead of leaving the client muted for good.
local savedBlizzardCvars

---@param saved table<string, string>
---@param name string
local function rememberBlizzardCvar(saved, name)
	if saved[name] ~= nil then return end
	local previous = readBlizzardCvar(name)
	if previous == nil then return end
	if previous ~= "0" then
		saved[name] = previous
	else
		saved[name] = blizzardCvarFallback(name)
	end
end

-- Set while ApplyBlizzardFCT is writing, so the CVAR_UPDATE it triggers cannot re-enter it.
local applyingBlizzardFCT = false

function NameplateSCT:ApplyBlizzardFCT()
	if applyingBlizzardFCT then return end
	if not self.db then return end
	local profile = self.db.profile
	if not profile then return end
	applyingBlizzardFCT = true

	-- The addon being switched off must give Blizzard's text back: muting the client while
	-- drawing nothing of our own would leave the player with no numbers at all.
	local suppress = profile.hideBlizzardFCT == true and profile.enabled == true

	if not suppress then
		if savedBlizzardCvars then
			for name, value in pairs(savedBlizzardCvars) do
				writeBlizzardCvar(name, value)
			end
			savedBlizzardCvars = nil
		end
		-- Put the client's renderer back the way the restored value says it should be. A value
		-- the client cannot read means "not muted by us", so hand the text back.
		local master = readBlizzardCvar(BLIZZARD_FCT_MASTER_CVAR)
		setCombatTextRegistered(master ~= "0")
		if type(_G.CombatText_UpdateDisplayedMessages) == "function" then
			pcall(_G.CombatText_UpdateDisplayedMessages)
		end
		-- Nothing is being suppressed, so nothing can be failing.
		if self.diagnostics then self.diagnostics.fctFailed = 0 end
		applyingBlizzardFCT = false
		return
	end

	-- Honoured in screen mode too: the setting is the player's explicit choice, and silently
	-- skipping it because of the display mode is how "I turned it on and nothing happened"
	-- happens.
	savedBlizzardCvars = savedBlizzardCvars or {}
	local saved = savedBlizzardCvars
	local failed = 0

	-- The master switch stops Blizzard_CombatText (self SCT).
	rememberBlizzardCvar(saved, BLIZZARD_FCT_MASTER_CVAR)
	if not writeBlizzardCvar(BLIZZARD_FCT_MASTER_CVAR, "0") then failed = failed + 1 end

	-- Then every per-category floatingCombatText CVar that drives in-world target/pet/heal text.
	for _, name in ipairs(blizzardTextCvars) do
		rememberBlizzardCvar(saved, name)
		if not writeBlizzardCvar(name, "0") then failed = failed + 1 end
	end

	-- The CVar is what survives a reload; the registration is what stops the numbers now.
	setCombatTextRegistered(false)
	if type(_G.CombatText_UpdateDisplayedMessages) == "function" then
		pcall(_G.CombatText_UpdateDisplayedMessages)
	end

	-- Reported by the dashboard: a client that refuses the write must not look like a bug in
	-- the toggle.
	local diagnostics = self.diagnostics
	if diagnostics then diagnostics.fctFailed = failed end
	applyingBlizzardFCT = false
end

-- Defer one frame so startup/loading-screen CVar syncs and other addons finish first.
---@param addon NameplateSCT
local function scheduleBlizzardFCT(addon)
	local timer = _G.C_Timer
	if type(timer) == "table" and type(timer.After) == "function" then
		pcall(timer.After, 0, function()
			if addon.db and addon.db.profile then addon:ApplyBlizzardFCT() end
		end)
	end
end

-- Keep the setting authoritative: the game's own options (or another addon) can turn Blizzard's
-- text back on while the toggle is on, and the player would see numbers return and think this
-- setting broke again. Watch every steered CVar, not only the master switch.
function NameplateSCT:CVAR_UPDATE(_, cvar)
	if type(cvar) ~= "string" then return end
	local canonical = blizzardFCTSet[string.lower(cvar)]
	if not canonical then return end
	if applyingBlizzardFCT then return end
	if not self.db or not self.db.profile then return end
	if not self.db.profile.hideBlizzardFCT or not self.db.profile.enabled then return end
	-- This event is also the echo of our own write, which can arrive after the write returned.
	-- Nothing to do when that CVar already reads off and (for the master) the renderer stopped.
	local value = readBlizzardCvar(canonical)
	local masterOpen = (canonical == BLIZZARD_FCT_MASTER_CVAR and isCombatTextRegistered() == true)
	if value == "0" and not masterOpen then return end
	self:ApplyBlizzardFCT()
end

-- The client can reset these while logging in or on a loading screen, so the setting is
-- re-applied once the world is there and again after the settings bootstrap finishes.
function NameplateSCT:PLAYER_ENTERING_WORLD()
	if self.db and self.db.profile then
		self:ApplyBlizzardFCT()
		scheduleBlizzardFCT(self)
	end
end

function NameplateSCT:SETTINGS_LOADED()
	if self.db and self.db.profile then
		self:ApplyBlizzardFCT()
	end
end

function NameplateSCT:ADDON_LOADED(_, addonName)
	if addonName == "Blizzard_CombatText" and self.db and self.db.profile then
		self:ApplyBlizzardFCT()
	end
end

--- How many combat-text CVars this client has, and how many still read "on".
---@return number steered, number stillOn
function NameplateSCT:GetBlizzardFCTState()
	local steered, stillOn = 0, 0
	local master = readBlizzardCvar(BLIZZARD_FCT_MASTER_CVAR)
	if master ~= nil then
		steered = steered + 1
		if master ~= "0" then stillOn = stillOn + 1 end
	end
	for _, name in ipairs(blizzardTextCvars) do
		local value = readBlizzardCvar(name)
		if value ~= nil then
			steered = steered + 1
			if value ~= "0" then stillOn = stillOn + 1 end
		end
	end
	return steered, stillOn
end

--- Whether the client can still draw its own numbers, read from the client rather than from
--- our own write. A dashboard that trusts the write is how 1.64 reported green while Blizzard
--- kept drawing: the CVar read "0" and nothing consulted it.
---@return boolean stopped, string reason, string localizedReason
function NameplateSCT:GetBlizzardFCTStatus()
	local registered = isCombatTextRegistered()
	if registered == true then
		local key = "the client is still drawing its own text"
		return false, key, (L and rawget(L, key)) or key
	end
	local master = readBlizzardCvar(BLIZZARD_FCT_MASTER_CVAR)
	if master ~= nil and master ~= "0" then
		local raw = BLIZZARD_FCT_MASTER_CVAR .. " still reads " .. tostring(master)
		local fmt = L and rawget(L, "%s still reads %s")
		return false, raw, fmt and fmt:format(BLIZZARD_FCT_MASTER_CVAR, tostring(master)) or raw
	end
	local steered, stillOn = self:GetBlizzardFCTState()
	if stillOn > 0 then
		local raw = stillOn .. " of " .. steered .. " text switches are still on"
		local fmt = L and rawget(L, "%d of %d text switches are still on")
		return false, raw, fmt and fmt:format(stillOn, steered) or raw
	end
	if registered == nil and master == nil and steered == 0 then
		local key = "this client has no combat-text switch"
		return true, key, (L and rawget(L, key)) or key
	end
	local key = "Blizzard's combat text is off"
	return true, key, (L and rawget(L, key)) or key
end

-- Addons that draw their own numbers in the same place. If one of these is loaded, "I turned
-- Blizzard's numbers off and they still show" has a name, instead of another round of guesswork.
local RIVAL_FCT_ADDONS = { "PlateSCT", "ClassicFCT" }

--- Which other number-drawing addons are loaded right now.
---@return string[] names
function NameplateSCT:GetNumberRivals()
	local rivals = {}
	local isLoaded
	local addons = _G.C_AddOns
	if type(addons) == "table" and type(addons.IsAddOnLoaded) == "function" then
		isLoaded = addons.IsAddOnLoaded
	elseif type(_G.IsAddOnLoaded) == "function" then
		isLoaded = _G.IsAddOnLoaded
	end
	if not isLoaded then return rivals end
	for _, name in ipairs(RIVAL_FCT_ADDONS) do
		local ok, loadedOrLoading = pcall(isLoaded, name)
		if ok and loadedOrLoading then rivals[#rivals + 1] = name end
	end
	return rivals
end

----------------
-- NAMEPLATES --
----------------

---@param strataNumber any
---@return string
function NameplateSCT:GetStrata(strataNumber)
	if type(strataNumber) == "number" and STRATAS[strataNumber] then
		return STRATAS[strataNumber]
	end
	return "MEDIUM"
end

----------
-- CORE --
----------

-- AceDB used to keep every setting in the shared `global` namespace, which made profiles
-- (and therefore AceDBOptions) meaningless. Settings now live in `profile`. Copy the old
-- values across exactly once, on the raw saved variable, and keep the legacy table as a
-- recovery copy rather than deleting the player's settings.
local function copyValue(value)
	if type(value) ~= "table" then return value end
	local copy = {}
	for key, item in pairs(value) do copy[key] = copyValue(item) end
	return copy
end

-- Copy a legacy value into the live profile. A nested table is merged key by key: assigning
-- it whole would replace the default subtree, so every key the old saved data did not
-- mention (added by a later version) would be nil afterwards - the settings window then
-- shows blanks and the render path reads nil.
local function mergeInto(target, key, value)
	local existing = target[key]
	if type(value) == "table" and type(existing) == "table" then
		for nestedKey, nestedValue in pairs(value) do
			mergeInto(existing, nestedKey, nestedValue)
		end
	else
		target[key] = copyValue(value)
	end
end

local function migrateSettingsToProfile(db, savedVariableName)
	local saved = rawget(_G, savedVariableName)
	if type(saved) ~= "table" or saved.settingsNamespace == "profile" then
		return false
	end

	local legacy = saved.global
	if type(legacy) == "table" then
		for key, value in pairs(legacy) do
			mergeInto(db.profile, key, value)
		end
	end

	-- Runs once per account: written onto the saved variable, so it survives the profile
	-- being switched, copied or reset later.
	saved.settingsNamespace = "profile"
	return type(legacy) == "table"
end

NameplateSCT.migrateSettingsToProfile = migrateSettingsToProfile

-- Defaults that changed after a build shipped. A profile saved by an older version keeps the
-- old default in its saved variables, so a new default alone would never reach an existing
-- player. Each change is recorded on the saved variable, so it runs once per account and never
-- overrides a player who turns the setting back on afterwards.
---@param db table
---@param savedVariableName string
---@return boolean changed
local function applyDefaultChanges(db, savedVariableName)
	local saved = rawget(_G, savedVariableName)
	if type(saved) ~= "table" then return false end
	local changed = false

	-- Spell icons used to default to on; they are off by default now.
	if saved.iconDefaultOff ~= true then
		if db.profile.showIcon == true then
			db.profile.showIcon = false
			changed = true
		end
		saved.iconDefaultOff = true
	end

	return changed
end

NameplateSCT.applyDefaultChanges = applyDefaultChanges

function NameplateSCT:ConvertDB()
	if type(NameplateSCT.db.profile.strata.offTarget) == "string" then
		for k, v in ipairs(STRATAS) do
			if (v == NameplateSCT.db.profile.strata.offTarget) then
				NameplateSCT.db.profile.strata.offTarget = k
			end
		end
	end
	if type(NameplateSCT.db.profile.strata.target) == "string" then
		for k, v in ipairs(STRATAS) do
			if (v == NameplateSCT.db.profile.strata.target) then
				NameplateSCT.db.profile.strata.target = k
			end
		end
	end
end

function NameplateSCT:OnInitialize()
	-- setup db
	self.db = LibStub("AceDB-3.0"):New("NameplateSCTDB", defaults, true)
	self.migratedSettings = migrateSettingsToProfile(self.db, "NameplateSCTDB")
	self.defaultsUpdated = applyDefaultChanges(self.db, "NameplateSCTDB")

	-- Adjust anything that was edited in the db to be correct
	self:ConvertDB()

	-- setup chat commands
	self:RegisterChatCommand("nsct", "OpenMenu")

	-- setup menu
	self:RegisterMenu()

	-- Update Filters
	self:updateFilterTable(self.db.profile.filter)
	self:updateNPCFilterTable(self.db.profile.npcFilter)

	-- if the addon is turned off in db, turn it off
	if (self.db.profile.enabled == false) then
		self:Disable()
	end
end

-- AceEvent provides RegisterEvent and RegisterMessage but no unit-filtered variant, so
-- that registration needs a plain frame. The previous attempt went through the addon
-- object inside a pcall, failed silently, and never registered anything.
function NameplateSCT:RegisterCastAttribution()
	local castFrame = self.castFrame
	if not castFrame then
		castFrame = CreateFrame("Frame")
		castFrame:SetScript("OnEvent", function(_, event, ...)
			if event == "UNIT_SPELLCAST_SENT" then
				NameplateSCT:UNIT_SPELLCAST_SENT(event, ...)
			elseif event == "UNIT_SPELLCAST_START" then
				NameplateSCT:UNIT_SPELLCAST_START(event, ...)
			elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
				NameplateSCT:UNIT_SPELLCAST_CHANNEL_START(event, ...)
			elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
				NameplateSCT:UNIT_SPELLCAST_CHANNEL_STOP(event, ...)
			elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
				NameplateSCT:UNIT_SPELLCAST_FAILED(event, ...)
			else
				NameplateSCT:UNIT_SPELLCAST_SUCCEEDED(event, ...)
			end
		end)
		self.castFrame = castFrame
	end

	local unitEvents = {
		"UNIT_SPELLCAST_SENT",
		"UNIT_SPELLCAST_START",
		"UNIT_SPELLCAST_CHANNEL_START",
		"UNIT_SPELLCAST_CHANNEL_STOP",
		"UNIT_SPELLCAST_SUCCEEDED",
		"UNIT_SPELLCAST_FAILED",
		"UNIT_SPELLCAST_INTERRUPTED",
	}
	for _, ev in ipairs(unitEvents) do
		local ok = pcall(castFrame.RegisterUnitEvent, castFrame, ev, "player", "pet")
		if not ok then
			pcall(castFrame.RegisterEvent, castFrame, ev)
		end
	end
end

function NameplateSCT:OnEnable()
	playerGUID = UnitGUID("player")

	self:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	self:RegisterEvent("NAME_PLATE_UNIT_REMOVED")

	if hasCombatRestrictions then
		-- Restricted client (Forever / Midnight): UNIT_COMBAT is the only permitted
		-- damage source. Attribution comes from the player's own casts, auto-attack state,
		-- and player-filtered unit auras.
		self:RegisterEvent("UNIT_COMBAT")
		self:RegisterEvent("PLAYER_ENTER_COMBAT")
		self:RegisterEvent("PLAYER_LEAVE_COMBAT")
		-- Your own swing, timestamped by the client's swing timer. Without it a white hit on
		-- your target cannot be told apart from another player's swing on the same mob.
		pcall(self.RegisterEvent, self, "PLAYER_SWING")
		self:RegisterEvent("START_AUTOREPEAT_SPELL")
		self:RegisterEvent("STOP_AUTOREPEAT_SPELL")
		self:RegisterEvent("PLAYER_TARGET_CHANGED")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		self:RegisterEvent("PLAYER_DEAD")
		self:RegisterCastAttribution()
	else
		pcall(self.RegisterEvent, self, "COMBAT_LOG_EVENT_UNFILTERED")
	end

	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	pcall(self.RegisterEvent, self, "SETTINGS_LOADED")
	self:RegisterEvent("ADDON_LOADED")
	-- Re-assert the Blizzard-text setting when the game's own options or another addon try to turn it back on.
	self:RegisterEvent("CVAR_UPDATE")

	self.db.profile.enabled = true

	-- The dashboard reports whether the event source is actually subscribed, which is the
	-- difference between "no damage yet" and "nothing is listening".
	local diagnostics = self.diagnostics
	if diagnostics then
		diagnostics.registered = true
		diagnostics.startedAt = GetTime()
		diagnostics.event = hasCombatRestrictions and "UNIT_COMBAT" or "COMBAT_LOG_EVENT_UNFILTERED"
	end

	self:ApplyBlizzardFCT()
	scheduleBlizzardFCT(self)
end

function NameplateSCT:OnDisable()
	self:UnregisterAllEvents()
	if self.diagnostics then self.diagnostics.registered = false end

	if self.castFrame then
		self.castFrame:UnregisterAllEvents()
	end
	if self.ClearAttribution then
		self:ClearAttribution()
	elseif self.ClearHealAttribution then
		self:ClearHealAttribution()
	end

	for fontString, _ in pairs(animating) do
		recycleFontString(fontString)
	end

	self.db.profile.enabled = false

	-- Hand Blizzard's own text back: with the addon off, a muted client would leave the player
	-- with no numbers at all.
	self:ApplyBlizzardFCT()
end

---------------
-- ANIMATION --
---------------
local function verticalPath(elapsed, duration, distance)
	return 0, LibEasing.InQuad(elapsed, 0, distance, duration)
end

local function arcPath(elapsed, duration, xDist, yStart, yTop, yBottom)
	local x, y
	local progress = elapsed / duration

	x = progress * xDist

	-- progress 0 to 1
	-- at progress 0, y = yStart
	-- at progress 0.5 y = yTop
	-- at progress 1 y = yBottom

	-- -0.25a + .5b + yStart = yTop
	-- -a + b + yStart = yBottom

	-- -0.25a + .5b + yStart = yTop
	-- .5b + yStart - yTop = 0.25a
	-- 2b + 4yStart - 4yTop = a

	-- -(2b + 4yStart - 4yTop) + b + yStart = yBottom
	-- -2b - 4yStart + 4yTop + b + yStart = yBottom
	-- -b - 3yStart + 4yTop = yBottom

	-- -3yStart + 4yTop - yBottom = b

	-- 2(-3yStart + 4yTop - yBottom) + 4yStart - 4yTop = a
	-- -6yStart + 8yTop - 2yBottom + 4yStart - 4yTop = a
	-- -2yStart + 4yTop - 2yBottom = a

	-- -3yStart + 4yTop - yBottom = b
	-- -2yStart + 4yTop - 2yBottom = a

	local a = -2 * yStart + 4 * yTop - 2 * yBottom
	local b = -3 * yStart + 4 * yTop - yBottom

	y = -a * math.pow(progress, 2) + b * progress + yStart

	return x, y
end

local function powSizing(elapsed, duration, start, middle, finish)
	local size = finish
	if (elapsed < duration) then
		if (elapsed / duration < 0.5) then
			size = LibEasing.OutQuint(elapsed, start, middle - start, duration / 2)
		else
			size = LibEasing.InQuint(elapsed - elapsed / 2, middle, finish - middle, duration / 2)
		end
	end
	return size
end

-- CSS linear() points
local linearPoints = {
	{ 0,     0 },
	{ 0.036, 0.21 },
	{ 0.074, 0.402 },
	{ 0.113, 0.568 },
	{ 0.153, 0.711 },
	{ 0.173, 0.772 },
	{ 0.194, 0.83 },
	{ 0.215, 0.882 },
	{ 0.237, 0.929 },
	{ 0.259, 0.97 },
	{ 0.282, 1.008 },
	{ 0.306, 1.04 },
	{ 0.33,  1.067 },
	{ 0.349, 1.084 },
	{ 0.369, 1.099 },
	{ 0.389, 1.111 },
	{ 0.41,  1.12 },
	{ 0.432, 1.127 },
	{ 0.454, 1.13 },
	{ 0.477, 1.132 },
	{ 0.501, 1.13 },
	{ 0.54,  1.124 },
	{ 0.585, 1.111 },
	{ 0.629, 1.095 },
	{ 0.755, 1.044 },
	{ 0.795, 1.03 },
	{ 0.832, 1.019 },
	{ 0.873, 1.01 },
	{ 0.913, 1.004 },
	{ 0.954, 1.001 },
	{ 1,     1 }
}

local function GetLinearEasing(p)
	if p <= 0 then return linearPoints[1][2] end
	if p >= 1 then return linearPoints[#linearPoints][2] end

	for i = 1, #linearPoints - 1 do
		local p1 = linearPoints[i]
		local p2 = linearPoints[i + 1]
		if p >= p1[1] and p < p2[1] then
			local percent = (p - p1[1]) / (p2[1] - p1[1])
			return p1[2] + (p2[2] - p1[2]) * percent
		end
	end
	return linearPoints[#linearPoints][2]
end

-- Caching rule for restricted clients: only the *plain answer* is ever cached. A secret
-- or refused value is converted to a safe boolean by safeUnitIsUnit / safeUnitIsDead and
-- that boolean is what gets stored, so no secret is held, compared, concatenated or
-- formatted later. The short TTL means a cached answer cannot outlive a restriction change.
local TARGET_CACHE_SECONDS = 0.2
local DEAD_CACHE_SECONDS = 0.25

---@param fontString NameplateSCTFontString
---@param now number
---@return boolean?
local function fontStringTargetState(fontString, now)
	if fontString.targetCheckedAt and (now - fontString.targetCheckedAt) < TARGET_CACHE_SECONDS then
		return fontString.targetValue
	end
	-- safeUnitIsUnit yields a plain boolean: a secret answer never reaches this cache.
	local isTarget = safeUnitIsUnit(fontString.unit, "target")
	fontString.targetCheckedAt = now
	fontString.targetValue = isTarget
	return isTarget
end

---@param fontString NameplateSCTFontString
---@param now number
---@return boolean?
local function fontStringDeadState(fontString, now)
	if fontString.deadCheckedAt and (now - fontString.deadCheckedAt) < DEAD_CACHE_SECONDS then
		return fontString.deadValue
	end
	-- same contract: the refused/secrets case collapses to false before it is stored
	local isDead = safeUnitIsDead(fontString.unit)
	fontString.deadCheckedAt = now
	fontString.deadValue = isDead
	return isDead
end

local function AnimationOnUpdate()
	if (next(animating)) then
		for fontString, _ in pairs(animating) do
			local now = GetTime()
			local duration = fontString.animatingDuration
			local elapsed = now - fontString.animatingStartTime
			if (not duration) or duration <= 0 or elapsed > duration then
				-- the animation is over (a zero duration would divide by zero below)
				recycleFontString(fontString)
			elseif (fontStringDeadState(fontString, now) and fontString.unit ~= "player")
				or not fontString.anchorFrame or not fontString.anchorFrame:IsShown()
			then
				recycleFontString(fontString)
			else
				if not fontString.unit then
					fontString.unit = "player"
				end

				-- Both queries are restricted on Forever and raise there, so they are cached:
				-- asking UnitIsUnit/UnitIsDead for every number on every frame was the hottest
				-- path in the addon.
				local isTarget = fontStringTargetState(fontString, now)

				-- frame level: only when it actually changes
				local frame = fontString:GetParent()
				local strataRequired
				if isTarget then
					strataRequired = NameplateSCT:GetStrata(NameplateSCT.db.profile.strata.target)
				else
					local offTargetStrata = NameplateSCT.db.profile.strata.offTarget
					if NameplateSCT.db.profile.modOffTargetStrata then
						-- Keep off-target text one layer under the target's, whatever the
						-- explicit off-target setting says.
						local targetStrata = tonumber(NameplateSCT.db.profile.strata.target) or 1
						offTargetStrata = math.max(1, targetStrata - 1)
					end
					strataRequired = NameplateSCT:GetStrata(offTargetStrata)
				end
				if fontString.strata ~= strataRequired then
					frame:SetFrameStrata(strataRequired)
					fontString.strata = strataRequired
				end

				-- alpha
				local startAlpha = NameplateSCT.db.profile.formatting.alpha
				if (NameplateSCT.db.profile.useOffTargetAppearance and not isTarget and fontString.unit ~= "player") then
					startAlpha = NameplateSCT.db.profile.offTargetFormatting.alpha
				end

				local alpha
				if fontString.animation == "classicnumbers" then
					if elapsed / duration < 0.3 then
						alpha = LibEasing.OutQuint(elapsed, 0, startAlpha, duration * 0.3)
					else
						alpha = LibEasing.InExpo(elapsed, startAlpha, -startAlpha, duration)
					end
				else
					alpha = LibEasing.InExpo(elapsed, startAlpha, -startAlpha, duration)
				end
				if alpha > 1 then alpha = 1 elseif alpha < 0 then alpha = 0 end -- avoid rare occurences of eg: 1.0003 from the Lib being used to set Alpha
				fontString:SetAlpha(alpha)
				if fontString.shadow then
					-- The shadow fades with the text, never on its own.
					if NameplateSCT.db.profile.textShadow then
						fontString.shadow:SetAlpha(alpha * (NameplateSCT.db.profile.shadow.alpha or 1))
					else
						fontString.shadow:SetAlpha(0)
					end
				end

				-- sizing
				if (fontString.pow) then
					local iconScale = NameplateSCT.db.profile.iconScale
					local height = fontString.startHeight
					if (elapsed < fontString.animatingDuration / 6) then
						fontString:SetText(fontString.NSCTText)
						local size = powSizing(elapsed, fontString.animatingDuration / 6, height / 2, height * 2, height)
						fontString:SetTextHeight(size)
						if fontString.icon then
							if MSQ and NameplateSCT.db.profile.enableMSQ then
								fontString.icon.button:SetSize(size * iconScale, size * iconScale)
							else
								fontString.icon:SetSize(size * iconScale, size * iconScale)
							end
						end
					else
						fontString.pow = nil
						fontString:SetTextHeight(height)
						fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), fontString.NSCTFontSize,
							NameplateSCT.db.profile.fontFlag)
						applyShadow(fontString)
						fontString:SetText(fontString.NSCTText)
						if fontString.icon then
							if MSQ and NameplateSCT.db.profile.enableMSQ then
								fontString.icon.button:SetSize(height * iconScale, height * iconScale)
							else
								fontString.icon:SetSize(height * iconScale, height * iconScale)
							end
						end
					end
				end

				-- position
				local xOffset, yOffset = 0, 0
				if (fontString.animation == "verticalUp") then
					xOffset, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
				elseif (fontString.animation == "verticalDown") then
					xOffset, yOffset = verticalPath(elapsed, fontString.animatingDuration, -fontString.distance)
				elseif (fontString.animation == "fountain") then
					xOffset, yOffset = arcPath(elapsed, fontString.animatingDuration, fontString.arcXDist, 0,
						fontString.arcTop, fontString.arcBottom)
				elseif (fontString.animation == "rainfall") then
					_, yOffset = verticalPath(elapsed, fontString.animatingDuration, -fontString.distance)
					xOffset = fontString.rainfallX
					yOffset = yOffset + fontString.rainfallStartY
				elseif (fontString.animation == "fireworks") then
					-- Fireworks effect: radiates outward from the configured starting radius circle
					local angle = fontString.fireworksAngle or (math.random() * 2 * math.pi)
					local progress = elapsed / fontString.animatingDuration
					-- Use custom linear() easing function
					local easedProgress = GetLinearEasing(progress)
					local distance = (fontString.fireworksDistance or 100) * easedProgress

					-- Get the configured starting radius
					local startRadius = NameplateSCT.db.profile.animations.fireworksRadius
					xOffset = (startRadius + distance) * math.cos(angle)
					yOffset = (startRadius + distance) * math.sin(angle)
				elseif (fontString.animation == "arc") then
					-- Rises like the vertical style while sweeping out to one side.
					local direction = fontString.trajectoryDirection or 1
					_, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
					xOffset = direction *
						LibEasing.OutQuint(elapsed, 0, fontString.arcSweep, fontString.animatingDuration)
				elseif (fontString.animation == "sway") then
					-- Rises while drifting out to one side and back.
					local direction = fontString.trajectoryDirection or 1
					local progress = elapsed / fontString.animatingDuration
					_, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
					xOffset = direction * math.sin(progress * math.pi) * fontString.swayWidth
				elseif (fontString.animation == "wave") then
					-- Rises while oscillating through a couple of lateral passes.
					local direction = fontString.trajectoryDirection or 1
					local progress = elapsed / fontString.animatingDuration
					_, yOffset = verticalPath(elapsed, fontString.animatingDuration, fontString.distance)
					xOffset = direction * math.sin(progress * math.pi * 2.5) * fontString.waveWidth *
						(1 - progress * ANIMATION_WAVE_DECAY)
				elseif (fontString.animation == "classic") then
					-- ClassicFCT's classic preset: a straight linear rise over the animation.
					-- The duration is the Animation speed setting, like every other style.
					yOffset = fontString.distance * (elapsed / fontString.animatingDuration)
				elseif (fontString.animation == "classicnumbers") then
					-- ClassicNumbers preset: crits fan around the plate without drifting,
					-- while normal hits pop upward with OutQuad easing in alternating lanes.
					xOffset = fontString.classicLaneX or 0
					if fontString.classicCrit then
						yOffset = fontString.classicLaneY or 0
					else
						yOffset = (fontString.classicLaneY or 0) +
							LibEasing.OutQuad(elapsed, 0, fontString.distance, duration)
					end
					-- elseif (fontString.animation == "shake") then
					-- TODO
				end

				if fontString.animation == "fireworks" then
					-- -- Fireworks effect ignores global offset and random jitter, always relative to center
					fontString:SetPoint("CENTER", fontString.anchorFrame, "CENTER", xOffset, yOffset)
				elseif fontString.screenMode then
					-- Screen mode: the anchor is already the configured area, so only the
					-- jitter applies.
					fontString:SetPoint("CENTER", fontString.anchorFrame, "CENTER",
						xOffset + randomOffset.x[fontString],
						yOffset + randomOffset.y[fontString])
				else
					if fontString.unit == "player" then -- player frame
						fontString:SetPoint("CENTER", fontString.anchorFrame, "CENTER",
							NameplateSCT.db.profile.xOffsetPersonal + xOffset + randomOffset.x[fontString],
							NameplateSCT.db.profile.yOffsetPersonal + yOffset + randomOffset.y[fontString]) -- Only allows for adjusting vertical offset
					else                                                                 -- nameplate frames
						fontString:SetPoint("CENTER", fontString.anchorFrame, "CENTER",
							NameplateSCT.db.profile.xOffset + xOffset + randomOffset.x[fontString],
							NameplateSCT.db.profile.yOffset + yOffset + randomOffset.y[fontString])
					end
				end
			end
		end
		if MSQ and NameplateSCT.db.profile.enableMSQ and NameplateSCT.db.profile.showIcon and NameplateSCT.frame.MSQGroup then
			NameplateSCT.frame.MSQGroup:ReSkin()
		end
	else
		-- nothing in the animation list, so just kill the onupdate
		NameplateSCT.frame:SetScript("OnUpdate", nil)
	end
end

local arcDirection = 1
---@param fontString NameplateSCTFontString
---@param anchorFrame Frame|string?
---@param duration number
---@param animation string?
function NameplateSCT:Animate(fontString, anchorFrame, duration, animation)
	animation = animation or "verticalUp"
	-- A profile saved before a style was added or removed can still name one that no longer has
	-- a branch; fall back to the default vertical style instead of leaving the number still.
	if not animationValues[animation] then animation = "verticalUp" end

	fontString.animation = animation
	fontString.trajectoryDirection = (math.random() < 0.5) and -1 or 1
	fontString.animatingDuration = math.max(duration or 1, 0.05)
	fontString.animatingStartTime = GetTime()
	fontString.anchorFrame = anchorFrame == "player" and UIParent or anchorFrame

	if (animation == "verticalUp") then
		fontString.distance = ANIMATION_VERTICAL_DISTANCE
	elseif (animation == "verticalDown") then
		fontString.distance = ANIMATION_VERTICAL_DISTANCE
	elseif (animation == "classic") then
		fontString.distance = ANIMATION_CLASSIC_DISTANCE
	elseif (animation == "classicnumbers") then
		local isCrit = fontString.pow and true or false
		fontString.classicCrit = isCrit
		fontString.distance = ANIMATION_VERTICAL_DISTANCE
		local activeCount = 0
		for activeFs, _ in pairs(animating) do
			if activeFs ~= fontString
				and activeFs.animation == "classicnumbers"
				and activeFs.anchorFrame == fontString.anchorFrame
				and (activeFs.classicCrit == isCrit)
			then
				activeCount = activeCount + 1
			end
		end
		local slot = activeCount + 1
		if isCrit then
			if slot == 1 then
				fontString.classicLaneX = 0
				fontString.classicLaneY = 10
			else
				local idx = slot - 1
				local side = (idx % 2 == 1) and 1 or -1
				local lane = math.floor((idx - 1) / 2) + 1
				fontString.classicLaneX = side * lane * 55
				fontString.classicLaneY = 10 + lane * 12
			end
		else
			local lanes = { 0, 60, -60, 120, -120 }
			local laneIndex = ((slot - 1) % 5) + 1
			local row = math.floor((slot - 1) / 5)
			fontString.classicLaneX = lanes[laneIndex]
			fontString.classicLaneY = 8 + row * 18
		end
	elseif (animation == "arc") then
		fontString.distance = ANIMATION_VERTICAL_DISTANCE
		fontString.arcSweep = ANIMATION_ARC_SWEEP
	elseif (animation == "sway") then
		fontString.distance = ANIMATION_VERTICAL_DISTANCE
		fontString.swayWidth = ANIMATION_SWAY_WIDTH
	elseif (animation == "wave") then
		fontString.distance = ANIMATION_VERTICAL_DISTANCE
		fontString.waveWidth = ANIMATION_WAVE_WIDTH
	elseif (animation == "fountain") then
		fontString.arcTop = math.random(ANIMATION_ARC_Y_TOP_MIN, ANIMATION_ARC_Y_TOP_MAX)
		fontString.arcBottom = -math.random(ANIMATION_ARC_Y_BOTTOM_MIN, ANIMATION_ARC_Y_BOTTOM_MAX)
		fontString.arcXDist = arcDirection * math.random(ANIMATION_ARC_X_MIN, ANIMATION_ARC_X_MAX)

		arcDirection = arcDirection * -1
	elseif (animation == "rainfall") then
		fontString.distance = math.random(ANIMATION_RAINFALL_Y_MIN, ANIMATION_RAINFALL_Y_MAX)
		fontString.rainfallX = math.random(-ANIMATION_RAINFALL_X_MAX, ANIMATION_RAINFALL_X_MAX)
		fontString.rainfallStartY = -math.random(ANIMATION_RAINFALL_Y_START_MIN, ANIMATION_RAINFALL_Y_START_MAX)
	elseif (animation == "fireworks") then
		fontString.fireworksAngle = math.random() * 2 * math.pi
		fontString.fireworksDistance = math.random(80, 150)
		-- elseif (animation == "shake") then
		--	 fontString.deflection = ANIMATION_SHAKE_DEFLECTION
		--	 fontString.numShakes = ANIMATION_SHAKE_NUM_SHAKES
	end

	animating[fontString] = true
	randomOffset.x[fontString] = NameplateSCT.db.profile.xVariance > 0 and
		math.random(-NameplateSCT.db.profile.xVariance, NameplateSCT.db.profile.xVariance) or 0
	randomOffset.y[fontString] = NameplateSCT.db.profile.yVariance > 0 and
		math.random(-NameplateSCT.db.profile.yVariance, NameplateSCT.db.profile.yVariance) or 0

	-- start onupdate if it's not already running
	if (NameplateSCT.frame:GetScript("OnUpdate") == nil) then
		NameplateSCT.frame:SetScript("OnUpdate", AnimationOnUpdate)
	end
end

------------
-- EVENTS --
------------

function NameplateSCT:NAME_PLATE_UNIT_ADDED(event, unitID)
	if event ~= "NAME_PLATE_UNIT_ADDED" or not unitID then return end

	-- Only a plain, readable GUID is ever recorded: the helper answers nil for a refused or
	-- secret unit token, so nothing secret reaches the caches below.
	local guid = safeUnitGUID(unitID)
	if not guid then return end

	unitToGuid[unitID] = guid
	guidToUnit[guid] = unitID
end

function NameplateSCT:NAME_PLATE_UNIT_REMOVED(event, unitID)
	if event ~= "NAME_PLATE_UNIT_REMOVED" or not unitID then return end

	local guid = unitToGuid[unitID]

	unitToGuid[unitID] = nil
	if guid and not isSecretValue(guid) then
		guidToUnit[guid] = nil
	end

	if self.ForgetUnitAttribution then
		self:ForgetUnitAttribution(unitID)
	end

	-- recycle any fontStrings attached to this unit
	for fontString, _ in pairs(animating) do
		if fontString.unit == unitID then
			recycleFontString(fontString)
		end
	end
end

-- Which switch governs a combat-log hit. The event name carries the kind, so the same table
-- serves both damage paths.
---@param clue string
---@return string
local function cleuCategory(clue)
	if string.find(clue, "SWING", 1, true) then return "showMeleeDamage" end
	if string.find(clue, "RANGE", 1, true) then return "showRangedDamage" end
	if string.find(clue, "PERIODIC", 1, true) then return "showPeriodicDamage" end
	return "showSpellDamage"
end

function NameplateSCT:CombatFilter(_, clue, _, sourceGUID, _, sourceFlags, _, destGUID, _, _, _, ...)
	local d = NameplateSCT.diagnostics
	if d then
		d.events = d.events + 1; d.lastEvent = GetTime()
	end
	if not clue or not destGUID or isSecretValue(clue) or isSecretValue(sourceGUID) or isSecretValue(destGUID) then
		return countDrop("secret values blocked")
	end
	playerGUID = playerGUID or UnitGUID("player")
	local isHeal = string.find(clue, "_HEAL", 1, true) ~= nil
	if NameplateSCT.db.profile.personalOnly and NameplateSCT.db.profile.personal and playerGUID ~= destGUID then
		return countDrop("personal only")                   -- Cancel out any non player targetted abilities if you have personalSCT only enabled
	end
	if NameplateSCT.db.profile.filterEnabled and destGUID then -- Filter out mobId's if needed
		local _, _, _, _, _, destUnitId = strsplit("-", destGUID)
		destUnitId = tostring(destUnitId) or "1"
		if (NameplateSCT.db.profile.inverseNPCFilter and not npcFiltersTable[destUnitId]) -- Inverse filter
			or
			(not NameplateSCT.db.profile.inverseNPCFilter and npcFiltersTable[destUnitId]) -- Normal Filter
		then
			return countDrop("npc filter")
		end
	end
	if playerGUID == sourceGUID or (NameplateSCT.db.profile.personal and playerGUID == destGUID) then -- Player events
		local destUnit = guidToUnit[destGUID]
		if (destUnit) or (destGUID == playerGUID and (NameplateSCT.db.profile.personal or isHeal)) then
			if isHeal then
				if playerGUID ~= sourceGUID then
					return countDrop("not your heal")
				end
				-- SPELL_HEAL / SPELL_PERIODIC_HEAL carry the same shape: spell, then the amount.
				local spellId, spellName, _, healAmount, _, _, healCrit = ...
				if spellId and spellId == 0 then spellId = nil end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				return self:HealEvent(destGUID, spellName, healAmount, healCrit, spellId)
			elseif string.find(clue, "_MISSED") then
				local spellName, missType, spellId, amount, school, critical

				if (string.find(clue, "SWING")) then
					missType, _, amount, critical = ...
				else
					spellId, spellName, school, missType, _, amount, critical = ...
				end
				if spellId and spellId == 0 then
					spellId = nil -- Don't pass spellId 0
				end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName] or
						filtersTable["missed"]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				if missType == "ABSORB" then --Show absorbed as damage
					self:DamageEvent(destGUID, spellName, 0, -1, school, critical, spellId, amount)
				else
					self:MissEvent(destGUID, spellName, missType, spellId)
				end
			elseif string.find(clue, "_DAMAGE") or string.find(clue, "DAMAGE_SHIELD") then -- After _MISSED to not catch SPELL_DAMAGE_SHIELD_MISSED
				local spellName, amount, overkill, school, critical, spellId, absorbed
				if (string.find(clue, "SWING")) then
					spellName, amount, overkill, _, _, _, absorbed, critical = "melee", ...
				elseif (string.find(clue, "ENVIRONMENTAL")) then
					spellName, amount, overkill, school, _, _, absorbed, critical = ...
				elseif (string.find(clue, "RANGE_DAMAGE")) then
					-- Auto Shot and wand shots are ranged auto-attacks, not abilities: keep the id
					-- for the icon, but mark them "melee" so they take the white swing colour.
					spellId, _, _, amount, overkill, school, _, _, absorbed, critical = ...
					spellName = "melee"
				else
					spellId, spellName, _, amount, overkill, school, _, _, absorbed, critical = ...
				end
				if spellId and spellId == 0 then
					spellId = nil -- Don't pass spellId 0
				end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				self:DamageEvent(destGUID, spellName, amount, overkill, school, critical, spellId, absorbed,
					cleuCategory(clue))
			end
		end
	elseif sourceFlags and (bit.band(sourceFlags, COMBATLOG_OBJECT_TYPE_GUARDIAN) > 0 or bit.band(sourceFlags, COMBATLOG_OBJECT_TYPE_PET) > 0) and bit.band(sourceFlags, COMBATLOG_OBJECT_AFFILIATION_MINE) > 0 then -- Pet/Guardian events
		local destUnit = guidToUnit[destGUID]
		if (destUnit) or (destGUID == playerGUID and (NameplateSCT.db.profile.personal or isHeal)) then
			if isHeal then
				local spellId, spellName, _, healAmount, _, _, healCrit = ...
				if spellId and spellId == 0 then spellId = nil end
				return self:HealEvent(destGUID, spellName, healAmount, healCrit, spellId)
			elseif string.find(clue, "_MISSED") then
				local spellName, missType, spellId, amount, critical

				if (string.find(clue, "SWING")) then
					missType, _, amount, critical = ...
				else
					spellId, spellName, _, missType, _, amount, critical = ...
				end
				if spellId and spellId == 0 then
					spellId = nil -- Don't pass spellId 0
				end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName] or
						filtersTable["missed"]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				if missType == "ABSORB" then
					self:DamageEvent(destGUID, spellName, 0, -1, "pet", critical, spellId, amount)
				end
			elseif string.find(clue, "_DAMAGE") or string.find(clue, "DAMAGE_SHIELD") then -- After _MISSED to not catch SPELL_DAMAGE_SHIELD_MISSED
				local spellName, amount, overkill, critical, spellId, absorbed
				if (string.find(clue, "SWING")) then
					spellName, amount, overkill, _, _, _, absorbed, critical, _, _, _ = "pet", ...
				elseif (string.find(clue, "ENVIRONMENTAL")) then
					spellName, amount, overkill, _, _, _, absorbed, critical = ...
				else
					spellId, spellName, _, amount, overkill, _, _, _, absorbed, critical = ...
				end
				if spellId and spellId == 0 then
					spellId = nil -- Don't pass spellId 0
				end
				if NameplateSCT.db.profile.filterEnabled then
					local spellInFilter = filtersTable[tostring(spellId)] or filtersTable[spellName]
					if (NameplateSCT.db.profile.inverseSpellFilter and not spellInFilter) or (not NameplateSCT.db.profile.inverseSpellFilter and spellInFilter) then
						return
					end
				end
				self:DamageEvent(destGUID, spellName, amount, overkill, "pet", critical, spellId, absorbed,
					cleuCategory(clue), true)
			end
		end
	end
end

function NameplateSCT:COMBAT_LOG_EVENT_UNFILTERED()
	local getEventInfo = C_CombatLog and C_CombatLog.GetCurrentEventInfo or CombatLogGetCurrentEventInfo
	if getEventInfo then
		return NameplateSCT:CombatFilter(getEventInfo())
	end
end

----------------------------------------------------------------------------------
-- RESTRICTED CLIENT PATH (Forever / Midnight): UNIT_COMBAT + secret values
----------------------------------------------------------------------------------
-- The combat log is not usable there, UnitGUID is secret for nameplates and UnitIsUnit
-- is unreliable, so a hit is anchored by resolving the unit token to its nameplate
-- frame instead of banking a GUID -> unit table. UNIT_COMBAT reports one hit once per
-- alias of the same unit ("nameplate3", "target", ...): duplicates are collapsed on the
-- resolved plate frame, and the (secret) amount is passed to the FontString untouched.

local MISS_ACTIONS = {
	ABSORB = true,
	BLOCK = true,
	DEFLECT = true,
	DODGE = true,
	EVADE = true,
	IMMUNE = true,
	MISS = true,
	PARRY = true,
	REFLECT = true,
	RESIST = true,
}

local HIT_ACTIONS = {
	WOUND = true, SPELL = true, DAMAGE = true, RANGE = true, SWING = true, PERIODIC = true,
}

local MODERN_DUPLICATE_WINDOW = 0.05
local ATTRIBUTION_WINDOW = 1.2
-- Healing timing. A direct heal lands with the cast that produced it, so the strict window is a
-- few frames rather than the old 1.6 s — in a 40-man raid that window was five times the exposure
-- for no gain. The HoT tail cannot identify who healed the recipient (UNIT_COMBAT carries no
-- caster), so it admits about one number per HoT tick instead of every heal the recipient takes.
local HEAL_WINDOW = {
	CAST = 2.0,
	STRICT_CAST = 0.8,
	CHANNEL = 12.0,
	HOT = 12.0,
	HOT_GAP = 1.8,
}
local DAMAGE_CAST_WINDOW = 2.0
local AOE_CAST_WINDOW = 1.8
local STRICT_AOE_CAST_WINDOW = 1.4
local GROUND_AOE_WINDOW = 8.0
local DAMAGE_CHANNEL_MAX = 12.0
local CAST_META_TTL = 15.0
local MAX_TRACKED_HEAL_RECIPIENTS = 16
local MAX_PENDING_DAMAGE_CASTS = 24
local AUTO_ATTACK_SPELL_ID = 6603
local AUTO_SHOT_SPELL_ID = 75
local DEFAULT_SWING_SPEED = 1.6
local STRICT_SWING_MIN_GAP = 0.55
-- Swing timing, sized for a large group. Every window here is a moment where a hit that is not
-- yours can be admitted because the client reports the victim, not the attacker, so they are the
-- tightest values that still survive the swing stamp plus the server's damage confirmation. The
-- dashboard probe measured that delay: at 0.05 s the white hit still drew, so the damage rides the
-- stamp rather than lagging a round trip behind it. 0.10 s ships as the floor rather than 0.05
-- because a slow client can take two frames (66 ms at 30 fps) to hand the pair over.
--   EARLY/LATE  how far off your predicted beat a physical hit may land (the beat model is only
--               used while no PLAYER_SWING stamp is pending).
--   PLAYER      how long after your own PLAYER_SWING a physical hit still counts as that swing.
--   PROC        how long the swing's on-hit procs may follow it — Windfury extra attacks, seal
--               damage and weapon enchant procs arrive with, or a tick after, your swing.
--   MAX_PROC_HITS  how many numbers one swing may produce; a Windfury proc is itself two extra
--               attacks, so the budget is exactly those two — a third number could only be a
--               stranger's proc landing in the same window.
-- An on-next-swing ability rides a swing and consumes it: NEXT_SWING_PENDING is how long a queued
-- ability can still be waiting for its swing, NEXT_SWING_LANDED how long the swing it consumed
-- stays associated with it. Cast and AoE windows are NOT in here: they cover projectile and channel
-- travel time, and shortening them would drop your own numbers. The heal timings live in
-- HEAL_WINDOW for the same reason.
local SWING_WINDOW = {
	EARLY = 0.10,
	LATE = 0.25,
	PLAYER = 0.10,
	PROC = 0.10,
	MAX_PROC_HITS = 2,
	NEXT_SWING_PENDING = 3.6,
	NEXT_SWING_LANDED = 0.35,
}
local STRICT_PET_SWING_GAP = 0.75

-- Auto-repeat attacks tracked as white swings / ranged auto-shots rather than abilities.
local AUTO_REPEAT_SPELLS = {
	[75] = true, -- Auto Shot
	[2764] = true, -- Throw
	[3018] = true, -- Shoot
	[5019] = true, -- Shoot (Wand)
	[6603] = true, -- Auto Attack
}

-- Abilities that replace your next melee swing. While one of these is queued it rides a swing of
-- yours and becomes that swing, so the client's separate report of the swing carries no white
-- damage: the number belongs to the ability.
local NEXT_SWING_ABILITIES = {
	[78] = true, -- Heroic Strike
	[284] = true, -- Heroic Strike (rank 2)
	[285] = true, -- Heroic Strike (rank 3)
	[845] = true, -- Cleave
	[1495] = true, -- Mongoose Bite
	[1608] = true, -- Heroic Strike (rank 4)
	[2973] = true, -- Raptor Strike
	[6807] = true, -- Maul
	[6808] = true, -- Maul (rank 2)
	[6809] = true, -- Maul (rank 3)
	[7369] = true, -- Cleave (rank 2)
	[8972] = true, -- Maul (rank 4)
	[9745] = true, -- Maul (rank 5)
	[9880] = true, -- Maul (rank 6)
	[9881] = true, -- Maul (rank 7)
	[11564] = true, -- Heroic Strike (rank 5)
	[11565] = true, -- Heroic Strike (rank 6)
	[11566] = true, -- Heroic Strike (rank 7)
	[11567] = true, -- Heroic Strike (rank 8)
	[11608] = true, -- Cleave (rank 3)
	[11609] = true, -- Cleave (rank 4)
	[11610] = true, -- Cleave (rank 5)
	[14260] = true, -- Raptor Strike (rank 2)
	[14261] = true, -- Raptor Strike (rank 3)
	[14262] = true, -- Raptor Strike (rank 4)
	[14263] = true, -- Raptor Strike (rank 5)
	[14269] = true, -- Mongoose Bite (rank 2)
	[14270] = true, -- Mongoose Bite (rank 3)
	[14271] = true, -- Mongoose Bite (rank 4)
	[20569] = true, -- Cleave (rank 6)
	[25231] = true, -- Cleave (rank 7)
	[25286] = true, -- Heroic Strike (rank 9)
	[26996] = true, -- Maul (rank 8)
	[27014] = true, -- Raptor Strike (rank 6)
	[29707] = true, -- Heroic Strike (rank 10)
	[30324] = true, -- Heroic Strike (rank 11)
	[36916] = true, -- Mongoose Bite (rank 5)
	[47449] = true, -- Heroic Strike (rank 12)
	[47450] = true, -- Heroic Strike (rank 13)
	[47519] = true, -- Cleave (rank 8)
	[47520] = true, -- Cleave (rank 9)
	[48479] = true, -- Maul (rank 9)
	[48480] = true, -- Maul (rank 10)
	[48995] = true, -- Raptor Strike (rank 7)
	[48996] = true, -- Raptor Strike (rank 8)
}

-- Helpful non-healing buffs, dispels, resurrections and utility spells that must never
-- open a healing attribution window just because IsSpellHelpful returns true.
local NON_HEAL_HELPFUL_SPELLS = {
	[130] = true, -- Slow Fall
	[131] = true, -- Water Breathing
	[467] = true, -- Thorns
	[469] = true, -- Commanding Shout
	[475] = true, -- Remove Curse
	[527] = true, -- Purify / Dispel Magic
	[528] = true, -- Dispel Magic / Cure Disease
	[546] = true, -- Water Walking
	[1022] = true, -- Blessing of Protection
	[1044] = true, -- Blessing of Freedom
	[1126] = true, -- Mark of the Wild
	[1243] = true, -- Power Word: Fortitude
	[1459] = true, -- Arcane Intellect
	[2006] = true, -- Resurrection
	[2008] = true, -- Ancestral Spirit
	[3411] = true, -- Intervene
	[3714] = true, -- Path of Frost
	[4987] = true, -- Cleanse
	[5118] = true, -- Aspect of the Cheetah
	[5697] = true, -- Unending Breath
	[6346] = true, -- Fear Ward
	[6673] = true, -- Battle Shout
	[6940] = true, -- Blessing of Sacrifice
	[7328] = true, -- Redemption
	[10060] = true, -- Power Infusion
	[19574] = true, -- Bestial Wrath
	[19740] = true, -- Blessing of Might
	[19742] = true, -- Blessing of Wisdom
	[20217] = true, -- Blessing of Kings
	[20484] = true, -- Rebirth
	[20707] = true, -- Soulstone
	[21562] = true, -- Power Word: Fortitude (Raid)
	[29166] = true, -- Innervate
	[34477] = true, -- Misdirection
	[50769] = true, -- Revive
	[51886] = true, -- Cleanse Spirit
	[61999] = true, -- Raise Ally
	[115178] = true, -- Resuscitate
	[115450] = true, -- Detox
	[116849] = true, -- Life Cocoon
}

-- Healing over time, ground-heal and passive-heal spells whose ticks continue past the initial cast.
local HOT_HEAL_SPELLS = {
	[139] = true, -- Renew
	[724] = true, -- Lightwell
	[740] = true, -- Tranquility
	[774] = true, -- Rejuvenation
	[974] = true, -- Earth Shield
	[5394] = true, -- Healing Stream Totem
	[8936] = true, -- Regrowth
	[28880] = true, -- Gift of the Naaru
	[33076] = true, -- Prayer of Mending
	[33763] = true, -- Lifebloom
	[48438] = true, -- Wild Growth
	[51945] = true, -- Earthliving
	[53563] = true, -- Beacon of Light
	[59542] = true, -- Gift of the Naaru
	[59543] = true, -- Gift of the Naaru
	[59544] = true, -- Gift of the Naaru
	[59545] = true, -- Gift of the Naaru
	[59547] = true, -- Gift of the Naaru
	[59548] = true, -- Gift of the Naaru
	[61295] = true, -- Riptide
	[64843] = true, -- Divine Hymn
	[73920] = true, -- Healing Rain
	[108280] = true, -- Healing Tide Totem
	[115151] = true, -- Renewing Mist
	[121093] = true, -- Gift of the Naaru
	[124682] = true, -- Enveloping Mist
	[145205] = true, -- Efflorescence
	[355936] = true, -- Dream Breath
	[364343] = true, -- Echo
	[366155] = true, -- Reversion
}

-- Self-centered heals that only ever heal the caster (or caster + pet for Exhilaration), so
-- they must not open a window that admits other players' heals on nearby allies.
local SELF_ONLY_HEAL_SPELLS = {
	[5512] = "self",       -- Create Healthstone
	[6262] = "self",       -- Healthstone
	[12975] = "self",      -- Last Stand
	[19236] = "self",      -- Desperate Prayer
	[22842] = "self",      -- Frenzied Regeneration
	[34428] = "self",      -- Victory Rush
	[49998] = "self",      -- Death Strike
	[108238] = "self",     -- Renewal
	[109304] = "self_or_pet", -- Exhilaration
	[185311] = "self",     -- Crimson Vial
	[202168] = "self",     -- Impending Victory
	[234153] = "self",     -- Drain Life
}

-- Multi-target, splash, beacon or totem heals that legitimately land on friendly units other
-- than a single explicit target.
local AOE_HEAL_SPELLS = {
	[596] = true, -- Prayer of Healing
	[724] = true, -- Lightwell
	[740] = true, -- Tranquility
	[1064] = true, -- Chain Heal
	[5394] = true, -- Healing Stream Totem
	[15237] = true, -- Holy Nova
	[15286] = true, -- Vampiric Embrace
	[28880] = true, -- Gift of the Naaru
	[33076] = true, -- Prayer of Mending
	[34861] = true, -- Circle of Healing / Holy Word: Sanctify
	[48438] = true, -- Wild Growth
	[59542] = true, -- Gift of the Naaru
	[59543] = true, -- Gift of the Naaru
	[59544] = true, -- Gift of the Naaru
	[59545] = true, -- Gift of the Naaru
	[59547] = true, -- Gift of the Naaru
	[59548] = true, -- Gift of the Naaru
	[64843] = true, -- Divine Hymn
	[73920] = true, -- Healing Rain
	[85222] = true, -- Light of Dawn
	[88685] = true, -- Holy Word: Sanctify
	[98008] = true, -- Spirit Link Totem
	[108280] = true, -- Healing Tide Totem
	[110744] = true, -- Divine Star
	[114165] = true, -- Holy Prism
	[115310] = true, -- Revival
	[120517] = true, -- Halo
	[120644] = true, -- Halo
	[121093] = true, -- Gift of the Naaru
	[123986] = true, -- Chi Burst
	[132157] = true, -- Holy Nova
	[145205] = true, -- Efflorescence
	[157153] = true, -- Cloudburst Totem
	[191837] = true, -- Essence Font
	[194509] = true, -- Power Word: Radiance
	[196725] = true, -- Refreshing Jade Wind
	[197995] = true, -- Wellspring
	[207778] = true, -- Downpour
	[323764] = true, -- Convoke the Spirits
	[355913] = true, -- Emerald Blossom
	[355936] = true, -- Dream Breath
	[363534] = true, -- Rewind
	[367226] = true, -- Spiritbloom
	[391528] = true, -- Convoke the Spirits
}

-- Spells that can deal damage even when the client also considers them helpful.
local DUAL_USE_DAMAGE_SPELLS = {
	[15237] = true, -- Holy Nova
	[20473] = true, -- Holy Shock
	[47540] = true, -- Penance
	[110744] = true, -- Divine Star
	[120644] = true, -- Halo
	[132157] = true, -- Holy Nova
	[194509] = true, -- Power Word: Radiance
	[323764] = true, -- Convoke the Spirits
	[391528] = true, -- Convoke the Spirits
}

-- Multi-target, cleave, chain or placed AoE offensive spells that hit units other than the
-- current single target.
local AOE_DAMAGE_SPELLS = {
	[10] = true,  -- Blizzard
	[120] = true, -- Cone of Cold
	[421] = true, -- Chain Lightning
	[779] = true, -- Swipe
	[845] = true, -- Cleave
	[1449] = true, -- Arcane Explosion
	[1535] = true, -- Fire Nova
	[1680] = true, -- Whirlwind
	[1949] = true, -- Hellfire
	[2120] = true, -- Flamestrike
	[2643] = true, -- Multi-Shot
	[3599] = true, -- Searing Totem
	[5740] = true, -- Rain of Fire
	[6343] = true, -- Thunder Clap
	[8190] = true, -- Magma Totem
	[11113] = true, -- Blast Wave
	[12328] = true, -- Sweeping Strikes
	[13813] = true, -- Explosive Trap
	[13877] = true, -- Blade Flurry
	[15237] = true, -- Holy Nova
	[16914] = true, -- Hurricane
	[20424] = true, -- Seals of Command / Hammer of the Righteous
	[26573] = true, -- Consecration
	[27243] = true, -- Seed of Corruption
	[42223] = true, -- Rain of Fire
	[43265] = true, -- Death and Decay
	[46968] = true, -- Shockwave
	[47897] = true, -- Shadowflame
	[48045] = true, -- Mind Sear
	[48505] = true, -- Starfall
	[49184] = true, -- Howling Blast
	[50842] = true, -- Pestilence
	[51490] = true, -- Thunderstorm
	[51723] = true, -- Fan of Knives
	[53385] = true, -- Divine Storm
	[53595] = true, -- Hammer of the Righteous
	[61882] = true, -- Earthquake
	[77758] = true, -- Thrash
	[101546] = true, -- Spinning Crane Kick
	[106785] = true, -- Swipe
	[106830] = true, -- Thrash
	[115181] = true, -- Breath of Fire
	[121411] = true, -- Crimson Tempest
	[132157] = true, -- Holy Nova
	[152277] = true, -- Ravager
	[152280] = true, -- Defile
	[188443] = true, -- Chain Lightning
	[190356] = true, -- Blizzard
	[190411] = true, -- Whirlwind
	[191034] = true, -- Starfall
	[194386] = true, -- Volley
	[196770] = true, -- Remorseless Winter
	[198013] = true, -- Eye Beam
	[213771] = true, -- Swipe
	[228920] = true, -- Ravager
	[257620] = true, -- Multi-Shot
	[258920] = true, -- Immolation Aura
	[260243] = true, -- Volley
	[357208] = true, -- Fire Breath
	[357210] = true, -- Deep Breath
	[359073] = true, -- Eternity Surge
}

-- Ground/totem AoE effects whose damage arrives over several seconds after the cast.
local GROUND_AOE_DAMAGE_SPELLS = {
	[10] = true,  -- Blizzard
	[2120] = true, -- Flamestrike
	[5740] = true, -- Rain of Fire
	[8190] = true, -- Magma Totem
	[13813] = true, -- Explosive Trap
	[16914] = true, -- Hurricane
	[26573] = true, -- Consecration
	[42223] = true, -- Rain of Fire
	[43265] = true, -- Death and Decay
	[48505] = true, -- Starfall
	[61882] = true, -- Earthquake
	[152277] = true, -- Ravager
	[152280] = true, -- Defile
	[190356] = true, -- Blizzard
	[191034] = true, -- Starfall
	[194386] = true, -- Volley
	[228920] = true, -- Ravager
	[260243] = true, -- Volley
}

-- Ground, self-centered, totem and dual-use healing spells whose IsSpellHelpful query may
-- return false on some clients because they do not take a friendly unit target directly.
local HEAL_CAPABLE_SPELLS = {
	[136] = true, -- Mend Pet
	[596] = true, -- Prayer of Healing
	[633] = true, -- Lay on Hands
	[724] = true, -- Lightwell
	[740] = true, -- Tranquility
	[1064] = true, -- Chain Heal
	[5394] = true, -- Healing Stream Totem
	[15237] = true, -- Holy Nova
	[19236] = true, -- Desperate Prayer
	[22842] = true, -- Frenzied Regeneration
	[28880] = true, -- Gift of the Naaru
	[32546] = true, -- Binding Heal
	[34861] = true, -- Circle of Healing / Holy Word: Sanctify
	[48438] = true, -- Wild Growth
	[59542] = true, -- Gift of the Naaru
	[59543] = true, -- Gift of the Naaru
	[59544] = true, -- Gift of the Naaru
	[59545] = true, -- Gift of the Naaru
	[59547] = true, -- Gift of the Naaru
	[59548] = true, -- Gift of the Naaru
	[64843] = true, -- Divine Hymn
	[73920] = true, -- Healing Rain
	[85222] = true, -- Light of Dawn
	[85673] = true, -- Word of Glory
	[88685] = true, -- Holy Word: Sanctify
	[90361] = true, -- Spirit Mend
	[98008] = true, -- Spirit Link Totem
	[108280] = true, -- Healing Tide Totem
	[109304] = true, -- Exhilaration
	[110744] = true, -- Divine Star
	[114165] = true, -- Holy Prism
	[115310] = true, -- Revival
	[120517] = true, -- Halo
	[121093] = true, -- Gift of the Naaru
	[123986] = true, -- Chi Burst
	[145205] = true, -- Efflorescence
	[157153] = true, -- Cloudburst Totem
	[185311] = true, -- Crimson Vial
	[191837] = true, -- Essence Font
	[194509] = true, -- Power Word: Radiance
	[196725] = true, -- Refreshing Jade Wind
	[197721] = true, -- Flourish
	[197995] = true, -- Wellspring
	[207778] = true, -- Downpour
	[323764] = true, -- Convoke the Spirits
	[355913] = true, -- Emerald Blossom
	[355936] = true, -- Dream Breath
	[363534] = true, -- Rewind
	[367226] = true, -- Spiritbloom
	[391528] = true, -- Convoke the Spirits
}

local modernLastHit = {}
-- The last spell this addon attributed a hit to, as { id, at }: one table, because the main
-- chunk is at Lua 5.1's 200-local ceiling.
local attributedSpell = {}
local autoAttackMelee = false
local autoAttackRanged = false

local pendingCastMeta = {}
local lastSentCast
local activeHealChannel
local lastHealCastTime, lastHealSpellID, lastHealPetOnly
local lastHealSelfOnly, lastHealAoe, lastHealHitsLeft, lastHealCastMeta
local recentHealRecipients = {}

local pendingDamageMeta = {}
local lastSentDamageCast
local activeDamageChannel
local pendingDamageCasts = {}
local lastAutoFallbackAt = 0
local lastPetFallbackAt = 0
-- When the player's own auto attack last left (PLAYER_SWING from C_SwingTimer). One swing event
-- authorises exactly one physical number on the current target, which is the only way to tell
-- your white hit apart from another player's on the same mob.
local lastPlayerSwingAt = 0
-- What a single swing of yours carries beyond the swing itself: the on-hit procs admitted inside
-- its window, and the plates whose last swing was consumed by an on-next-swing ability (the
-- client's own report of that swing is not a white hit and must not draw a number).
local swingCarry = { landedAt = {}, procHits = 0, playerSwingAt = 0, seenSwing = false }

local function clearAttributionState()
	attributedSpell = {}
	autoAttackMelee = false
	autoAttackRanged = false
	pendingCastMeta = {}
	lastSentCast = nil
	activeHealChannel = nil
	lastHealCastTime, lastHealSpellID, lastHealPetOnly = nil, nil, nil
	lastHealSelfOnly, lastHealAoe, lastHealHitsLeft, lastHealCastMeta = nil, nil, nil, nil
	recentHealRecipients = {}
	pendingDamageMeta = {}
	lastSentDamageCast = nil
	activeDamageChannel = nil
	pendingDamageCasts = {}
	lastAutoFallbackAt = 0
	lastPetFallbackAt = 0
	lastPlayerSwingAt = 0
	swingCarry.landedAt = {}
	swingCarry.procHits = 0
	swingCarry.playerSwingAt = 0
end

function NameplateSCT:ClearAttribution()
	clearAttributionState()
end

function NameplateSCT:ClearHealAttribution()
	clearAttributionState()
end

---@param unit string?
---@return boolean
local function safeUnitExists(unit)
	if not unit or type(_G.UnitExists) ~= "function" then return false end
	local ok, exists = pcall(_G.UnitExists, unit)
	if not ok or not canaccessvalue(exists) or isSecretValue(exists) then return false end
	return exists == true
end

---@param unit string?
---@return boolean canAttack, boolean known
local function safeUnitAttackable(unit)
	if not unit or unit == "player" or unit == "pet" then return false, true end
	local canAttackFn = _G.UnitCanAttack
	if type(canAttackFn) ~= "function" then return false, false end
	local ok, result = pcall(canAttackFn, "player", unit)
	if not ok or not canaccessvalue(result) or isSecretValue(result) then return false, false end
	return result == true, true
end

---@param unit string?
---@return boolean
local function safeUnitCanAttack(unit)
	local canAttack, known = safeUnitAttackable(unit)
	return known and canAttack
end

---@param unit string?
---@return boolean
local function safeUnitIsFriend(unit)
	if not unit then return false end
	if unit == "player" or unit == "pet" then return true end
	local isFriendFn = _G.UnitIsFriend
	if type(isFriendFn) ~= "function" then return false end
	local ok, result = pcall(isFriendFn, "player", unit)
	if not ok or not canaccessvalue(result) or isSecretValue(result) then return false end
	return result == true
end

---@param unit string?
---@return string?
local function safeUnitName(unit)
	if not unit or type(_G.UnitName) ~= "function" then return nil end
	local ok, name = pcall(_G.UnitName, unit)
	if not ok or not canaccessvalue(name) or isSecretValue(name) then return nil end
	if type(name) ~= "string" or name == "" then return nil end
	return name
end

---@param name string
---@return string shortName, string? realm
local function splitPlayerName(name)
	local dash = string.find(name, "-", 1, true)
	if not dash then return name, nil end
	return string.sub(name, 1, dash - 1), string.sub(name, dash + 1)
end

---@param left string?
---@param right string?
---@return boolean
local function namesMatch(left, right)
	if not left or not right then return false end
	if type(left) ~= "string" or type(right) ~= "string" then return false end
	if left == right then return true end
	local shortLeft, realmLeft = splitPlayerName(left)
	local shortRight, realmRight = splitPlayerName(right)
	if shortLeft == "" or shortLeft ~= shortRight then return false end
	-- Two short names without a realm, or with the same realm, are the same player.
	-- Name-RealmA and Name-RealmB are different players even though the short names match.
	return realmLeft == realmRight
end

---@param unit string?
---@param filter string
---@return boolean
local function hasPlayerAura(unit, filter)
	if not unit or isSecretValue(unit) then return false end
	local getAuraIdsFn = C_UnitAuras and C_UnitAuras.GetUnitAuraInstanceIDs
	if type(getAuraIdsFn) ~= "function" then return false end
	local ok, ids = pcall(getAuraIdsFn, unit, filter, 1)
	if not ok or not canaccessvalue(ids) or isSecretValue(ids) or type(ids) ~= "table" then
		return false
	end
	return #ids > 0
end

---@param unit string?
---@return boolean engaged, boolean known
local function isUnitEngagedWithPlayer(unit)
	if not unit or isSecretValue(unit) then return false, false end
	local threatFn = _G.UnitThreatSituation
	if type(threatFn) ~= "function" then return false, false end
	local ok, status = pcall(threatFn, "player", unit)
	if not ok or not canaccessvalue(status) or isSecretValue(status) then return false, false end
	return status ~= nil, true
end

---@param spellID number
---@return boolean
local function safeIsCurrentSpell(spellID)
	local currentFn = (C_Spell and C_Spell.IsCurrentSpell) or _G.IsCurrentSpell
	if type(currentFn) ~= "function" then return false end
	local ok, current = pcall(currentFn, spellID)
	if not ok or not canaccessvalue(current) or isSecretValue(current) then return false end
	return current == true
end

---@return boolean
local function isAutoAttacking()
	if autoAttackMelee or autoAttackRanged then
		return true
	end
	return safeIsCurrentSpell(AUTO_ATTACK_SPELL_ID) or safeIsCurrentSpell(AUTO_SHOT_SPELL_ID)
end

---@return number
local function strictSwingGap()
	local speedFn = _G.UnitAttackSpeed
	if type(speedFn) == "function" then
		local ok, mainSpeed, offSpeed = pcall(speedFn, "player")
		if canaccessvalue(mainSpeed) then
			if ok and not isSecretValue(mainSpeed)
				and type(mainSpeed) == "number" and mainSpeed > 0.2
			then
				local base = mainSpeed
				if canaccessvalue(offSpeed) and not isSecretValue(offSpeed)
					and type(offSpeed) == "number" and offSpeed > 0.2
				then
					base = math.min(mainSpeed, offSpeed) * 0.5
				end
				return math.max(STRICT_SWING_MIN_GAP, math.min(2.2, base * 0.9))
			end
		end
	end
	return math.max(STRICT_SWING_MIN_GAP, DEFAULT_SWING_SPEED * 0.9)
end

---@param spellID any
---@return boolean
local function isHealCapableSpell(spellID)
	if not spellID or isSecretValue(spellID) or type(spellID) ~= "number" then return false end
	if NON_HEAL_HELPFUL_SPELLS[spellID] then return false end
	if HEAL_CAPABLE_SPELLS[spellID] or HOT_HEAL_SPELLS[spellID] then return true end
	local helpfulFn = (C_Spell and C_Spell.IsSpellHelpful) or _G.IsHelpfulSpell
	if type(helpfulFn) ~= "function" then return false end
	local ok, helpful = pcall(helpfulFn, spellID)
	if not ok or not canaccessvalue(helpful) or isSecretValue(helpful) then return false end
	return helpful == true
end

---@param spellID any
---@return boolean
local function isDamageCapableSpell(spellID)
	if not spellID or isSecretValue(spellID) or type(spellID) ~= "number" then return false end
	if DUAL_USE_DAMAGE_SPELLS[spellID]
		or AOE_DAMAGE_SPELLS[spellID]
		or GROUND_AOE_DAMAGE_SPELLS[spellID]
		or AUTO_REPEAT_SPELLS[spellID]
		or NEXT_SWING_ABILITIES[spellID]
	then
		return true
	end
	if NON_HEAL_HELPFUL_SPELLS[spellID] or HEAL_CAPABLE_SPELLS[spellID] or HOT_HEAL_SPELLS[spellID] then
		return false
	end
	local harmfulFn = (C_Spell and C_Spell.IsSpellHarmful) or _G.IsHarmfulSpell
	if type(harmfulFn) == "function" then
		local ok, harmful = pcall(harmfulFn, spellID)
		if ok and canaccessvalue(harmful) and not isSecretValue(harmful) then
			return harmful == true
		end
	end
	return false
end

---@param spellID number
---@param targetName any
---@param isStrict boolean
---@return boolean
local function isAoeDamageSpell(spellID, targetName, isStrict)
	if AOE_DAMAGE_SPELLS[spellID] or GROUND_AOE_DAMAGE_SPELLS[spellID] then return true end
	if AUTO_REPEAT_SPELLS[spellID] or isStrict then return false end
	-- The cast target can be a secret string on restricted clients. Only a plain,
	-- readable empty name means "untargeted AoE"; an unreadable target is unknown,
	-- never a reason to guess AoE (and never a value to compare with a string).
	if targetName == nil then return true end
	if isSecretValue(targetName) or not canaccessvalue(targetName) or type(targetName) ~= "string" then
		return false
	end
	return targetName == ""
end

---@param token string
---@param wantFriendly boolean
---@return table?
local function inspectCastTarget(token, wantFriendly)
	if not safeUnitExists(token) then return nil end
	if wantFriendly then
		if safeUnitCanAttack(token) then return nil end
	else
		if safeUnitIsFriend(token) then return nil end
		local canAttack, known = safeUnitAttackable(token)
		if known and not canAttack then return nil end
	end
	local plate = getNamePlateForUnit(token)
	local isSelf, selfKnown = safeUnitIsUnit(token, "player")
	local isPet, petKnown = safeUnitIsUnit(token, "pet")
	local isTarget, targetKnown = safeUnitIsUnit(token, "target")
	local isPetTarget = safeUnitExists("pet") and select(1, safeUnitIsUnit(token, "pettarget")) or false
	local name = (not plate) and safeUnitName(token) or nil
	if not plate and not (selfKnown and isSelf) and not (petKnown and isPet)
		and not (targetKnown and isTarget) and not isPetTarget and not name
	then
		return nil
	end
	return {
		plate = plate,
		isPlayer = (selfKnown and isSelf) or false,
		isPet = (petKnown and isPet) or false,
		isTarget = (token == "target") or (targetKnown and isTarget) or false,
		isPetTarget = isPetTarget,
		name = name,
	}
end

---@param targetName any
---@param wantFriendly boolean
---@return table
local function captureCastMeta(targetName, wantFriendly)
	local meta = inspectCastTarget("mouseover", wantFriendly)
		or inspectCastTarget("target", wantFriendly)
		or {}
	if type(targetName) == "string" and canaccessvalue(targetName) and not isSecretValue(targetName) and targetName ~= "" then
		meta.name = targetName
		meta.rawTargetName = targetName
		if wantFriendly then
			local playerName = safeUnitName("player")
			if playerName and namesMatch(targetName, playerName) then
				meta.isPlayer = true
			end
		end
	end
	meta.time = GetTime()
	return meta
end

local function metaHasPinnedTarget(meta)
	if not meta then return false end
	return meta.plate ~= nil or meta.isPlayer == true or meta.isPet == true
		or meta.isTarget == true or meta.isPetTarget == true or meta.name ~= nil
end

---@param unit string
---@param plate any
---@param isPlayer boolean
---@param isPetUnit boolean
---@param unitName string?
---@param onTarget boolean
---@param entry table
---@param explicitOnly boolean?
---@return boolean
local function unitMatchesMeta(unit, plate, isPlayer, isPetUnit, unitName, onTarget, entry, explicitOnly)
	-- Strict mode only accepts a pin recorded from an explicit cast target. The other
	-- fields describe the victim (your current target or your pet's target) and say
	-- nothing about who dealt the hit, so they must not authorize a strict number.
	if explicitOnly then
		-- isPlayer/isPet here were recorded from an explicit cast target that resolved
		-- to you or your pet, so they are name/token pins rather than victim state.
		return (entry.plate ~= nil and plate ~= nil and entry.plate == plate)
			or (entry.name ~= nil and unitName ~= nil and namesMatch(entry.name, unitName))
			or (entry.isPlayer and isPlayer)
			or (entry.isPet and isPetUnit)
	end
	if entry.isPlayer and isPlayer then return true end
	if entry.isPet and isPetUnit then return true end
	if entry.plate and plate and entry.plate == plate then return true end
	if entry.isTarget and (onTarget or unit == "target") then return true end
	if entry.isPetTarget and safeUnitExists("pet") and select(1, safeUnitIsUnit(unit, "pettarget")) then
		return true
	end
	if entry.name and unitName and namesMatch(entry.name, unitName) then return true end
	return false
end

local function pruneTimedList(list, now, maxAge, extraInvalidFn)
	local write = 1
	for read = 1, #list do
		local entry = list[read]
		local age = now - (entry.time or 0)
		local valid = age >= 0 and age <= (entry.window or maxAge)
		if valid and extraInvalidFn and extraInvalidFn(entry) then
			valid = false
		end
		if valid then
			if write ~= read then list[write] = entry end
			write = write + 1
		end
	end
	for i = write, #list do
		list[i] = nil
	end
end

local function pruneExpiredAttribution(now)
	for guid, entry in pairs(pendingCastMeta) do
		local age = now - (entry.time or 0)
		if age < 0 or age > CAST_META_TTL then
			pendingCastMeta[guid] = nil
		end
	end
	for guid, entry in pairs(pendingDamageMeta) do
		local age = now - (entry.time or 0)
		if age < 0 or age > CAST_META_TTL then
			pendingDamageMeta[guid] = nil
		end
	end
	pruneTimedList(recentHealRecipients, now, HEAL_WINDOW.HOT)
	pruneTimedList(pendingDamageCasts, now, GROUND_AOE_WINDOW, function(entry)
		return (entry.hitsLeft or 0) <= 0
	end)
end

local function recordHealRecipient(spellID, meta, castUnit, now)
	local isPetCast = (spellID == 136 or castUnit == "pet")
	local isHot = HOT_HEAL_SPELLS[spellID] == true
	-- Only ongoing HoTs/petMend linger past the initial direct heal window; a direct single-target
	-- heal must not leave its target open to attribute another healer's direct casts seconds later.
	if not isHot and not isPetCast then return end
	if not meta and not isPetCast then return end
	local plate = meta and meta.plate or nil
	local name = meta and meta.name or nil
	local isPlayer = meta and meta.isPlayer or false
	local isPet = (meta and meta.isPet) or isPetCast
	if not plate and not name and not isPlayer and not isPet then return end

	for i = 1, #recentHealRecipients do
		local entry = recentHealRecipients[i]
		if (plate and entry.plate == plate)
			or (isPlayer and entry.isPlayer)
			or (isPet and entry.isPet)
			or (name and entry.name and namesMatch(entry.name, name))
		then
			entry.spellID = spellID
			entry.time = now
			entry.plate = plate or entry.plate
			entry.name = name or entry.name
			entry.isHot = entry.isHot or isHot
			return
		end
	end

	if #recentHealRecipients >= MAX_TRACKED_HEAL_RECIPIENTS then
		table.remove(recentHealRecipients, 1)
	end
	recentHealRecipients[#recentHealRecipients + 1] = {
		plate = plate,
		name = name,
		isPlayer = isPlayer,
		isPet = isPet,
		isHot = isHot,
		spellID = spellID,
		time = now,
	}
end

local function takeCastMeta(pendingMap, lastSent, castGUID, spellID, now)
	local meta = castGUID and pendingMap[castGUID] or nil
	if castGUID then pendingMap[castGUID] = nil end
	if not meta and lastSent then
		local age = now - (lastSent.time or 0)
		if lastSent.spellID == spellID and age >= 0 and age <= CAST_META_TTL then
			meta = lastSent.meta
		end
	end
	return meta
end

local function recordDamageCast(spellID, meta, castUnit, now)
	local isAoe = (meta and meta.isAoe) or AOE_DAMAGE_SPELLS[spellID] or false
	local isAuto = AUTO_REPEAT_SPELLS[spellID] == true
	local window = DAMAGE_CAST_WINDOW
	local hitsLeft = 1
	if GROUND_AOE_DAMAGE_SPELLS[spellID] then
		isAoe = true
		window = GROUND_AOE_WINDOW
		hitsLeft = 40
	elseif isAoe then
		window = AOE_CAST_WINDOW
		hitsLeft = 24
	elseif isAuto then
		window = 1.5
		hitsLeft = 1
	end

	if #pendingDamageCasts >= MAX_PENDING_DAMAGE_CASTS then
		table.remove(pendingDamageCasts, 1)
	end
	pendingDamageCasts[#pendingDamageCasts + 1] = {
		spellID = spellID,
		time = now,
		window = window,
		hitsLeft = hitsLeft,
		isAoe = isAoe,
		isAutoAttack = isAuto,
		plate = meta and meta.plate or nil,
		isTarget = (meta and meta.isTarget) or false,
		isPet = (castUnit == "pet") or (meta and meta.isPetTarget or false),
		name = meta and meta.name or nil,
	}
end

function NameplateSCT:ForgetUnitAttribution(unitID)
	if not unitID or isSecretValue(unitID) then return end
	local plate = getNamePlateForUnit(unitID)
	local isTargetToken = (unitID == "target")

	local function invalidateMeta(meta)
		if not meta then return end
		if plate and meta.plate == plate then
			meta.plate = nil
		end
		if isTargetToken and meta.isTarget then
			meta.isTarget = false
		end
	end

	for _, meta in pairs(pendingCastMeta) do invalidateMeta(meta) end
	for _, meta in pairs(pendingDamageMeta) do invalidateMeta(meta) end
	if lastSentCast then invalidateMeta(lastSentCast.meta) end
	if lastSentDamageCast then invalidateMeta(lastSentDamageCast.meta) end
	invalidateMeta(lastHealCastMeta)

	for i = #pendingDamageCasts, 1, -1 do
		local entry = pendingDamageCasts[i]
		if (plate and entry.plate == plate) or (isTargetToken and entry.isTarget) then
			if not entry.isAoe then
				table.remove(pendingDamageCasts, i)
			else
				if plate and entry.plate == plate then entry.plate = nil end
				if isTargetToken then entry.isTarget = false end
			end
		end
	end

	if plate then
		for i = 1, #recentHealRecipients do
			if recentHealRecipients[i].plate == plate then
				recentHealRecipients[i].plate = nil
			end
		end
	end
end

function NameplateSCT:PLAYER_ENTER_COMBAT()
	autoAttackMelee = true
end

function NameplateSCT:PLAYER_LEAVE_COMBAT()
	autoAttackMelee = false
end

-- C_SwingTimer.PlayerSwing: the client reports YOUR own auto attack leaving, with the swing
-- duration and which hand/type swung. It is the only plain, per-swing signal the client exposes,
-- and it is what separates your white hit from another player's on the same mob.
---@param event string
---@param swingDuration number
---@param swingType number
function NameplateSCT:PLAYER_SWING(event, swingDuration, swingType)
	if event ~= "PLAYER_SWING" then return end
	if isSecretValue(swingDuration) or isSecretValue(swingType) then return end
	lastPlayerSwingAt = GetTime()
	-- The same moment anchors the on-hit procs that this swing may carry. Only this stamp counts:
	-- the client's swing timer is the one signal that says the swing was YOURS, so a proc is never
	-- admitted on the inferred beat alone.
	swingCarry.playerSwingAt = lastPlayerSwingAt
	-- Which attack produced the stamp. Enum.PlayerSwingType: MainHand 0, OffHand 1, Ranged 2.
	swingCarry.swingType = swingType
	swingCarry.seenSwing = true
	swingCarry.procHits = 0
	local d = self.diagnostics
	if d then d.swings = d.swings + 1 end
end

--- The latency experiment, switchable in game so the stamp -> damage delay can be tested instead
--- of argued about. "tight" narrows both swing windows to 0.05 s: if the damage follows the stamp,
--- drawing stops; if the damage rides the stamp, it keeps drawing. "normal" puts the shipping
--- window back. Called with no argument it only reports the current window.
---@param kind string?
---@return number window
function NameplateSCT:SetSwingProbe(kind)
	if kind == "tight" then
		SWING_WINDOW.PLAYER, SWING_WINDOW.PROC = 0.05, 0.05
	elseif kind == "normal" then
		-- Shipping windows; unchanged by anything else in the addon.
		SWING_WINDOW.PLAYER, SWING_WINDOW.PROC = 0.10, 0.10
	end
	return SWING_WINDOW.PLAYER
end

function NameplateSCT:START_AUTOREPEAT_SPELL()
	autoAttackRanged = true
end

function NameplateSCT:STOP_AUTOREPEAT_SPELL()
	autoAttackRanged = false
end

function NameplateSCT:PLAYER_TARGET_CHANGED()
	self:ForgetUnitAttribution("target")
end

function NameplateSCT:PLAYER_REGEN_ENABLED()
	autoAttackMelee = false
	autoAttackRanged = false
end

function NameplateSCT:PLAYER_DEAD()
	clearAttributionState()
end

function NameplateSCT:UNIT_SPELLCAST_FAILED(event, unit, castGUID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if castGUID then
		pendingCastMeta[castGUID] = nil
		pendingDamageMeta[castGUID] = nil
	end
end

function NameplateSCT:UNIT_SPELLCAST_SENT(event, unit, targetName, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if not spellID or isSecretValue(spellID) then return end
	local now = GetTime()
	pruneExpiredAttribution(now)

	local profile = self.db and self.db.profile
	local isStrict = (not profile) or (profile.attributionMode ~= "balanced" and profile.attributionMode ~= "all")

	if isHealCapableSpell(spellID) then
		local meta = captureCastMeta(targetName, true)
		if castGUID then pendingCastMeta[castGUID] = meta end
		lastSentCast = { spellID = spellID, time = now, meta = meta }
	end
	if isDamageCapableSpell(spellID) then
		local meta = captureCastMeta(targetName, false)
		-- Only the post-guard plain name may be inspected. A secret raw target stays
		-- unrecorded and is treated as unknown by the helper, not compared as a string.
		meta.isAoe = isAoeDamageSpell(spellID, meta.rawTargetName, isStrict)
		if unit == "pet" then meta.isPetTarget = true end
		if castGUID then pendingDamageMeta[castGUID] = meta end
		lastSentDamageCast = { spellID = spellID, time = now, meta = meta }
	end
end

function NameplateSCT:UNIT_SPELLCAST_START(event, unit, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if not spellID or isSecretValue(spellID) then return end
	if isHealCapableSpell(spellID) and castGUID and not pendingCastMeta[castGUID] then
		pendingCastMeta[castGUID] = captureCastMeta(nil, true)
	end
	if isDamageCapableSpell(spellID) and castGUID and not pendingDamageMeta[castGUID] then
		local meta = captureCastMeta(nil, false)
		meta.isAoe = AOE_DAMAGE_SPELLS[spellID] == true or GROUND_AOE_DAMAGE_SPELLS[spellID] == true
		pendingDamageMeta[castGUID] = meta
	end
end

function NameplateSCT:UNIT_SPELLCAST_CHANNEL_START(event, unit, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if not spellID or isSecretValue(spellID) then return end
	local now = GetTime()
	pruneExpiredAttribution(now)

	local profile = self.db and self.db.profile
	local isStrict = (not profile) or (profile.attributionMode ~= "balanced" and profile.attributionMode ~= "all")

	if isHealCapableSpell(spellID) then
		local meta = takeCastMeta(pendingCastMeta, lastSentCast, castGUID, spellID, now) or captureCastMeta(nil, true)
		local isAoeHeal = AOE_HEAL_SPELLS[spellID] == true or (not isStrict and not metaHasPinnedTarget(meta))
		activeHealChannel = { spellID = spellID, castGUID = castGUID, startedAt = now, isAoe = isAoeHeal, meta = meta }
		lastHealCastTime, lastHealSpellID = now, spellID
		lastHealPetOnly = (spellID == 136 or unit == "pet")
		lastHealSelfOnly = SELF_ONLY_HEAL_SPELLS[spellID]
		lastHealAoe = isAoeHeal
		lastHealHitsLeft = isAoeHeal and nil or 1
		lastHealCastMeta = meta
		recordHealRecipient(spellID, meta, unit, now)
	end
	if isDamageCapableSpell(spellID) then
		local meta = takeCastMeta(pendingDamageMeta, lastSentDamageCast, castGUID, spellID, now)
			or captureCastMeta(nil, false)
		local isAoe = (meta and meta.isAoe)
			or AOE_DAMAGE_SPELLS[spellID] == true
			or GROUND_AOE_DAMAGE_SPELLS[spellID] == true
			or (not isStrict and not metaHasPinnedTarget(meta))
		activeDamageChannel = {
			spellID = spellID,
			castGUID = castGUID,
			startedAt = now,
			isAoe = isAoe,
			meta = meta,
		}
		recordDamageCast(spellID, meta, unit, now)
	end
end

function NameplateSCT:UNIT_SPELLCAST_CHANNEL_STOP(event, unit, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if activeHealChannel and (not castGUID or activeHealChannel.castGUID == castGUID or activeHealChannel.spellID == spellID) then
		activeHealChannel = nil
	end
	if activeDamageChannel and (not castGUID or activeDamageChannel.castGUID == castGUID or activeDamageChannel.spellID == spellID) then
		activeDamageChannel = nil
	end
end

function NameplateSCT:UNIT_SPELLCAST_SUCCEEDED(event, unit, castGUID, spellID)
	if not event then return end
	if unit ~= "player" and unit ~= "pet" then return end
	if not spellID or isSecretValue(spellID) then return end
	local now = GetTime()
	attributedSpell = { id = spellID, at = now }
	pruneExpiredAttribution(now)

	local profile = self.db and self.db.profile
	local isStrict = (not profile) or (profile.attributionMode ~= "balanced" and profile.attributionMode ~= "all")

	if isHealCapableSpell(spellID) then
		local meta = takeCastMeta(pendingCastMeta, lastSentCast, castGUID, spellID, now)
		local isAoeHeal = AOE_HEAL_SPELLS[spellID] == true
			or (not isStrict and meta ~= nil and meta.rawTargetName == nil and not metaHasPinnedTarget(meta))
		lastHealCastTime, lastHealSpellID = now, spellID
		lastHealPetOnly = (spellID == 136 or unit == "pet")
		lastHealSelfOnly = SELF_ONLY_HEAL_SPELLS[spellID]
		lastHealAoe = isAoeHeal
		lastHealHitsLeft = isAoeHeal and nil or 1
		lastHealCastMeta = meta
		recordHealRecipient(spellID, meta, unit, now)
	end
	if isDamageCapableSpell(spellID) then
		local meta = takeCastMeta(pendingDamageMeta, lastSentDamageCast, castGUID, spellID, now)
		recordDamageCast(spellID, meta, unit, now)
	end
end

---@param unit string
---@param plate any
---@param isPlayer boolean?
---@param onTarget boolean?
---@param mode string?
---@return boolean, any
local function isYourRecentHeal(unit, plate, isPlayer, onTarget, mode)
	local isPlayerUnit = isPlayer == true
	local isTargetUnit = onTarget == true
	if not isPlayerUnit and safeUnitCanAttack(unit) then
		return false, nil
	end
	if mode == "all" then
		return true, nil
	end

	local isStrict = (mode ~= "balanced")
	local now = GetTime()
	local unitName = (not isPlayerUnit) and safeUnitName(unit) or nil
	local isPetUnit = (unit == "pet") or select(1, safeUnitIsUnit(unit, "pet")) or false

	if activeHealChannel then
		local age = now - activeHealChannel.startedAt
		if age >= 0 and age <= HEAL_WINDOW.CHANNEL then
			if (not isStrict and activeHealChannel.isAoe)
				or (activeHealChannel.meta and unitMatchesMeta(unit, plate, isPlayerUnit, isPetUnit, unitName, isTargetUnit, activeHealChannel.meta, isStrict))
				or (not isStrict and not metaHasPinnedTarget(activeHealChannel.meta))
			then
				return true, activeHealChannel.spellID
			end
		else
			activeHealChannel = nil
		end
	end

	if lastHealCastTime then
		local age = now - lastHealCastTime
		local castWindow = isStrict and HEAL_WINDOW.STRICT_CAST or HEAL_WINDOW.CAST
		if age >= 0 and age <= castWindow and (lastHealHitsLeft == nil or lastHealHitsLeft > 0) then
			local matched
			if lastHealPetOnly then
				-- A pet cast still needs an explicit cast-target pin in strict mode: the
				-- victim being your pet does not identify who healed it.
				matched = (not isStrict and isPetUnit)
					or (isStrict and lastHealCastMeta ~= nil
						and unitMatchesMeta(unit, plate, isPlayerUnit, isPetUnit, unitName, isTargetUnit, lastHealCastMeta, true))
			elseif lastHealSelfOnly == "self" then
				matched = isPlayerUnit
			elseif lastHealSelfOnly == "self_or_pet" then
				matched = isPlayerUnit or isPetUnit
			elseif lastHealAoe then
				matched = not isStrict
			elseif lastHealCastMeta and (isStrict or metaHasPinnedTarget(lastHealCastMeta)) then
				matched = unitMatchesMeta(unit, plate, isPlayerUnit, isPetUnit, unitName, isTargetUnit, lastHealCastMeta,
					isStrict)
			else
				-- No explicit cast-target pin (e.g. secret targetName). Strict fails closed
				-- rather than spending a charge on an unidentified ally; balanced still
				-- spends one charge so at most one nearby ally is admitted per cast.
				matched = not isStrict
			end
			if matched then
				if lastHealHitsLeft ~= nil then
					lastHealHitsLeft = lastHealHitsLeft - 1
				end
				return true, lastHealSpellID
			end
		end
	end

	for i = #recentHealRecipients, 1, -1 do
		local entry = recentHealRecipients[i]
		local age = now - (entry.time or 0)
		if age >= 0 and age <= HEAL_WINDOW.HOT then
			if (entry.isPlayer and isPlayerUnit)
				or (entry.plate and plate and entry.plate == plate)
				or (entry.isPet and isPetUnit)
				or (entry.name and unitName and namesMatch(entry.name, unitName))
			then
				-- The tail exists for your HoT's ticks, but a direct heal from another healer on the
				-- same recipient looks identical. Strict admits one number per HoT tick interval;
				-- anything faster is somebody else's heal spam on a shared target.
				if isStrict and (now - (entry.lastDrawAt or 0)) < HEAL_WINDOW.HOT_GAP then
					return false, nil
				end
				entry.lastDrawAt = now
				return true, entry.spellID
			end
		end
	end

	return false, nil
end

---@param unit string
---@param action string
---@param flagText string?
---@param schoolMask any
---@param plate any
---@param onTarget boolean?
---@param isMiss boolean?
---@param profile table
---@return boolean isYours, boolean isAutoAttack, any spellID, string?
local function isYourDamageOrMiss(unit, action, flagText, schoolMask, plate, onTarget, isMiss, profile)
	local isTargetUnit = onTarget == true
	local mode = profile and profile.attributionMode or "strict"
	if safeUnitIsFriend(unit) then
		return false, false, nil
	end
	local canAttack, canAttackKnown = safeUnitAttackable(unit)
	if canAttackKnown and not canAttack then
		return false, false, nil
	end

	local now = GetTime()
	local unitName = safeUnitName(unit)
	-- The plate frame is what both the damage and the miss paths key a hit on; screen mode has
	-- no plate, so the unit token stands in for it.
	local hitKey = plate or unit
	local allowDots = (not profile) or (profile.attributePlayerDots ~= false)
	local allowAoe = (not profile) or (profile.attributeAoeCasts ~= false)
	local allowPet = (not profile) or (profile.attributePetTargets ~= false)
	local isPetTarget = allowPet and safeUnitExists("pet") and (select(1, safeUnitIsUnit(unit, "pettarget")) == true)
	local isPhysical = (action == "SWING")
		or (not schoolMask)
		or isSecretValue(schoolMask)
		or (not canaccessvalue(schoolMask))
		or schoolMask == 0
		or schoolMask == SCHOOL_MASK_PHYSICAL

	if mode == "all" then
		local isAuto = (action == "SWING" or action == "RANGE")
			or (isTargetUnit and isAutoAttacking() and isPhysical)
		return true, isAuto, nil
	end

	local isStrict = (mode ~= "balanced")

	-- Priority 1: Targeted offensive ability casts matching this unit (prefer non-auto casts first).
	if action ~= "SWING" then
		for i = #pendingDamageCasts, 1, -1 do
			local entry = pendingDamageCasts[i]
			local age = now - (entry.time or 0)
			if not entry.isAoe and not entry.isAutoAttack and (entry.hitsLeft or 0) > 0
				and (not entry.isPet or allowPet)
				and age >= 0 and age <= (entry.window or DAMAGE_CAST_WINDOW)
				and unitMatchesMeta(unit, plate, false, isPetTarget, unitName, isTargetUnit, entry)
			then
				entry.hitsLeft = entry.hitsLeft - 1
				if NEXT_SWING_ABILITIES[entry.spellID] then
					-- This ability rode a swing and consumed it. Remember where it landed so the
					-- client's separate report of that swing is not drawn as white damage.
					swingCarry.landedAt[hitKey] = now
				end
				return true, false, entry.spellID
			end
		end
	end

	-- Priority 1b: Explicit auto-repeat casts (Auto Shot 75 / Shoot wand 5019).
	for i = #pendingDamageCasts, 1, -1 do
		local entry = pendingDamageCasts[i]
		local age = now - (entry.time or 0)
		if entry.isAutoAttack and (entry.hitsLeft or 0) > 0
			and age >= 0 and age <= (entry.window or 1.5)
			and unitMatchesMeta(unit, plate, false, isPetTarget, unitName, isTargetUnit, entry)
		then
			entry.hitsLeft = entry.hitsLeft - 1
			return true, true, entry.spellID
		end
	end

	-- Priority 2: Active player DoT/debuff ("HARMFUL|PLAYER") like Flame Shock or Serpent Sting.
	-- Let physical hits on an actively melee-attacked target fall through so white swings stay white.
	-- In strict mode only the DoT's own periodic tick is admitted: a debuff on the victim proves
	-- the victim is dotted, not that this particular hit is yours.
	local hasDot = allowDots and hasPlayerAura(unit, "HARMFUL|PLAYER") or false
	if hasDot and (action == "PERIODIC"
			or (not isStrict and (not isPhysical or not isTargetUnit or not isAutoAttacking())))
	then
		return true, false, nil
	end

	-- Priority 3: Active damage channel or recent AoE/ground cast gated by engagement on off-targets.
	local engaged, engagedKnown = isUnitEngagedWithPlayer(unit)
	local offTargetAllowed
	if isStrict then
		-- Only a confirmed target or pet target can carry your AoE. Threat engagement and a
		-- debuff on the victim say nothing about who dealt this hit, and admitting them is how
		-- another player's damage reached your plates.
		offTargetAllowed = isTargetUnit or isPetTarget
	else
		offTargetAllowed = isTargetUnit or isPetTarget or (not engagedKnown) or engaged or hasDot
	end

	if allowAoe and activeDamageChannel then
		local age = now - activeDamageChannel.startedAt
		if age >= 0 and age <= DAMAGE_CHANNEL_MAX then
			if activeDamageChannel.isAoe then
				if offTargetAllowed then
					return true, false, activeDamageChannel.spellID
				end
			elseif activeDamageChannel.meta and unitMatchesMeta(unit, plate, false, isPetTarget, unitName, isTargetUnit, activeDamageChannel.meta) then
				return true, false, activeDamageChannel.spellID
			end
		else
			activeDamageChannel = nil
		end
	end

	if allowAoe then
		local defaultAoeWindow = isStrict and STRICT_AOE_CAST_WINDOW or AOE_CAST_WINDOW
		for i = #pendingDamageCasts, 1, -1 do
			local entry = pendingDamageCasts[i]
			local age = now - (entry.time or 0)
			local capWindow = GROUND_AOE_DAMAGE_SPELLS[entry.spellID] and GROUND_AOE_WINDOW or defaultAoeWindow
			local window = math.min(entry.window or defaultAoeWindow, capWindow)
			if entry.isAoe and (entry.hitsLeft or 0) > 0 and age >= 0 and age <= window then
				if offTargetAllowed then
					entry.hitsLeft = entry.hitsLeft - 1
					return true, false, entry.spellID
				end
			end
		end
	end

	-- Priority 4: Active melee auto-attack or ranged auto-shot on your current target.
	-- Your own combat state is not proof that THIS swing was yours, so strict mode admits at most
	-- one white number per weapon swing interval, timed off your own attack speed: a second
	-- player's swing in the same interval cannot draw on top of yours.
	if isTargetUnit and isAutoAttacking() then
		if isPhysical or action == "SWING" or action == "RANGE" then
			-- An on-next-swing ability (Heroic Strike, Raptor Strike, Cleave, Maul, Mongoose Bite)
			-- rides one of your swings and consumes it. The client still reports that swing on its
			-- own, and that report is the converted swing: it has no damage of its own, and the
			-- ability's number arrives on its spell hit instead. Drawing it would put a 0 (or the
			-- same hit twice) on the plate, and spending the swing token on it would also take the
			-- window away from the procs that swing carries.
			if action ~= "RANGE" and not isMiss then
				local landed = swingCarry.landedAt[hitKey]
				local converted = landed and (now - landed) >= 0
					and (now - landed) <= SWING_WINDOW.NEXT_SWING_LANDED
				if not converted then
					for i = #pendingDamageCasts, 1, -1 do
						local entry = pendingDamageCasts[i]
						local age = now - (entry.time or 0)
						-- Only a charge that has not landed yet can be riding this swing; once it
						-- has landed, the timestamp above covers the swing it consumed and the
						-- next white swing is a real one again.
						if NEXT_SWING_ABILITIES[entry.spellID] and (entry.hitsLeft or 0) > 0
							and age >= 0 and age <= SWING_WINDOW.NEXT_SWING_PENDING
							and unitMatchesMeta(unit, plate, false, isPetTarget, unitName, isTargetUnit, entry)
						then
							converted = true
							break
						end
					end
				end
				if converted then
					return false, false, nil, "swing converted by an ability"
				end
			end
			-- A stamp only authorises the kind of attack that produced it: a Ranged stamp (Auto
			-- Shot, wand) must not consume a melee hit, and a melee stamp must not consume a
			-- ranged shot. A mismatched hit leaves the stamp pending for its real owner.
			local rangedHit = (action == "RANGE")
			local stampKind = swingCarry.swingType
			local kindMatches = (stampKind == nil) or ((stampKind == 2) == rangedHit)
			local swingReady
			if (not isStrict) or (flagText == "GLANCING") then
				swingReady = true
			elseif lastPlayerSwingAt > 0 and (now - lastPlayerSwingAt) <= SWING_WINDOW.PLAYER
				and kindMatches then
				-- The client's own swing timer just reported that YOUR auto attack left. This hit
				-- is the one that belongs to it, so it is consumed: a second physical hit in the
				-- same window is somebody else's swing on the same target.
				lastPlayerSwingAt = 0
				swingReady = true
			elseif swingCarry.seenSwing then
				-- This client reports its own swings, and none is pending: this hit cannot be
				-- attached to a swing of yours, so it is refused. It is not matched to an inferred
				-- beat — that is how another player's swing on the same mob used to get in.
				swingReady = false
			elseif lastAutoFallbackAt == 0 then
				swingReady = true
			else
				-- Each UNIT_COMBAT hit is one swing, and your own swings are periodic, so the
				-- next one is expected one weapon period after the last accepted swing. A hit
				-- that arrives off that beat is somebody else's swing on the same target and is
				-- refused individually; a much longer gap re-anchors the beat (target swap,
				-- range, stun, disarmed) instead of silently accepting everything after it.
				local period = strictSwingGap()
				local since = now - lastAutoFallbackAt
				swingReady = (since >= (period - SWING_WINDOW.EARLY) and since <= (period + SWING_WINDOW.LATE))
					or (since >= (period * 2.5))
			end
			if swingReady then
				lastAutoFallbackAt = now
				local lag = now - swingCarry.playerSwingAt
				if swingCarry.playerSwingAt > 0 and lag >= 0 and lag <= 1.0 then
					local d = NameplateSCT.diagnostics
					if d then
						d.swingLagSum = d.swingLagSum + lag
						d.swingLagCount = d.swingLagCount + 1
						local bucket = math.floor(lag / 0.02) + 1
						if bucket > 10 then
							d.swingLagOverflow = d.swingLagOverflow + 1
						else
							d.swingLagBuckets[bucket] = (d.swingLagBuckets[bucket] or 0) + 1
						end
					end
				end
				if action ~= "RANGE" then
					-- This swing resolved just now, so its on-hit procs may follow.
					swingCarry.procHits = 0
				end
				local autoSpell = (autoAttackMelee or safeIsCurrentSpell(AUTO_ATTACK_SPELL_ID))
					and AUTO_ATTACK_SPELL_ID or AUTO_SHOT_SPELL_ID
				return true, true, autoSpell
			end
		end
	end

	-- Priority 4b: on-hit procs from your own weapon. Windfury extra attacks, paladin seal damage
	-- and weapon enchant procs are spell hits with no cast behind them; the only reason they exist
	-- is that your swing just landed, so they are admitted inside that swing's window and nowhere
	-- else. A plain physical swing is deliberately NOT admitted here: inside this window it cannot
	-- be told apart from another player's white hit, which strict mode exists to refuse.
	if isTargetUnit and isAutoAttacking() and not isMiss then
		-- The only admissible moment is the one the client itself reported for YOUR swing
		-- (C_SwingTimer PLAYER_SWING). The attack-speed beat is an inference and never opens this
		-- window: a hit admitted here has to be vouched for by the client, not by a guess.
		local since = now - swingCarry.playerSwingAt
		local isProcAction = (action ~= "PERIODIC") and (action ~= "RANGE") and (action ~= "SWING")
		if isProcAction and (action == "SPELL" or not isPhysical)
			and swingCarry.playerSwingAt > 0 and since >= 0 and since <= SWING_WINDOW.PROC
			and swingCarry.procHits < SWING_WINDOW.MAX_PROC_HITS
		then
			swingCarry.procHits = swingCarry.procHits + 1
			local d = NameplateSCT.diagnostics
			if d then d.procs = d.procs + 1 end
			-- Not an auto attack: a proc is its own hit and takes the ability animation and the
			-- school colour of the damage it dealt.
			return true, false, nil
		end
	end

	-- Priority 5: Your pet attacking its current target. Same rule as your own swings: the
	-- victim being your pet's target does not prove the attacker was your pet, so strict mode
	-- admits at most one per pet swing interval.
	if isPetTarget and (isPhysical or isMiss) then
		local petReady = (not isStrict) or (lastPetFallbackAt == 0)
		if not petReady then
			-- The pet has no swing timer event of its own, so the honest interval is its attack
			-- speed from the client: a fast pet is not throttled and a slow one cannot be flooded
			-- by somebody else's hits on its target. STRICT_PET_SWING_GAP is the floor.
			local petGap = STRICT_PET_SWING_GAP
			local speedFn = _G.UnitAttackSpeed
			if type(speedFn) == "function" then
				local ok, petSpeed = pcall(speedFn, "pet")
				if canaccessvalue(petSpeed) then
					if ok and not isSecretValue(petSpeed)
						and type(petSpeed) == "number" and petSpeed > 0.2
					then
						petGap = math.max(STRICT_PET_SWING_GAP, math.min(2.2, petSpeed * 0.9))
					end
				end
			end
			petReady = (now - lastPetFallbackAt) >= petGap
		end
		if petReady then
			lastPetFallbackAt = now
			return true, false, nil
		end
	end

	if hasDot and isMiss then
		return true, false, nil
	end

	return false, false, nil
end

local function recentAttributedSpell()
	if not attributedSpell.id or not attributedSpell.at then
		return nil
	end
	local age = GetTime() - attributedSpell.at
	if age < 0 or age > ATTRIBUTION_WINDOW then
		return nil
	end
	return attributedSpell.id
end

-- Which switch governs a UNIT_COMBAT hit, per action. The client reports one action per kind
-- of hit, so the same table also tells the animation pair apart.
local DAMAGE_CATEGORY = {
	SWING = "showMeleeDamage",
	WOUND = "showMeleeDamage",
	SPELL = "showSpellDamage",
	DAMAGE = "showSpellDamage",
	RANGE = "showRangedDamage",
	PERIODIC = "showPeriodicDamage",
}

--- Draw one heal on the unit that received it. Shared by both combat paths: the text, size,
--- colour and animation of a heal do not depend on where the event came from.
---@param unit string?
---@param amount any secret value on the restricted clients, never formatted there
---@param crit boolean
---@param spellId any
---@param guid string?
---@param spellName string? plain only; resolves the icon when the cast carried no spell id
---@return boolean?
function NameplateSCT:DrawHeal(unit, amount, crit, spellId, guid, spellName)
	local profile = self.db.profile
	if not profile.showHealing then return countDrop("healing is off") end

	local text
	local isSecretAmount = isSecretValue(amount)
	if isSecretAmount then
		-- The client hands the amount over as a secret value: it goes to SetText by identity,
		-- so not even a leading "+" may be added to it.
		text = amount
	elseif type(amount) == "number" then
		text = "+" .. self:truncateText(amount)
	else
		text = tostring(amount)
	end

	local animation = crit and profile.animations.healCrit or profile.animations.heal
	if animation == "disabled" then return countDrop("heal animation is disabled") end

	local size = profile.formatting.size
	if crit and profile.sizing.crits then
		size = size * profile.sizing.critsScale
	end
	if not size or size < 5 then size = 5 end

	local red, green, blue = self:GetHealColor(crit)
	self:DisplayText(guid, text, size, animation, spellId, crit and true or false, spellName, unit, red, green, blue)
end

--- Combat-log heals: the destination GUID names the unit that was healed.
---@param guid string
---@param spellName string?
---@param amount any
---@param crit boolean
---@param spellId any
---@return boolean?
function NameplateSCT:HealEvent(guid, spellName, amount, crit, spellId)
	if not self.db.profile.showHealing then return countDrop("healing is off") end
	local onPlayer = (not isSecretValue(guid)) and (guid == playerGUID)
	local unit
	if onPlayer then
		unit = "player"
	elseif not isSecretValue(guid) then
		unit = guidToUnit[guid]
	end
	if not unit then return countDrop("no nameplate for unit") end
	-- The name is only the icon fallback for casts that carried no spell id. A secret name must
	-- never reach GetSpellTexture, so it is dropped here; the amount, which is allowed to stay
	-- secret, still draws.
	local plainSpellName
	if spellName and not isSecretValue(spellName) then plainSpellName = spellName end
	return self:DrawHeal(unit, amount, crit and true or false, spellId, onPlayer and nil or guid, plainSpellName)
end

function NameplateSCT:UNIT_COMBAT(event, unit, action, flagText, amount, schoolMask)
	if event ~= "UNIT_COMBAT" then return end
	local d = self.diagnostics
	if d then
		d.events = d.events + 1; d.lastEvent = GetTime()
	end
	if not unit or not action then return end
	if isSecretValue(unit) or isSecretValue(action) then return end
	if d then d.actions[action] = (d.actions[action] or 0) + 1 end
	-- A raid or group member's own hit, or the damage they take, must never be drawn: only
	-- your numbers are shown. The guard reads the unit token, compares it with the player
	-- through UnitIsUnit's precondition, and caches the plain answer.
	if isOtherGroupMember(unit) then return countDrop("another group member") end
	local profile = self.db.profile
	if not profile.enabled then return countDrop("addon disabled") end

	local isHeal = (action == "HEAL")
	if action == "ENERGIZE" then return countDrop("resource gains are not drawn") end
	local isMiss = MISS_ACTIONS[action] == true
	if not isHeal and not isMiss and not HIT_ACTIONS[action] then return countDrop("unknown action") end
	if isHeal and not profile.showHealing then return countDrop("healing is off") end
	if isMiss and not profile.showMisses then return countDrop("misses off") end

	local category = (not isHeal and not isMiss) and DAMAGE_CATEGORY[action] or nil
	if category and not self:IsHitCategoryEnabled(category) then return countDrop("that kind of damage is off") end

	-- The client says whether the hit was a crit. Forever does not expose a combat log, but
	-- UNIT_COMBAT carries the same flags Blizzard's own combat feedback reads.
	local crit = (flagText == "CRITICAL" or flagText == "CRUSHING")

	-- Resolve the anchor first: nameplate mode needs a plate, screen mode does not.
	local isPlayer = (unit == "player")
	local derivedToken = isTargetOfTargetToken(unit)
	if not isPlayer then
		-- Damage you take can arrive under an alias that points at you: while a mob is
		-- hitting you, your target's target is you. Promote it to the player token ONLY when
		-- confirmed to be the player; otherwise drop derived *target aliases (targettarget,
		-- focustarget, party1target, ...) instead of assuming who they name.
		local isSelf, answered = safeUnitIsUnit(unit, "player")
		if answered and isSelf then
			isPlayer = true
			unit = "player"
		elseif derivedToken then
			return countDrop("target-of-target is not you")
		end
	end
	-- "Damage you take" gates damage; a heal on you is its own category.
	if isPlayer and not isHeal and not profile.personal then return countDrop("damage you take is off") end

	local screenMode = self:IsScreenMode()
	local plate = (not isPlayer) and getNamePlateForUnit(unit) or nil
	if not isPlayer and not screenMode and not plate then
		return countDrop(isTargetOfTargetToken(unit) and "target-of-target has no plate" or "no nameplate for unit")
	end

	local isSecretAmount = isSecretValue(amount)
	if not isHeal and not isMiss and not isSecretAmount and type(amount) == "number" then
		-- A zero amount is not a hit. The client reports the swing an on-next-swing ability
		-- consumed as damage with no number of its own, and Blizzard's own floating text drops
		-- those too (`CombatText.lua`: `if data == 0 then return end`). A secret amount cannot be
		-- tested — that is the point of a secret value — so there the converted swing is caught
		-- by its attribution instead.
		if amount == 0 then
			return countDrop("zero damage")
		end
		local floor = math.max(profile.sizing.hideSmallHitsThreshold or 0, profile.minDamage or 0)
		if floor > amount then
			return countDrop("under the damage threshold")
		end
	end

	-- Target state is best effort: when UnitIsUnit cannot answer we allow the check rather than
	-- hiding every number.
	local onTarget, targetKnown = false, false
	if not isPlayer then
		onTarget, targetKnown = safeUnitIsUnit(unit, "target")
	end

	-- displayOffTargetText is honoured on both paths: an off-target unit known not to be
	-- the target is dropped when the setting is off. An answer the client refused keeps the
	-- number, because hiding everything would be worse than an extra number.
	if not isPlayer and targetKnown and not onTarget and not profile.displayOffTargetText then
		return countDrop("off-target text is off")
	end

	-- Collapse the per-alias repeat of a hit already accepted for this plate. One hit is reported
	-- once per unit token that names the same mob, so the repeat always arrives from a different
	-- token; a second hit inside the window (the two extra attacks of one Windfury proc, say)
	-- arrives from the token that was just accepted. Checked before attribution so an alias does
	-- not consume cast charges, and updated only after attribution passes so a dropped
	-- third-party hit cannot block your own hit right after.
	local key = plate or (screenMode and ("screen-" .. tostring(unit)) or "player")
	local now = GetTime()
	local last = modernLastHit[key]
	if last and last.action == action and last.unit ~= unit
		and (now - last.time) <= MODERN_DUPLICATE_WINDOW
	then
		last.time = now
		if d then d.duplicates = d.duplicates + 1 end
		return
	end

	local matchedHealSpellId
	local matchedDamageSpellId
	local isAutoAttack = false
	if isHeal then
		local okHeal
		okHeal, matchedHealSpellId = isYourRecentHeal(unit, plate, isPlayer, onTarget, profile.attributionMode)
		if not okHeal then
			return countDrop("not your heal")
		end
	elseif not isPlayer then
		local okDamage, dropReason
		okDamage, isAutoAttack, matchedDamageSpellId, dropReason =
			isYourDamageOrMiss(unit, action, flagText, schoolMask, plate, onTarget, isMiss, profile)
		if not okDamage then
			return countDrop(dropReason or "not your damage")
		end
	end

	modernLastHit[key] = { action = action, time = now, unit = unit }

	if isHeal then
		return self:DrawHeal(unit, amount, crit, matchedHealSpellId or recentAttributedSpell())
	end

	if isMiss then
		local animation = isPlayer and profile.animationsPersonal.miss or profile.animations.miss
		if animation == "disabled" then return countDrop("miss animation is disabled") end

		local color
		if isPlayer then
			color = profile.useMissColorPersonal and profile.missColorPersonal
		else
			color = profile.useMissColor and profile.missColor
		end
		color = color or (isPlayer and defaults.profile.missColorPersonal or defaults.profile.missColor)

		local size = profile.formatting.size
		if (not isPlayer) and targetKnown and not onTarget and profile.useOffTargetAppearance then
			size = profile.offTargetFormatting.size
		end
		if (not isPlayer) and profile.sizing.miss then
			size = size * profile.sizing.missScale
		end
		if size < 5 then size = 5 end

		if d then d.misses = d.misses + 1 end
		local red, green, blue = hexToRGB(color)
		self:DisplayText(nil, MISS_EVENT_STRINGS[action] or L["Missed"], size, animation,
			matchedDamageSpellId or recentAttributedSpell(), true, nil, unit, red, green, blue)
		return
	end

	-- A hit. Threshold filtering and the small-hit modifiers are numeric comparisons that a
	-- secret amount cannot survive, so with a secret amount the raw value goes straight to
	-- the FontString and the numeric modifiers are skipped.
	if isSecretAmount and d then d.secret = d.secret + 1 end

	local autoattack = (not isPlayer) and isAutoAttack
	local animation
	if isPlayer then
		animation = (crit and profile.animationsPersonal.crit) or profile.animationsPersonal.normal
	elseif autoattack then
		animation = (crit and profile.animations.autoattackcrit) or profile.animations.autoattack
	else
		animation = (crit and profile.animations.crit) or profile.animations.ability
	end
	if animation == "disabled" then return countDrop("animation is disabled") end

	local size = profile.formatting.size
	if (not isPlayer) and targetKnown and not onTarget and profile.useOffTargetAppearance then
		size = profile.offTargetFormatting.size
	end
	if crit and not isPlayer and profile.sizing.crits and (not autoattack or profile.sizing.autoattackcritsizing) then
		size = size * profile.sizing.critsScale
	end
	if not size or size < 5 then size = 5 end

	local text
	if isSecretAmount then
		text = amount
	elseif type(amount) == "number" then
		text = self:truncateText(amount)
		if isPlayer then text = "-" .. text end
	else
		text = tostring(amount)
	end

	local colorSpellName = autoattack and "melee" or nil
	local red, green, blue = self:GetTextColor(isPlayer, schoolMask, colorSpellName, crit)
	self:DisplayText(nil, text, size, animation, matchedDamageSpellId or recentAttributedSpell(), crit, nil, unit, red,
		green, blue)
end

-------------
-- DISPLAY --
-------------

local function commaSeperate(number)
	-- https://stackoverflow.com/questions/10989788/lua-format-integer
	local _, _, minus, int, fraction = tostring(number):find('([-]?)(%d+)([.]?%d*)')
	if not int then
		return tostring(number)
	end
	int = int:reverse():gsub("(%d%d%d)", "%1,")
	return minus .. int:reverse():gsub("^,", "") .. fraction
end

function NameplateSCT:truncateText(amount)
	if isSecretValue(amount) then
		return amount
	end
	if type(amount) ~= "number" then
		return tostring(amount)
	end
	local text
	if self.db.profile.truncateMethod == 'NONE' then
		if (self.db.profile.commaSeperate) then
			text = commaSeperate(amount)
		else
			text = tostring(amount)
		end
	elseif self.db.profile.truncateMethod == 'WESTERN' then
		local unitLetter = ''
		if self.db.profile.truncateLetter then
			unitLetter = 'k'
		end

		if amount >= 1000000 and self.db.profile.truncateLetter then
			text = string.format("%.1fM", amount / 1000000)
		elseif amount >= 10000 then
			text = string.format("%.0f%s", amount / 1000, unitLetter)
		elseif amount >= 1000 then
			text = string.format("%.1f%s", amount / 1000, unitLetter)
		else
			text = tostring(amount)
		end
	elseif self.db.profile.truncateMethod == 'EASTASIA' then
		local unitLetter = ''
		if self.db.profile.truncateLetter then
			unitLetter = L["Truncate Letter East Asia"]
			if unitLetter == 'Truncate Letter East Asia' then
				-- miss locale, Use its pronunciation instead
				-- 'w' means 'wan', 1wan = 10000
				unitLetter = 'w'
			end
		end

		if amount >= 100000 then
			text = string.format("%.0f%s", amount / 10000, unitLetter)
		elseif amount >= 10000 then
			text = string.format("%.1f%s", amount / 10000, unitLetter)
		else
			text = tostring(amount)
		end
	else
		-- Never reach
		text = tostring(amount)
	end

	return text
end

local numDamageEvents = 0
local lastDamageEventTime
local runningAverageDamageEvents = 0
function NameplateSCT:DamageEvent(guid, spellName, amount, overkill, school, crit, spellId, absorbed, category, isPet)
	if isPet and not self:IsHitCategoryEnabled("showPetDamage") then return countDrop("pet damage is off") end
	if category and not self:IsHitCategoryEnabled(category) then return countDrop("that kind of damage is off") end
	local isSecretAmount = isSecretValue(amount)
	if isSecretAmount and NameplateSCT.diagnostics then
		NameplateSCT.diagnostics.secret = NameplateSCT.diagnostics.secret + 1
	end
	local isSecretAbsorbed = isSecretValue(absorbed)
	local isSecretCrit = isSecretValue(crit)

	amount = amount or 0
	absorbed = absorbed or 0
	-- A GUID can only be compared or used as a plate key when the client lets us read it; the
	-- combat log hands over plain strings, and the guard is what proves that to the analyzer.
	local plainGuid = not isSecretValue(guid)
	local onPlayer = plainGuid and guid == playerGUID

	-- Hide small hits: the relative threshold and the absolute minimum both apply
	if not isSecretAmount and not isSecretAbsorbed then
		-- A zero is not damage. An ability that converts your swing reports the swing with no
		-- number of its own, and Blizzard's own floating text drops those too; a fully absorbed
		-- hit keeps its whole value in `absorbed` and still draws.
		if amount == 0 and absorbed == 0 then
			return countDrop("zero damage")
		end
		local floor = math.max(self.db.profile.sizing.hideSmallHitsThreshold or 0, self.db.profile.minDamage or 0)
		if floor > (amount + absorbed) then
			return countDrop("under the damage threshold")
		end
	end

	local text, animation, pow, size
	local red, green, blue = 1, 1, 1
	local autoattack = spellName == "melee" or spellName == "pet"
	local critFlag = (not isSecretCrit) and (crit == true or crit == 1)

	-- select an animation
	if (autoattack and critFlag) then
		animation = not onPlayer and self.db.profile.animations.autoattackcrit or self.db.profile.animationsPersonal
			.crit
		pow = true
	elseif (autoattack) then
		animation = not onPlayer and self.db.profile.animations.autoattack or self.db.profile.animationsPersonal.normal
		pow = false
	elseif (critFlag) then
		animation = not onPlayer and self.db.profile.animations.crit or self.db.profile.animationsPersonal.crit
		pow = true
	elseif (not autoattack and not critFlag) then
		animation = not onPlayer and self.db.profile.animations.ability or self.db.profile.animationsPersonal.normal
		pow = false
	end

	-- skip if this damage event is disabled
	if (animation == "disabled") then
		return countDrop("animation is disabled")
	end

	local unit
	if plainGuid then
		unit = guidToUnit[guid]
	end
	local isTarget = safeUnitIsUnit(unit, "target")

	if (not isTarget and not self.db.profile.displayOffTargetText) then
		return countDrop("off-target text is off")
	end

	if (self.db.profile.useOffTargetAppearance and not isTarget and not onPlayer) then
		size = self.db.profile.offTargetFormatting.size
	else
		size = self.db.profile.formatting.size
	end

	if not NameplateSCT.db.profile.showIconOnly then
		if isSecretAmount then
			text = amount
		else
			-- truncate
			text = self:truncateText(amount)

			-- if damage was done to the player, negate the amount.
			if onPlayer then
				text = ("-%s"):format(text)
			end

			if NameplateSCT.db.profile.showAbsorbDamage and not isSecretAbsorbed and absorbed > 0 then
				local absorbedText = self:truncateText(absorbed)
				text = L["%s (A: %s)"]:format(text, absorbedText)
			end
		end
		-- Colour is applied to the FontString, not woven into the text.
		red, green, blue = self:GetTextColor(onPlayer, school, spellName, critFlag)
	end

	-- shrink small hits
	if not isSecretAmount and (self.db.profile.sizing.smallHits or self.db.profile.sizing.smallHitsHide) and not onPlayer then
		if (not lastDamageEventTime or (lastDamageEventTime + SMALL_HIT_EXPIRY_WINDOW < GetTime())) then
			numDamageEvents = 0
			runningAverageDamageEvents = 0
		end

		runningAverageDamageEvents = ((runningAverageDamageEvents * numDamageEvents) + amount) / (numDamageEvents + 1)
		numDamageEvents = numDamageEvents + 1
		lastDamageEventTime = GetTime()

		if ((not critFlag and amount < SMALL_HIT_MULTIPIER * runningAverageDamageEvents)
				or (critFlag and amount / 2 < SMALL_HIT_MULTIPIER * runningAverageDamageEvents)) then
			if self.db.profile.sizing.smallHitsHide then
				-- skip this damage event, it's too small
				return
			else
				size = size * self.db.profile.sizing.smallHitsScale
			end
		end
	end

	-- embiggen crit's size
	if (self.db.profile.sizing.crits and critFlag) and not onPlayer then
		if (autoattack and not self.db.profile.sizing.autoattackcritsizing) then
			-- don't embiggen autoattacks
			pow = false
		else
			size = size * self.db.profile.sizing.critsScale
		end
	end

	-- make sure that size is larger than 5
	if (size < 5) then
		size = 5
	end

	if NameplateSCT.db.profile.showIconOnly then
		self:DisplayIconWithoutText(guid, size, animation, spellId, pow, spellName)
	elseif (not isSecretAmount and type(overkill) == "number" and overkill > 0 and (self.db.profile.shouldDisplayOverkill or onPlayer)) then
		text = L["%s (O: %s)"]:format(text, self:truncateText(overkill))
		self:DisplayTextOverkill(guid, text, size, animation, spellId, pow, spellName, red, green, blue)
	else
		self:DisplayText(guid, text, size, animation, spellId, pow, spellName, nil, red, green, blue)
	end
end

function NameplateSCT:MissEvent(guid, spellName, missType, spellId)
	if not self.db.profile.showMisses then return end

	local text, animation, pow, size, color
	local plainGuid = not isSecretValue(guid)
	local unit
	if plainGuid then
		unit = guidToUnit[guid]
	end
	local isTarget = safeUnitIsUnit(unit, "target")
	local onPlayer = plainGuid and guid == playerGUID

	if not onPlayer then
		animation = self.db.profile.animations.miss
		color = self.db.profile.useMissColor and self.db.profile.missColor or defaults.profile.missColor
	else
		animation = self.db.profile.animationsPersonal.miss
		color = self.db.profile.useMissColorPersonal and self.db.profile.missColorPersonal or
			defaults.profile.missColorPersonal
	end

	-- No animation set, cancel out
	if (animation == "disabled") then return countDrop("miss animation is disabled") end

	if (self.db.profile.useOffTargetAppearance and not isTarget and not onPlayer) then
		size = self.db.profile.offTargetFormatting.size
	else
		size = self.db.profile.formatting.size
	end

	-- embiggen miss size
	if self.db.profile.sizing.miss and not onPlayer then
		size = size * self.db.profile.sizing.missScale
	end

	pow = true

	if isSecretValue(missType) then
		text = missType
	else
		text = MISS_EVENT_STRINGS[missType] or L["Missed"]
	end
	local red, green, blue = hexToRGB(color)

	self:DisplayText(guid, text, size, animation, spellId, pow, spellName, nil, red, green, blue)
end

-- The icon only needs a hint: the spell id first, then the name. A secret name must never reach
-- GetSpellTexture, so the guard turns it into "no icon" instead of a tainted lookup. Heals,
-- damage, misses, overkill and icon-only all resolve their texture through here.
---@param spellId any
---@param spellName any
---@return (number|string)?
local function iconTexture(spellId, spellName)
	if spellId then return GetSpellTexture(spellId) end
	if spellName and not isSecretValue(spellName) then return GetSpellTexture(spellName) end
	return nil
end

function NameplateSCT:DisplayText(guid, text, size, animation, spellId, pow, spellName, unitOverride, red, green, blue)
	local fontString
	local icon
	local unit = unitOverride
	if not unit and guid and not isSecretValue(guid) then
		unit = guidToUnit[guid]
	end
	local nameplate
	local screenMode = self:IsScreenMode()
	local isPersonal = (unit == "player")
		or (guid ~= nil and playerGUID ~= nil and not isSecretValue(guid) and guid == playerGUID)

	-- Where numbers about you are mounted: the configured screen area, or your character unit
	-- frame (the way PlateSCT's Incoming area can be placed over the frame, but built in).
	local unitFrame
	if isPersonal and self.db.profile.personalAnchor == "unitframe" then
		unitFrame = getPlayerUnitFrameAnchor()
	end

	if unitFrame then
		nameplate = unitFrame
	elseif screenMode then
		nameplate = self:GetScreenAnchor(isPersonal)
	else
		nameplate = getNamePlateForUnit(unit)

		-- if there isn't an anchor frame, make sure that there is a guidNameplatePosition cache entry
		if isPersonal and not nameplate then
			nameplate = "player"
		elseif (not nameplate) then
			return countDrop("no anchor for this number")
		end
	end

	fontString = getFontString()

	local d = self.diagnostics
	if d then
		d.drawn = d.drawn + 1
		d.lastDraw = GetTime()
	end

	fontString.NSCTText = text
	fontString:SetText(fontString.NSCTText)
	fontString:SetTextColor(red or 1, green or 1, blue or 1)

	fontString.NSCTFontSize = size
	fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), fontString.NSCTFontSize,
		NameplateSCT.db.profile.fontFlag)
	applyShadow(fontString, size)
	-- GetStringHeight is SecretWhenAnchoringSecret: once this FontString holds a secret
	-- amount its height is secret too, and startHeight feeds arithmetic in powSizing. Keep
	-- it plain by measuring only when the client allows the read.
	local measured = fontString:GetStringHeight()
	if canaccessvalue(measured) and type(measured) == "number" and measured > 0 then
		fontString.startHeight = measured
	else
		fontString.startHeight = fontString.NSCTFontSize or 5
	end
	fontString.pow = pow

	fontString.unit = unit
	fontString.guid = guid
	fontString.screenMode = screenMode

	local texture = iconTexture(spellId, spellName)
	if NameplateSCT.db.profile.showIcon and texture then
		icon = fontString.icon
		icon:Show()
		icon:SetTexture(texture)
		if MSQ and NameplateSCT.db.profile.enableMSQ then
			icon.button:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon.button:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
			icon.button:Show()
		else
			icon:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
		end
		fontString.icon = icon
	else
		if fontString.icon then
			fontString.icon:Hide()
			if MSQ and NameplateSCT.db.profile.enableMSQ then
				fontString.icon.button:Hide()
			end
		end
	end
	local duration = NameplateSCT.db.profile.animations.animationspeed
	if animation == "fireworks" then
		duration = NameplateSCT.db.profile.animations.fireworksDuration
	end
	self:Animate(fontString, nameplate, duration, animation)
end

function NameplateSCT:DisplayIconWithoutText(guid, size, animation, spellId, pow, spellName, unitOverride)
	local fontString
	local icon
	local unit = unitOverride
	if not unit and guid and not isSecretValue(guid) then
		unit = guidToUnit[guid]
	end
	local nameplate
	local screenMode = self:IsScreenMode()

	if screenMode then
		local incoming = (unit == "player")
			or (guid and playerGUID and not isSecretValue(guid) and guid == playerGUID)
		nameplate = self:GetScreenAnchor(incoming)
	else
		nameplate = getNamePlateForUnit(unit)

		if unit == "player" and not nameplate then
			nameplate = "player"
		elseif guid and playerGUID and not isSecretValue(guid) and playerGUID == guid and not unit then
			nameplate = "player"
		elseif (not nameplate) then
			return countDrop("no anchor for this number")
		end
	end

	fontString = getFontString()
	fontString.NSCTText = ""
	fontString:SetText(fontString.NSCTText)
	applyShadow(fontString)
	fontString.NSCTFontSize = size
	fontString.startHeight = fontString.NSCTFontSize
	fontString.pow = pow

	if (fontString.startHeight <= 0) then
		fontString.startHeight = 5
	end

	fontString.unit = unit
	fontString.guid = guid
	fontString.screenMode = screenMode

	local texture = iconTexture(spellId, spellName)
	if NameplateSCT.db.profile.showIcon and texture then
		icon = fontString.icon
		icon:Show()
		icon:SetTexture(texture)
		if MSQ and NameplateSCT.db.profile.enableMSQ then
			icon.button:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon.button:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
			icon.button:Show()
		else
			icon:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
		end
		fontString.icon = icon
	else
		if fontString.icon then
			fontString.icon:Hide()
			if MSQ and NameplateSCT.db.profile.enableMSQ then
				fontString.icon.button:Hide()
			end
		end
	end
	local duration = NameplateSCT.db.profile.animations.animationspeed
	if animation == "fireworks" then
		duration = NameplateSCT.db.profile.animations.fireworksDuration
	end
	self:Animate(fontString, nameplate, duration, animation)
end

function NameplateSCT:DisplayTextOverkill(guid, text, size, animation, spellId, pow, spellName, red, green, blue)
	local fontString
	local icon
	local nameplate = "player"

	fontString = getFontString()

	fontString.NSCTText = text
	fontString:SetText(fontString.NSCTText)
	fontString:SetTextColor(red or 1, green or 1, blue or 1)

	fontString.NSCTFontSize = size
	fontString:SetFont(getFontPath(NameplateSCT.db.profile.font), fontString.NSCTFontSize,
		NameplateSCT.db.profile.fontFlag)
	applyShadow(fontString, size)
	-- GetStringHeight is SecretWhenAnchoringSecret: once this FontString holds a secret
	-- amount its height is secret too, and startHeight feeds arithmetic in powSizing. Keep
	-- it plain by measuring only when the client allows the read.
	local measured = fontString:GetStringHeight()
	if canaccessvalue(measured) and type(measured) == "number" and measured > 0 then
		fontString.startHeight = measured
	else
		fontString.startHeight = fontString.NSCTFontSize or 5
	end
	fontString.pow = pow

	fontString.unit = "player"
	fontString.guid = guid
	local texture = iconTexture(spellId, spellName)
	if NameplateSCT.db.profile.showIcon and texture then
		icon = fontString.icon
		icon:Show()
		icon:SetTexture(texture)
		if MSQ and NameplateSCT.db.profile.enableMSQ then
			icon.button:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon.button:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
			icon.button:Show()
		else
			icon:SetSize(size * NameplateSCT.db.profile.iconScale, size * NameplateSCT.db.profile.iconScale)
			icon:SetPoint(
				inversePositions[NameplateSCT.db.profile.iconPosition],
				fontString,
				NameplateSCT.db.profile.iconPosition,
				NameplateSCT.db.profile.xOffsetIcon,
				NameplateSCT.db.profile.yOffsetIcon
			)
		end
		fontString.icon = icon
	else
		if fontString.icon then
			fontString.icon:Hide()
			if MSQ and NameplateSCT.db.profile.enableMSQ then
				fontString.icon.button:Hide()
			end
		end
	end
	local duration = NameplateSCT.db.profile.animations.animationspeed
	if animation == "fireworks" then
		duration = NameplateSCT.db.profile.animations.fireworksDuration
	end
	self:Animate(fontString, nameplate, duration, animation)
end

-------------
-- OPTIONS --
-------------

-- The Blizzard AddOns panel is a launcher, not a settings tree.
-- It used to mirror every saved setting in one very tall AceConfig page. That page cannot
-- scroll inside the client's options canvas, so the section ran off the bottom of the
-- window and nothing in it was reachable. The dashboard owns the settings now, so this
-- panel only says where they live and carries the one button that opens it.
local menu = {
	name = "NameplateSCT",
	handler = NameplateSCT,
	type = 'group',
	args = {
		nameplatesEnabled = {
			type = 'description',
			name = "|cFFFF0000" .. L["YOUR ENEMY NAMEPLATES ARE DISABLED, NAMEPLATESCT WILL NOT WORK!!"] .. "|r",
			hidden = function() return GetCVar("nameplateShowEnemies") == "1" end,
			order = 1,
			width = "full",
		},
		openDashboard = {
			type = 'execute',
			name = L["Open NameplateSCT dashboard"],
			desc = L["Opens the settings window. /nsct opens the same window."],
			func = function() NameplateSCT:OpenMenu() end,
			order = 2,
			width = "full",
		},
		whereSettingsLive = {
			type = 'description',
			name = L["Every setting, the profiles and the live combat-source counters are in that window."],
			order = 3,
			width = "full",
		},
	},
}

if isMidnight then
	menu.args = {
		disabledInMidnight = {
			type = 'description',
			name = "|cFFFF0000" ..
				L
				["Unfortunately Blizzard has not added a SCT API in Midnight, until they do this addon will not have any functionality."] ..
				"|r",
			order = 1,
			width = "full",
			fontSize = "large",
		},
		header = {
			type = 'header',
			name = "",
			order = 2,
		},
		blizzardToggleDesc = {
			type = 'description',
			name = L["If you want to enable or disable the blizzard SCT you can do so here"],
			order = 3,
			width = "full",
		},
		disableBlizzardFCT = {
			type = 'toggle',
			name = L["BlizzardSCT"],
			get = function() return readBlizzardCvar(blizzardCvar) == "1" end,
			set = function(_, newValue)
				writeBlizzardCvar(blizzardCvar, newValue and "1" or "0")
			end,
			order = 4,
			width = "full",
		},
		header2 = {
			type = 'header',
			name = "",
			order = 5,
		},
		thankYou = {
			type = 'description',
			name = "|cFFFFFF00" ..
				L
				["Thank you for the years of support, and hopefully we'll be able to bring NameplateSCT back in the future! - Justwait"] ..
				"|r",
			order = 6,
			width = "full",
		},
		openDashboard = {
			type = 'execute',
			name = L["Open NameplateSCT dashboard"],
			desc = L["Opens the settings window. /nsct opens the same window."],
			func = function() NameplateSCT:OpenMenu() end,
			order = 7,
			width = "full",
		},
	}
end

-- The legacy AceConfig panel is where the AceDB profiles group lives (AceDBOptions builds
-- an AceConfig table, which the custom window cannot render).
function NameplateSCT:OpenLegacyOptions()
	if not optionsMenuName then return end
	if not Settings or not Settings.OpenToCategory then return end
	pcall(Settings.OpenToCategory, optionsMenuName)
end

function NameplateSCT:OpenMenu()
	-- Options/Settings.lua owns the dashboard window. The AddOns panel is only a launcher
	-- for it now, so a dashboard that is missing or throws is reported instead of falling
	-- through to that panel - silently opening the wrong window is what made /nsct look
	-- broken while the addon had in fact never built its own settings UI.
	local openDashboard = self.OpenDashboard
	if not openDashboard then
		if self.Print then
			self:Print(L["the settings window did not load; the NameplateSCT section in the AddOns options opens it."])
		end
		self:OpenLegacyOptions()
		return
	end

	local opened, err = pcall(openDashboard, self)
	if not opened and self.Print then
		self:Print((L["could not open the settings window: %s"]):format(tostring(err)))
	end
end

function NameplateSCT:RegisterMenu()
	-- AceDBOptions can only do anything now that settings live in the profile namespace.
	local dbOptions = LibStub("AceDBOptions-3.0", true)
	if dbOptions and menu.args then
		local profiles = dbOptions:GetOptionsTable(self.db)
		if profiles then
			profiles.order = 900
			menu.args.profiles = profiles
		end
	end

	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable("NameplateSCT", menu)
	_, optionsMenuName = LibStub("AceConfigDialog-3.0"):AddToBlizOptions("NameplateSCT", "NameplateSCT")
end
