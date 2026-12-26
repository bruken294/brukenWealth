--------------------------------------------------------
--
--  Module Name:       Init.lua
--
--
--  Addon:             BrukenWealth
--  Author:            Bruken
--
--
--  Module Purpose:
--      The saved table, the character's entry, chat output, the
--      change listeners and how money is written.
--
--------------------------------------------------------

local ADDON_NAME, ns = ...

--------------------------------------------------------
-- Upvalues:
--------------------------------------------------------

local ipairs = ipairs
local abs, floor = math.abs, math.floor
local format = string.format

local GetRealmName = GetRealmName
local UnitName     = UnitName

--------------------------------------------------------
-- Global Defines:
--------------------------------------------------------

ns.DB_VERSION = 1                      -- Bumped when the shape of a character entry changes.
ns.MEDIA      = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

--------------------------------------------------------
-- Local Defines:
--------------------------------------------------------

local CHAT_PREFIX = "|cffffd36bBruken Wealth:|r "

local COPPER_PER_GOLD   = 10000
local COPPER_PER_SILVER = 100

local GOLD, SILVER, COPPER = "|cffffd36b", "|cffd3d9de", "|cffeda06a"
local PLAIN = ""

--------------------------------------------------------
-- Local Variables:
--------------------------------------------------------

local listeners = {}                   -- Functions called when the worth may have changed.

--------------------------------------------------------
-- Local Functions:
--------------------------------------------------------

---A whole number with a comma every three digits.
local function WithCommas(number)
   local text, count = format("%d", number), 1
   while count > 0 do
      text, count = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
   end
   return text
end

---One coin's text, in its colour unless `color` is empty.
local function Coin(color, amount, unit)
   return color .. amount .. unit .. (color ~= PLAIN and "|r" or "")
end

------------------------------------------------------------------------------
--  Function Name:   Write
------------------------------------------------------------------------------
---Money without its sign. Copper is left out from one gold up.
---@param copper number
---@param isPlain boolean? True to leave the coins' colours out.
---@return string text
local function Write(copper, isPlain)
   copper = floor(abs(copper) + 0.5)
   local g = floor(copper / COPPER_PER_GOLD)
   local s = floor(copper / COPPER_PER_SILVER) % COPPER_PER_SILVER
   local c = copper % COPPER_PER_SILVER
   local parts = {}
   if g > 0 then
      parts[#parts + 1] = Coin(isPlain and PLAIN or GOLD, WithCommas(g), "g")
   end
   if s > 0 then
      parts[#parts + 1] = Coin(isPlain and PLAIN or SILVER, s, "s")
   end
   if c > 0 and g == 0 then
      parts[#parts + 1] = Coin(isPlain and PLAIN or COPPER, c, "c")
   end
   return #parts > 0 and table.concat(parts, " ") or "0"
end

--------------------------------------------------------
-- Global Functions:
--------------------------------------------------------

---The saved table, created and versioned on first use.
---@return table db
function ns.DB()
   BrukenWealthDB = BrukenWealthDB or {}
   local db = BrukenWealthDB
   db.dbVersion = ns.DB_VERSION
   db.chars = db.chars or {}
   db.window = db.window or {}
   db.mini = db.mini or {}
   return db
end

---This character's saved entry, created on first use.
---@return table entry
function ns.CharEntry()
   local chars = ns.DB().chars
   local key = UnitName("player") .. "-" .. GetRealmName()
   local entry = chars[key]
   if not entry then
      entry = {}
      chars[key] = entry
   end
   entry.hours = entry.hours or {}
   entry.days = entry.days or {}
   return entry
end

---Money in coin colours, such as 12g 40s.
---@param copper number
---@return string text
function ns.Money(copper)
   return (copper < 0 and "-" or "") .. Write(copper)
end

---Money in one colour, for the caller to tint.
---@param copper number
---@return string text
function ns.PlainMoney(copper)
   return (copper < 0 and "-" or "") .. Write(copper, true)
end

---A change in money, with its sign, in one colour.
---@param copper number
---@return string text
function ns.SignedMoney(copper)
   return (copper > 0 and "+" or "") .. ns.PlainMoney(copper)
end

---Prints one line to chat behind the addon's prefix.
---@param text string
function ns.Print(text)
   print(CHAT_PREFIX .. text)
end

---Calls `listener` whenever the worth may have changed.
---@param listener function
function ns.OnChange(listener)
   listeners[#listeners + 1] = listener
end

---Tells every listener the worth may have changed.
function ns.NotifyChange()
   for _, listener in ipairs(listeners) do
      listener()
   end
end
