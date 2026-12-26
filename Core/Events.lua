--------------------------------------------------------
--
--  Module Name:       Events.lua
--
--
--  Addon:             BrukenWealth
--  Author:            Bruken
--
--
--  Module Purpose:
--      Reads the character when the bags, coin or bank change,
--      stamps the total each hour and after the auction house
--      closes, and opens the window from chat or the compartment.
--
--------------------------------------------------------

local ADDON_NAME, ns = ...

--------------------------------------------------------
-- Upvalues:
--------------------------------------------------------

local pairs, pcall = pairs, pcall
local floor = math.floor

local C_Timer   = C_Timer
local GetMoney  = GetMoney
local time      = time

--------------------------------------------------------
-- Local Defines:
--------------------------------------------------------

local LOGIN_DELAY  = 3                 -- Seconds: item data and Auctionator's prices load.
local READ_DELAY   = 0.5               -- Several changes arrive together.
local RETRY_DELAY  = 1                 -- Before reading again when an item was not loaded.
local MAX_RETRIES  = 10
local CLOCK_PERIOD = 30                -- Seconds between looks at the hour.
local HOUR         = 3600

--------------------------------------------------------
-- Local Variables:
--------------------------------------------------------

local isInWorld  = false               -- False while loading or logging out: bags read empty.
local isBankOpen = false
local isPending  = false
local worldVisit = 0                   -- Counts arrivals, so a late timer knows it is stale.
local stampedHour

--------------------------------------------------------
-- Local Functions:
--------------------------------------------------------

------------------------------------------------------------------------------
--  Function Name:   Read
------------------------------------------------------------------------------
---Reads the coin, the bags and an open bank into the ledger, and tries again
---when an item is not loaded yet. The bank saved before stays until a full read.
---@param retries integer? Tries already made.
local function Read(retries)
   if not isInWorld then
      return
   end
   local isReady = ns.Prices.IsReady()
   local bags = isReady and ns.Scan.Bags()
   local bank = isReady and isBankOpen and ns.Scan.Bank() or nil
   if bags and (bank or not isBankOpen) then
      ns.Ledger.Update(GetMoney(), bags, bank)
      ns.NotifyChange()
      return
   end
   retries = retries or 0
   if retries < MAX_RETRIES then
      local visit = worldVisit
      C_Timer.After(RETRY_DELAY, function()
         if visit == worldVisit then
            Read(retries + 1)
         end
      end)
   end
end

---Reads once, a moment after the latest change.
local function QueueRead()
   if isPending then
      return
   end
   isPending = true
   C_Timer.After(READ_DELAY, function()
      isPending = false
      Read()
   end)
end

---Stamps the total when a new hour starts.
local function CheckClock()
   local hour = floor(time() / HOUR)
   if isInWorld and hour ~= stampedHour then
      stampedHour = hour
      ns.Ledger.Stamp()
      ns.NotifyChange()
   end
end

--------------------------------------------------------
-- Event Handling:
--------------------------------------------------------

local eventHandlers = {}

eventHandlers.PLAYER_MONEY            = QueueRead
eventHandlers.PLAYERBANKSLOTS_CHANGED = QueueRead

function eventHandlers.PLAYER_ENTERING_WORLD()
   worldVisit = worldVisit + 1
   local visit = worldVisit
   ns.Prices.Preload(ns.CharEntry().bank)
   C_Timer.After(LOGIN_DELAY, function()
      if visit == worldVisit then
         isInWorld = true
         Read()
      end
   end)
end

function eventHandlers.PLAYER_LEAVING_WORLD()
   worldVisit = worldVisit + 1
   isInWorld, isBankOpen = false, false
end

-- With the bank open the read is made at once: it may close before a delay is over, and
-- its slots can not be read after that.
function eventHandlers.BAG_UPDATE_DELAYED()
   if isBankOpen then
      Read()
   else
      QueueRead()
   end
end

function eventHandlers.BANKFRAME_OPENED()
   isBankOpen = true
   Read()
end

function eventHandlers.BANKFRAME_CLOSED()
   isBankOpen = false
   ns.NotifyChange()
end

-- A scan may have brought new prices.
function eventHandlers.AUCTION_HOUSE_CLOSED()
   ns.Prices.Forget()
   ns.Ledger.Stamp()
   ns.NotifyChange()
end

local function OnEvent(_, event, ...)
   local handler = eventHandlers[event]
   if handler then
      handler(...)
   end
end

--------------------------------------------------------
-- Global Functions:
--------------------------------------------------------

---True while the bank is open.
---@return boolean isOpen
function ns.IsBankOpen()
   return isBankOpen
end

---Opens or closes the window from the addon compartment.
function BrukenWealth_OnAddonCompartmentClick()
   ns.Window.Toggle()
end

--------------------------------------------------------
-- Initialization:
--------------------------------------------------------

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", OnEvent)
for event in pairs(eventHandlers) do
   -- An event this client does not have is skipped rather than raising an error.
   pcall(eventFrame.RegisterEvent, eventFrame, event)
end
C_Timer.NewTicker(CLOCK_PERIOD, CheckClock)

SLASH_BRUKENWEALTH1 = "/wealth"
SlashCmdList.BRUKENWEALTH = function()
   ns.Window.Toggle()
end
