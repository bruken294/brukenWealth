--------------------------------------------------------
--
--  Module Name:       Chart.lua
--
--
--  Addon:             BrukenWealth
--  Author:            Bruken
--
--
--  Module Purpose:
--      The graph: bars up and down for what was gained and lost
--      in each hour or day, or a line for the total. Pointing at
--      an hour or day tells its change and total.
--
--------------------------------------------------------

local ADDON_NAME, ns = ...

--------------------------------------------------------
-- Upvalues:
--------------------------------------------------------

local ipairs, unpack = ipairs, unpack
local ceil, floor, huge, log10, max, min =
   math.ceil, math.floor, math.huge, math.log10, math.max, math.min

local CreateFrame = CreateFrame
local GameTooltip = GameTooltip

--------------------------------------------------------
-- Local Defines:
--------------------------------------------------------

local AXIS_WIDTH   = 56                -- The money labels, left of the plot.
local AXIS_GAP     = 8
local LABEL_HEIGHT = 18                -- The times, below the plot.
local LABEL_WIDTH  = 52                -- Room one time label needs.
local TOP_PAD      = 6
local FONT_AXIS    = 11
local BAR_MAX      = 24
local BAR_GAP      = 6
local LINE_WIDTH   = 2
local DOT_SIZE     = 4
local TICK_STEPS   = 3                 -- Steps the scale aims for.
local STEP_SIZES   = { 1, 2, 5, 10 }
local SMALLEST_TOP = 10000             -- One gold: the scale of an empty graph.

--------------------------------------------------------
-- Local Functions:
--------------------------------------------------------

---The item at `index` of a list, made on first use, and shown.
local function Take(list, index, Make)
   local thing = list[index]
   if not thing then
      thing = Make()
      list[index] = thing
   end
   thing:Show()
   return thing
end

---Hides the items of a list from `first` on.
local function HideFrom(list, first)
   for index = first, #list do
      list[index]:Hide()
   end
end

---Tells the change and total of the hour or day pointed at.
local function ShowPointTip(hit)
   local point = hit.point
   GameTooltip:SetOwner(hit, "ANCHOR_RIGHT")
   GameTooltip:SetText(point.when)
   if point.gain == 0 then
      GameTooltip:AddLine("No change", 1, 1, 1)
   else
      local r, g, b = unpack(ns.UI.ChangeColor(point.gain))
      GameTooltip:AddLine(ns.SignedMoney(point.gain), r, g, b)
   end
   if point.total then
      GameTooltip:AddDoubleLine("Total", ns.Money(point.total))
   end
   GameTooltip:Show()
end

local function HideTip()
   GameTooltip:Hide()
end

--------------------------------------------------------
-- Global Functions:
--------------------------------------------------------

------------------------------------------------------------------------------
--  Function Name:   ns.NiceScale
------------------------------------------------------------------------------
---Round limits and a round step for a scale that holds both values.
---@param low number
---@param high number
---@return number low, number high, number step
function ns.NiceScale(low, high)
   if high <= low then
      low, high = min(low, 0), max(high, low + SMALLEST_TOP)
   end
   local raw = max((high - low) / TICK_STEPS, 1)
   local power = 10 ^ floor(log10(raw))
   local step = power * STEP_SIZES[#STEP_SIZES]
   for _, size in ipairs(STEP_SIZES) do
      if size * power >= raw then
         step = size * power
         break
      end
   end
   return floor(low / step) * step, ceil(high / step) * step, step
end

------------------------------------------------------------------------------
--  Function Name:   ns.UI.Chart
------------------------------------------------------------------------------
---Makes an empty graph; Draw fills it to its current size.
---@param parent Frame
---@return Frame chart
function ns.UI.Chart(parent)
   local chart = CreateFrame("Frame", nil, parent)
   local grid, gridLabels, bars, lines, dots, timeLabels, hits = {}, {}, {}, {}, {}, {}, {}

   local function MakeGrid() return ns.UI.Fill(chart, "BACKGROUND", ns.STYLE.line) end
   local function MakeGridLabel() return ns.UI.Text(chart, FONT_AXIS, ns.STYLE.dim, "RIGHT") end
   local function MakeBar() return chart:CreateTexture(nil, "ARTWORK") end
   local function MakeTime() return ns.UI.Text(chart, FONT_AXIS, ns.STYLE.dim, "CENTER") end
   local function MakeDot() return ns.UI.Fill(chart, "OVERLAY", ns.STYLE.total) end

   local function MakeLine()
      local line = chart:CreateLine(nil, "ARTWORK")
      line:SetColorTexture(unpack(ns.STYLE.total))
      line:SetThickness(LINE_WIDTH)
      return line
   end

   local function MakeHit()
      local hit = CreateFrame("Frame", nil, chart)
      hit.Hover = ns.UI.Fill(hit, "BACKGROUND", ns.STYLE.hover)
      hit.Hover:SetAllPoints()
      hit.Hover:Hide()
      hit:EnableMouse(true)
      hit:SetScript("OnEnter", function(self)
         self.Hover:Show()
         ShowPointTip(self)
      end)
      hit:SetScript("OnLeave", function(self)
         self.Hover:Hide()
         HideTip()
      end)
      return hit
   end

   ---Draws the points: bars of their gains, or a line of their totals.
   ---@param points table[] From ns.Ledger.Series.
   ---@param isTotal boolean
   function chart:Draw(points, isTotal)
      local plotWidth = self:GetWidth() - AXIS_WIDTH
      local plotHeight = self:GetHeight() - LABEL_HEIGHT - TOP_PAD
      if plotWidth <= 0 or plotHeight <= 0 then
         return
      end

      local low, high = huge, -huge
      for _, point in ipairs(points) do
         local value = isTotal and point.total or not isTotal and point.gain
         if value then
            low, high = min(low, value), max(high, value)
         end
      end
      if not isTotal or low > high then
         low, high = min(low, 0), max(high, 0)
      end
      local step
      low, high, step = ns.NiceScale(low, high)

      -- Heights are up from the plot's bottom.
      local function HeightOf(value)
         return (value - low) / (high - low) * plotHeight
      end

      local count = floor((high - low) / step + 0.5) + 1
      for index = 1, count do
         local value = low + (index - 1) * step
         local bottom = LABEL_HEIGHT + HeightOf(value)
         local rule = Take(grid, index, MakeGrid)
         rule:SetColorTexture(unpack(value == 0 and ns.STYLE.zero or ns.STYLE.line))
         rule:ClearAllPoints()
         rule:SetPoint("BOTTOMLEFT", AXIS_WIDTH, bottom)
         rule:SetPoint("BOTTOMRIGHT", 0, bottom)
         rule:SetHeight(1)
         local label = Take(gridLabels, index, MakeGridLabel)
         label:ClearAllPoints()
         label:SetPoint("RIGHT", self, "BOTTOMLEFT", AXIS_WIDTH - AXIS_GAP, bottom)
         label:SetText(ns.PlainMoney(value))
      end
      HideFrom(grid, count + 1)
      HideFrom(gridLabels, count + 1)

      local slot = plotWidth / #points
      local labelEvery = max(1, ceil(LABEL_WIDTH / slot))
      local barWidth = max(2, min(BAR_MAX, slot - BAR_GAP))
      local barCount, lineCount, dotCount, labelCount = 0, 0, 0, 0
      local lastX, lastY
      for index, point in ipairs(points) do
         local centre = AXIS_WIDTH + slot * (index - 0.5)

         if not isTotal and point.gain ~= 0 then
            barCount = barCount + 1
            local bar = Take(bars, barCount, MakeBar)
            local from = HeightOf(min(point.gain, 0))
            bar:SetColorTexture(unpack(ns.UI.ChangeColor(point.gain)))
            bar:ClearAllPoints()
            bar:SetPoint("BOTTOMLEFT", centre - barWidth / 2, LABEL_HEIGHT + from)
            bar:SetSize(barWidth, max(1, HeightOf(max(point.gain, 0)) - from))
         elseif isTotal and point.total then
            local y = LABEL_HEIGHT + HeightOf(point.total)
            dotCount = dotCount + 1
            local dot = Take(dots, dotCount, MakeDot)
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", self, "BOTTOMLEFT", centre, y)
            dot:SetSize(DOT_SIZE, DOT_SIZE)
            if lastX then
               lineCount = lineCount + 1
               local line = Take(lines, lineCount, MakeLine)
               line:SetStartPoint("BOTTOMLEFT", self, lastX, lastY)
               line:SetEndPoint("BOTTOMLEFT", self, centre, y)
            end
            lastX, lastY = centre, y
         end

         -- Counted from the newest, so the hour or day now always has its label.
         if (#points - index) % labelEvery == 0 then
            labelCount = labelCount + 1
            local label = Take(timeLabels, labelCount, MakeTime)
            label:ClearAllPoints()
            label:SetPoint("BOTTOM", self, "BOTTOMLEFT", centre, 0)
            label:SetText(point.label)
         end

         local hit = Take(hits, index, MakeHit)
         hit.point = point
         hit:ClearAllPoints()
         hit:SetPoint("BOTTOMLEFT", centre - slot / 2, LABEL_HEIGHT)
         hit:SetSize(slot, plotHeight)
      end
      HideFrom(bars, barCount + 1)
      HideFrom(lines, lineCount + 1)
      HideFrom(dots, dotCount + 1)
      HideFrom(timeLabels, labelCount + 1)
      HideFrom(hits, #points + 1)
   end

   return chart
end
