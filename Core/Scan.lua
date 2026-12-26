--------------------------------------------------------
--
--  Module Name:       Scan.lua
--
--
--  Addon:             BrukenWealth
--  Author:            Bruken
--
--
--  Module Purpose:
--      Reads the items that can go on the auction house from the
--      bags and, while it is open, the bank. Soulbound, quest and
--      account bound items are left out. A read is whole or it is
--      nothing: one unloaded item gives nil, to be tried again.
--
--------------------------------------------------------

local ADDON_NAME, ns = ...

--------------------------------------------------------
-- Upvalues:
--------------------------------------------------------

local ipairs, pairs, select = ipairs, pairs, select
local sort = table.sort

local C_Container = C_Container
local C_Item      = C_Item

--------------------------------------------------------
-- Local Defines:
--------------------------------------------------------

local BACKPACK      = 0                -- Enum.BagIndex.Backpack.
local CLASSIC_BANK  = -1               -- The bank's own slots, without Enum.BagIndex.
local BIND_POSITION = 14               -- bindType among C_Item.GetItemInfo's returns.
local SELL_POSITION = 11               -- sellPrice among them.

-- Enum.BagIndex keys of the character's bank containers. The names differ by client
-- version; a container the client does not have reports no slots.
local BANK_KEY_PATTERNS = { "^Bank$", "^BankBag_", "^CharacterBankTab_" }

-- Bind types an item can be traded with until it binds: none, on equip, on use.
local TRADEABLE_BINDS = { [0] = true, [2] = true, [3] = true }

--------------------------------------------------------
-- Local Functions:
--------------------------------------------------------

---True when an Enum.BagIndex key names a character bank container.
local function IsBankKey(key)
   for _, pattern in ipairs(BANK_KEY_PATTERNS) do
      if key:find(pattern) then
         return true
      end
   end
   return false
end

---The container IDs carried: the backpack and its bags.
---@return integer[] ids
local function BagIds()
   local ids = {}
   for bagId = BACKPACK, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
      ids[#ids + 1] = bagId
   end
   return ids
end

---The container IDs of the character's bank, each once, lowest first.
---@return integer[] ids
local function BankIds()
   local ids, isTaken = {}, {}
   for _, bagId in ipairs(BagIds()) do
      isTaken[bagId] = true
   end
   local function Add(bagId)
      if not isTaken[bagId] then
         isTaken[bagId] = true
         ids[#ids + 1] = bagId
      end
   end

   if Enum and Enum.BagIndex then
      for key, bagId in pairs(Enum.BagIndex) do
         if IsBankKey(key) then
            Add(bagId)
         end
      end
   else
      Add(CLASSIC_BANK)
      for bagId = NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS do
         Add(bagId)
      end
   end
   sort(ids)
   return ids
end

------------------------------------------------------------------------------
--  Function Name:   ReadItems
------------------------------------------------------------------------------
---The tradeable items in the given containers. Stacks of one item are added up;
---items that differ by suffix, and so by name, stay apart.
---@param bagIds integer[]
---@return table<string, table>? items By "itemID:name"; nil when not all could be read.
local function ReadItems(bagIds)
   local items, slotCount, isWhole = {}, 0, true
   for _, bagId in ipairs(bagIds) do
      local numSlots = C_Container.GetContainerNumSlots(bagId) or 0
      slotCount = slotCount + numSlots
      for slot = 1, numSlots do
         local info = C_Container.GetContainerItemInfo(bagId, slot)
         if info and not info.isBound then
            local link = info.hyperlink
            local name = link and link:match("%[(.+)%]")
            local bindType = link and select(BIND_POSITION, C_Item.GetItemInfo(link))
            if not name or not bindType then
               C_Item.RequestLoadItemDataByID(info.itemID)
               isWhole = false
            elseif TRADEABLE_BINDS[bindType] then
               local key = info.itemID .. ":" .. name
               local item = items[key]
               if not item then
                  item = {
                     id      = info.itemID,
                     name    = name,
                     link    = link,
                     icon    = info.iconFileID,
                     quality = info.quality,
                     sell    = select(SELL_POSITION, C_Item.GetItemInfo(link)) or 0,
                     count   = 0,
                  }
                  items[key] = item
               end
               item.count = item.count + (info.stackCount or 1)
            end
         end
      end
   end
   if not isWhole or slotCount == 0 then
      return nil
   end
   return items
end

--------------------------------------------------------
-- Global Functions:
--------------------------------------------------------

ns.Scan = {}

---The tradeable items carried, or nil when not all of them could be read.
---@return table<string, table>? items
function ns.Scan.Bags()
   return ReadItems(BagIds())
end

---The tradeable items in the bank, or nil when not all of them could be read.
---Only readable while the bank is open.
---@return table<string, table>? items
function ns.Scan.Bank()
   return ReadItems(BankIds())
end
