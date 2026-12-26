--------------------------------------------------------
--
--  Module Name:       Widgets.lua
--
--
--  Addon:             BrukenWealth
--  Author:            Bruken
--
--
--  Module Purpose:
--      The look and the small pieces the window, the graph and
--      the small bar are made of: text, flat buttons, panels.
--
--------------------------------------------------------

local ADDON_NAME, ns = ...

--------------------------------------------------------
-- Upvalues:
--------------------------------------------------------

local ipairs, unpack = ipairs, unpack

local CreateFrame = CreateFrame

--------------------------------------------------------
-- Global Defines:
--------------------------------------------------------

ns.STYLE = {
   back    = { 0.069, 0.058, 0.047, 0.97 },
   header  = { 0.050, 0.042, 0.034, 1 },
   box     = { 0.102, 0.090, 0.078, 1 },
   control = { 0.125, 0.115, 0.105, 1 },
   border  = { 1, 1, 1, 0.10 },
   line    = { 1, 1, 1, 0.09 },
   zero    = { 1, 1, 1, 0.40 },
   stripe  = { 0, 0, 0, 0.22 },
   hover   = { 1, 1, 1, 0.07 },
   accent  = { 0, 0.40, 0.80, 1 },
   text    = { 1, 1, 1, 1 },
   dim     = { 0.71, 0.69, 0.67, 1 },
   gain    = { 0.38, 0.81, 0.58, 1 },
   loss    = { 0.94, 0.50, 0.36, 1 },
   aging   = { 1, 0.80, 0.40, 1 },
   total   = { 1, 0.83, 0.42, 1 },
}

--------------------------------------------------------
-- Local Defines:
--------------------------------------------------------

local FONT        = ns.MEDIA .. "Fonts\\AtkinsonHyperlegible-Bold.ttf"
local FONT_BUTTON = 13
local BUTTON_PAD  = 12                 -- Beside a button's label.
local EDGE        = 1

--------------------------------------------------------
-- Global Functions:
--------------------------------------------------------

ns.UI = {}

---A flat texture in one of the style's colours.
---@param parent Frame
---@param layer string
---@param color table
---@return Texture texture
function ns.UI.Fill(parent, layer, color)
   local texture = parent:CreateTexture(nil, layer)
   texture:SetColorTexture(unpack(color))
   return texture
end

---A line of text.
---@param parent Frame
---@param size number
---@param color table?
---@param justify string? "LEFT" (default), "RIGHT" or "CENTER".
---@return FontString text
function ns.UI.Text(parent, size, color, justify)
   local text = parent:CreateFontString(nil, "OVERLAY")
   if not text:SetFont(FONT, size, "") then
      text:SetFontObject(GameFontHighlightSmall)
   end
   text:SetTextColor(unpack(color or ns.STYLE.text))
   text:SetJustifyH(justify or "LEFT")
   text:SetWordWrap(false)
   return text
end

---Fills a frame with a colour and draws a thin border inside its edges.
---@param frame Frame
---@param color table
function ns.UI.Panel(frame, color)
   ns.UI.Fill(frame, "BACKGROUND", color):SetAllPoints()
   local corners = {
      { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
      { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" },
   }
   for _, pair in ipairs(corners) do
      local edge = ns.UI.Fill(frame, "BORDER", ns.STYLE.border)
      edge:SetPoint(pair[1])
      edge:SetPoint(pair[2])
      edge:SetSize(EDGE, EDGE)
   end
end

---A flat button; SetOn marks it as the one chosen, SetLabel fits it to its label.
---@param parent Frame
---@param height number
---@param onClick function
---@return Button button
function ns.UI.Button(parent, height, onClick)
   local button = CreateFrame("Button", nil, parent)
   button:SetHeight(height)
   button.Back = ns.UI.Fill(button, "BACKGROUND", ns.STYLE.control)
   button.Back:SetAllPoints()
   ns.UI.Fill(button, "HIGHLIGHT", ns.STYLE.hover):SetAllPoints()
   button.Label = ns.UI.Text(button, FONT_BUTTON, nil, "CENTER")
   button.Label:SetPoint("CENTER")
   button:SetScript("OnClick", onClick)

   function button:SetLabel(label)
      self.Label:SetText(label)
      self:SetWidth(self.Label:GetStringWidth() + 2 * BUTTON_PAD)
   end

   function button:SetOn(isOn)
      self.Back:SetColorTexture(unpack(isOn and ns.STYLE.accent or ns.STYLE.control))
   end

   return button
end

---The colour of a change: gained, lost, or none.
---@param change number
---@return table color
function ns.UI.ChangeColor(change)
   if change == 0 then
      return ns.STYLE.text
   end
   return change > 0 and ns.STYLE.gain or ns.STYLE.loss
end

---Lets a frame be dragged by a handle and keeps its place in a saved table.
---@param frame Frame
---@param handle Frame
---@param saved table
function ns.UI.MakeMovable(frame, handle, saved)
   frame:SetMovable(true)
   frame:SetClampedToScreen(true)
   handle:EnableMouse(true)
   handle:RegisterForDrag("LeftButton")
   handle:SetScript("OnDragStart", function()
      frame:StartMoving()
   end)
   handle:SetScript("OnDragStop", function()
      frame:StopMovingOrSizing()
      ns.UI.SavePlace(frame, saved)
   end)
end

---Saves where a frame's top left corner is, from the bottom left of the screen.
---@param frame Frame
---@param saved table
function ns.UI.SavePlace(frame, saved)
   saved.left, saved.top = frame:GetLeft(), frame:GetTop()
end

---Puts a frame at its saved place, or at the screen's centre.
---@param frame Frame
---@param saved table
function ns.UI.RestorePlace(frame, saved)
   frame:ClearAllPoints()
   if saved.left and saved.top then
      frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.left, saved.top)
   else
      frame:SetPoint("CENTER")
   end
end
