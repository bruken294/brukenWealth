--------------------------------------------------------
--
--  Module Name:       Prices.lua
--
--
--  Addon:             BrukenWealth
--  Author:            Bruken
--
--
--  Module Purpose:
--      What one of an item is worth: Auctionator's price from
--      its auction house scans, else what a vendor pays.
--
--------------------------------------------------------

local ADDON_NAME, ns = ...

--------------------------------------------------------
-- Upvalues:
--------------------------------------------------------

local pairs, pcall, wipe = pairs, pcall, wipe

local C_Item  = C_Item
local GetTime = GetTime

--------------------------------------------------------
-- Local Defines:
--------------------------------------------------------

local CACHE_TIME = 60                  -- Seconds an answer of Auctionator's is kept.

--------------------------------------------------------
-- Local Variables:
--------------------------------------------------------

local cache = {}                       -- By item link: { price, days, isExact }.
local cachedAt = 0

--------------------------------------------------------
-- Local Functions:
--------------------------------------------------------

---Auctionator's functions for other addons, or nil when it is not loaded.
local function AuctionatorAPI()
   return Auctionator and Auctionator.API and Auctionator.API.v1
end

---Calls one of Auctionator's functions; nil when it fails.
local function Ask(func, about)
   local ok, answer = pcall(func, ADDON_NAME, about)
   return ok and answer or nil
end

------------------------------------------------------------------------------
--  Function Name:   LookUp
------------------------------------------------------------------------------
---What Auctionator knows of an item. Answers are kept a short while, as telling
---a suffix apart takes it many name look-ups.
---@param item table A saved item: id, link.
---@return table answer { price, days, isExact }, empty without Auctionator.
local function LookUp(item)
   local now = GetTime()
   if now - cachedAt > CACHE_TIME then
      wipe(cache)
      cachedAt = now
   end
   local answer = cache[item.link]
   if answer then
      return answer
   end

   answer = {}
   local api = AuctionatorAPI()
   if api then
      local price = Ask(api.GetAuctionPriceByItemLink, item.link)
      answer.price = price and price > 0 and price or nil
      answer.isExact = Ask(api.IsAuctionDataExactByItemLink, item.link) == true
      if answer.isExact then
         answer.days = Ask(api.GetAuctionAgeByItemLink, item.link)
      else
         answer.days = Ask(api.GetAuctionAgeByItemID, item.id)
      end
   end
   cache[item.link] = answer
   return answer
end

--------------------------------------------------------
-- Global Functions:
--------------------------------------------------------

ns.Prices = {}

---True when Auctionator is loaded.
---@return boolean hasAuctionator
function ns.Prices.HasAuctionator()
   return AuctionatorAPI() ~= nil
end

---False while Auctionator is loaded but its prices are not yet.
---@return boolean isReady
function ns.Prices.IsReady()
   return not AuctionatorAPI() or Auctionator.Database ~= nil
end

---Forgets the answers kept, after a scan brought new prices.
function ns.Prices.Forget()
   wipe(cache)
end

---The auction price of one, or nil when it was never seen in a scan. A price
---found is kept on the item, and stands in when Auctionator has none to give.
---@param item table A saved item: id, link, count, sell.
---@return number? copper
function ns.Prices.Auction(item)
   item.ah = LookUp(item).price or item.ah
   return item.ah
end

---What one counts for: the auction price, else the vendor price.
---@param item table
---@return number copper
function ns.Prices.Each(item)
   return ns.Prices.Auction(item) or item.sell or 0
end

---How old and how sure an item's auction price is. Auctionator counts whole days.
---@param item table
---@return number? days Since the item was last seen in a scan; nil when not known.
---@return boolean isExact False when the price is the plain item's, not this suffix's.
function ns.Prices.Age(item)
   local answer = LookUp(item)
   if not answer.price then
      return nil, true
   end
   return answer.days, answer.isExact
end

---Asks the game for the data of saved items, which Auctionator needs to tell
---an item's suffix.
---@param items table<string, table>?
function ns.Prices.Preload(items)
   for _, item in pairs(items or {}) do
      C_Item.RequestLoadItemDataByID(item.id)
   end
end
