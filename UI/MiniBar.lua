--------------------------------------------------------
--
--  Module Name:       MiniBar.lua
--
--
--  Addon:             BrukenWealth
--  Author:            Bruken
--
--
--  Module Purpose:
--      The small bar the window folds to: the total and what was
--      gained or lost in the last 24 hours. Drag it to move it,
--      click it to open or close the window, right-click it to
--      put it away. It is back at login until put away.
--
--------------------------------------------------------

local ADDON_NAME, ns = ...

--------------------------------------------------------
-- Upvalues:
--------------------------------------------------------

local unpack = unpack

local CreateFrame = CreateFrame
local GameTooltip = GameTooltip

--------------------------------------------------------
-- Local Defines:
--------------------------------------------------------

local HEIGHT    = 30
local PAD       = 12
local GAP       = 14
local FONT_SIZE = 15

--------------------------------------------------------
-- Local Variables:
--------------------------------------------------------

local bar

--------------------------------------------------------
-- Local Functions:
--------------------------------------------------------

---Writes the total and the change, and fits the bar to them.
local function Refresh()
   if not bar or not bar:IsShown() then
      return
   end
   local _, change = ns.Ledger.Series(false)
   bar.Total:SetText(ns.Money(ns.Ledger.Totals().total))
   bar.Gain:SetText(ns.SignedMoney(change))
   bar.Gain:SetTextColor(unpack(ns.UI.ChangeColor(change)))
   bar:SetWidth(bar.Total:GetStringWidth() + GAP + bar.Gain:GetStringWidth() + 2 * PAD)
end

local function CreateBar()
   local saved = ns.DB().mini
   bar = CreateFrame("Button", nil, UIParent)
   bar:Hide()
   bar:SetSize(HEIGHT, HEIGHT)
   ns.UI.Panel(bar, ns.STYLE.back)
   ns.UI.Fill(bar, "HIGHLIGHT", ns.STYLE.hover):SetAllPoints()
   ns.UI.MakeMovable(bar, bar, saved)
   ns.UI.RestorePlace(bar, saved)
   bar.Total = ns.UI.Text(bar, FONT_SIZE)
   bar.Total:SetPoint("LEFT", PAD, 0)
   bar.Gain = ns.UI.Text(bar, FONT_SIZE)
   bar.Gain:SetPoint("LEFT", bar.Total, "RIGHT", GAP, 0)
   bar:SetScript("OnShow", Refresh)
   bar:RegisterForClicks("LeftButtonUp", "RightButtonUp")
   bar:SetScript("OnClick", function(_, button)
      if button == "RightButton" then
         GameTooltip:Hide()
         ns.MiniBar.SetShown(false)
      else
         ns.Window.Toggle()
      end
   end)
   bar:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
      GameTooltip:SetText("Bruken Wealth")
      GameTooltip:AddLine("Click to open or close, drag to move, right-click to put away", 1, 1, 1)
      GameTooltip:Show()
   end)
   bar:SetScript("OnLeave", function()
      GameTooltip:Hide()
   end)
end

--------------------------------------------------------
-- Global Functions:
--------------------------------------------------------

ns.MiniBar = {}

---Shows or hides the small bar, and remembers it for the next login.
---@param isShown boolean
function ns.MiniBar.SetShown(isShown)
   ns.DB().mini.isShown = isShown
   if isShown and not bar then
      CreateBar()
   end
   if bar then
      bar:SetShown(isShown)
   end
end

--------------------------------------------------------
-- Initialization:
--------------------------------------------------------

ns.OnChange(function()
   if not bar and ns.DB().mini.isShown then
      ns.MiniBar.SetShown(true)
   end
   Refresh()
end)
