--------------------------------------------------------
--
--  Module Name:       Ledger.lua
--
--
--  Addon:             BrukenWealth
--  Author:            Bruken
--
--
--  Module Purpose:
--      Keeps what the character owns and how it changed. Each
--      read is compared with the one before: coin, and items at
--      today's prices, gained or lost go to the current hour and
--      day. A price that moves changes the total only. The bank
--      is counted as it was last read in full.
--
--------------------------------------------------------

local ADDON_NAME, ns = ...

--------------------------------------------------------
-- Upvalues:
--------------------------------------------------------

local pairs = pairs
local floor = math.floor

local date = date
local time = time

--------------------------------------------------------
-- Local Defines:
--------------------------------------------------------

local HOUR            = 3600           -- Seconds.
local DAY             = 24 * HOUR
local NOON            = 12             -- Days are stepped from noon, clear of clock changes.
local HOURS_SHOWN     = 24
local DAYS_SHOWN      = 14
local HOURS_KEPT      = 14 * 24        -- Hours older than this are dropped.
local DAY_FORMAT      = "%Y%m%d"       -- A day's key; later days are larger numbers.

--------------------------------------------------------
-- Local Functions:
--------------------------------------------------------

local function HourKey(when)
   return floor(when / HOUR)
end

local function DayKey(when)
   return tonumber(date(DAY_FORMAT, when))
end

---The value of what changed between two reads of the same place.
---@return number copper
local function ChangeBetween(before, after)
   local change = 0
   for key, item in pairs(after) do
      local old = before[key]
      change = change + (item.count - (old and old.count or 0)) * ns.Prices.Each(item)
   end
   for key, old in pairs(before) do
      if not after[key] then
         change = change - old.count * ns.Prices.Each(old)
      end
   end
   return change
end

---Adds a change to one bucket and sets the total it ends on.
local function Record(buckets, key, gain, total)
   local bucket = buckets[key]
   if not bucket then
      bucket = { gain = 0 }
      buckets[key] = bucket
   end
   bucket.gain = bucket.gain + gain
   bucket.total = total
end

---The total of the latest bucket before `firstKey`, or nil.
local function TotalBefore(buckets, firstKey)
   local latest
   for key in pairs(buckets) do
      if key < firstKey and (not latest or key > latest) then
         latest = key
      end
   end
   return latest and buckets[latest].total
end

---Items times their count and a price each, added up.
local function Worth(items, PriceEach)
   local worth = 0
   for _, item in pairs(items or {}) do
      worth = worth + item.count * PriceEach(item)
   end
   return worth
end

local function VendorEach(item)
   return item.sell or 0
end

--------------------------------------------------------
-- Global Functions:
--------------------------------------------------------

ns.Ledger = {}

---True once the bags were read.
---@return boolean hasData
function ns.Ledger.HasData()
   return ns.CharEntry().bags ~= nil
end

---What the character owns now, at the current prices.
---@return table totals coin, bags, bank, vendor, total, and bankAt: when the bank was read.
function ns.Ledger.Totals()
   local entry = ns.CharEntry()
   local totals = {
      coin   = entry.coin or 0,
      bags   = Worth(entry.bags, ns.Prices.Each),
      bank   = Worth(entry.bank, ns.Prices.Each),
      vendor = Worth(entry.bags, VendorEach) + Worth(entry.bank, VendorEach),
      bankAt = entry.bankAt,
   }
   totals.total = totals.coin + totals.bags + totals.bank
   return totals
end

------------------------------------------------------------------------------
--  Function Name:   ns.Ledger.Stamp
------------------------------------------------------------------------------
---Writes a change and the current total to this hour and this day, and drops
---hours past their keeping.
---@param gain number? Copper gained, or lost when negative.
function ns.Ledger.Stamp(gain)
   if not ns.Ledger.HasData() then
      return
   end
   local entry, now = ns.CharEntry(), time()
   local total = ns.Ledger.Totals().total
   Record(entry.hours, HourKey(now), gain or 0, total)
   Record(entry.days, DayKey(now), gain or 0, total)

   local oldest = HourKey(now) - HOURS_KEPT
   for key in pairs(entry.hours) do
      if key < oldest then
         entry.hours[key] = nil
      end
   end
end

------------------------------------------------------------------------------
--  Function Name:   ns.Ledger.Update
------------------------------------------------------------------------------
---Takes a new read. The first read of the bags, and of the bank, is where
---counting starts, not a gain.
---@param coin number
---@param bags table<string, table>
---@param bank table<string, table>? nil while the bank is closed: the last read stays.
function ns.Ledger.Update(coin, bags, bank)
   local entry, gain = ns.CharEntry(), 0
   if entry.bags then
      gain = coin - entry.coin + ChangeBetween(entry.bags, bags)
   end
   if bank then
      if entry.bank then
         gain = gain + ChangeBetween(entry.bank, bank)
      end
      entry.bank, entry.bankAt = bank, time()
   end
   entry.coin, entry.bags = coin, bags
   ns.Ledger.Stamp(gain)
end

------------------------------------------------------------------------------
--  Function Name:   ns.Ledger.Series
------------------------------------------------------------------------------
---The points of the graph, oldest first: the last 24 hours, or the last 14 days.
---Where nothing was recorded the total carries on from before.
---@param isDaily boolean
---@return table[] points { label, when, gain, total }; total is nil before the first record.
---@return number change The gains added up.
function ns.Ledger.Series(isDaily)
   local entry, now = ns.CharEntry(), time()
   local points, change = {}, 0
   local buckets = isDaily and entry.days or entry.hours
   local count = isDaily and DAYS_SHOWN or HOURS_SHOWN

   local noon = date("*t", now)
   noon.hour, noon.min, noon.sec = NOON, 0, 0
   local noonToday = time(noon)

   local total
   for index = 1, count do
      local back, key, when = count - index, nil, nil
      if isDaily then
         when = noonToday - back * DAY
         key = DayKey(when)
      else
         key = HourKey(now) - back
         when = key * HOUR
      end
      if index == 1 then
         total = TotalBefore(buckets, key)
      end
      local bucket = buckets[key]
      total = bucket and bucket.total or total
      points[index] = {
         label = date(isDaily and "%b %d" or "%H:%M", when),
         when  = date(isDaily and "%A, %b %d" or "%A %H:%M", when),
         gain  = bucket and bucket.gain or 0,
         total = total,
      }
      change = change + points[index].gain
   end
   return points, change
end

------------------------------------------------------------------------------
--  Function Name:   ns.Ledger.Items
------------------------------------------------------------------------------
---Every item owned, the bags' and the bank's copies on one line.
---@param place string "all", "bags" or "bank": whose copies count to the worth.
---@return table[] rows { name, link, icon, quality, bags, bank, ah, age, isExact, sell, worth }
function ns.Ledger.Items(place)
   local entry = ns.CharEntry()
   local rows, byKey = {}, {}
   local function Add(items, field)
      for key, item in pairs(items or {}) do
         local row = byKey[key]
         if not row then
            row = {
               name = item.name, link = item.link, icon = item.icon, quality = item.quality,
               ah = ns.Prices.Auction(item), sell = item.sell or 0, bags = 0, bank = 0,
            }
            if row.ah then
               row.age, row.isExact = ns.Prices.Age(item)
            end
            byKey[key] = row
            rows[#rows + 1] = row
         end
         row[field] = item.count
      end
   end
   if place ~= "bank" then
      Add(entry.bags, "bags")
   end
   if place ~= "bags" then
      Add(entry.bank, "bank")
   end
   for _, row in pairs(rows) do
      row.worth = (row.bags + row.bank) * (row.ah or row.sell)
   end
   return rows
end
