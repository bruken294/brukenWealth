--------------------------------------------------------
--
--  Module Name:       Window.lua
--
--
--  Addon:             BrukenWealth
--  Author:            Bruken
--
--
--  Module Purpose:
--      The window: the total and its parts, the graph, and every
--      item owned with its counts, prices and how long ago the
--      auction price was seen. It draws only while it shows.
--
--------------------------------------------------------

local ADDON_NAME, ns = ...

--------------------------------------------------------
-- Upvalues:
--------------------------------------------------------

local ipairs, unpack = ipairs, unpack
local floor, max, min = math.floor, math.max, math.min
local format, sort = string.format, table.sort

local CreateFrame = CreateFrame
local GameTooltip = GameTooltip
local time        = time

--------------------------------------------------------
-- Local Defines:
--------------------------------------------------------

local FRAME_NAME = "BrukenWealthWindow"

local WIDTH, HEIGHT           = 940, 680
local MIN_WIDTH, MIN_HEIGHT   = 900, 480
local MAX_WIDTH, MAX_HEIGHT   = 1500, 1300
local SCREEN_MARGIN           = 40     -- Left free above and below on a small screen.
local PAD            = 16
local HEADER_HEIGHT  = 40
local SUMMARY_HEIGHT = 74
local CHART_HEIGHT   = 222             -- The box around the graph and its buttons.
local CHART_PAD      = 10
local TOOLBAR_HEIGHT = 48
local BUTTON_HEIGHT  = 28
local BUTTON_GAP     = 4
local TITLE_ROW      = 28
local ROW_HEIGHT     = 32
local FOOTER_HEIGHT  = 30
local ICON_SIZE      = 24
local ICON_CROP      = 0.08
local CELL_PAD       = 10
local SCROLL_WIDTH   = 8
local THUMB_HEIGHT   = 40
local WHEEL_ROWS     = 3
local GRIP_SIZE      = 16
local SEARCH_WIDTH   = 200
local STAT_GAP       = 26
local ARROW_SIZE     = 12

local FONT_TITLE, FONT_TOTAL, FONT_GAIN = 18, 32, 16
local FONT_STAT, FONT_TEXT, FONT_SMALL  = 16, 14, 12

local ARROW_DOWN = "Interface\\Buttons\\Arrow-Down-Up"
local ARROW_UP   = "Interface\\Buttons\\Arrow-Up-Up"
local GRIP       = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up"

local MINUTE, HOUR, DAY = 60, 3600, 86400
local FRESH_DAYS = 2                   -- A price up to this old is as good as new.
local AGING_DAYS = 7                   -- Past this it is old.
local NO_AGE     = 10000               -- Sorts as older than every known age.

-- The table's columns: the row field each sorts by, its title and its share of the width.
local COLUMNS = {
   { key = "name",   title = "Item",         share = 0.27 },
   { key = "bags",   title = "Bags",         share = 0.08 },
   { key = "bank",   title = "Bank",         share = 0.08 },
   { key = "ah",     title = "Auction each", share = 0.15 },
   { key = "age",    title = "Price seen",   share = 0.14 },
   { key = "sell",   title = "Vendor each",  share = 0.13 },
   { key = "worth",  title = "Total",        share = 0.15 },
}

local PLACES = { { "all", "All" }, { "bags", "Bags" }, { "bank", "Bank" } }

local TEXT_WAITING    = "Reading your bags..."
local TEXT_NO_MATCH   = "No items match."
local TEXT_NO_ITEMS   = "Nothing here can go on the auction house."
local TEXT_NO_BANK    = "Open your bank once to count what is in it."
local TEXT_NO_ADDON   = "Auctionator is not loaded: prices may be missing or old"
local TEXT_RULE       = "Soulbound items left out, unpriced items at vendor price"

--------------------------------------------------------
-- Local Variables:
--------------------------------------------------------

local window
local rows = {}                        -- The row frames, as many as fit.
local items = {}                       -- The items listed, filtered and sorted.
local offset = 0                       -- Items scrolled past.
local isDaily, isTotal = false, false
local place, searchText = "all", ""
local sortKey, isDescending = "worth", true

--------------------------------------------------------
-- Local Functions:
--------------------------------------------------------

---How long ago, in words.
local function Ago(seconds)
   if seconds < MINUTE then
      return "just now"
   elseif seconds < HOUR then
      return format("%dm ago", seconds / MINUTE)
   elseif seconds < DAY then
      return format("%dh ago", seconds / HOUR)
   end
   return format("%dd ago", seconds / DAY)
end

---An auction price's age in words and its colour.
local function AgeText(row)
   if not row.ah then
      return "-", ns.STYLE.dim
   elseif not row.age then
      return "Unknown", ns.STYLE.loss
   end
   local text = (row.age <= 0 and "Today") or (row.age == 1 and "1 day ago")
      or format("%d days ago", row.age)
   if row.age <= FRESH_DAYS then
      return text, ns.STYLE.gain
   end
   return text, row.age <= AGING_DAYS and ns.STYLE.aging or ns.STYLE.loss
end

---The value a row sorts by.
local function SortValue(row)
   if sortKey == "name" then
      return row.name:lower()
   elseif sortKey == "age" then
      return row.age or (row.ah and NO_AGE or -1)
   end
   return row[sortKey] or 0
end

local function IsBefore(a, b)
   local valueA, valueB = SortValue(a), SortValue(b)
   if valueA == valueB then
      return a.name < b.name
   end
   if isDescending then
      return valueA > valueB
   end
   return valueA < valueB
end

---The game's tooltip for an item, to which Auctionator adds its prices, and what we count.
local function ShowRowTip(frame)
   local row = frame.item
   if not row then
      return
   end
   GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
   GameTooltip:SetHyperlink(row.link)
   GameTooltip:AddLine(" ")
   GameTooltip:AddDoubleLine("Bags / bank", format("%d / %d", row.bags, row.bank),
      nil, nil, nil, 1, 1, 1)
   GameTooltip:AddDoubleLine("Total", ns.Money(row.worth))
   if row.ah then
      local text, color = AgeText(row)
      GameTooltip:AddDoubleLine("Auction price seen", text, nil, nil, nil, unpack(color, 1, 3))
      if not row.isExact then
         GameTooltip:AddLine("Estimate: the price of this item without its suffix.", 1, 1, 1, true)
      end
   end
   GameTooltip:Show()
end

------------------------------------------------------------------------------
--  Function Name:   PlaceColumns
------------------------------------------------------------------------------
---Lays a row's cells, or the titles, across a width. The first is on the left,
---the rest end at their column's right side.
---@param cells table[]
---@param width number
local function PlaceColumns(cells, width)
   local left = 0
   for index, column in ipairs(COLUMNS) do
      local cell, cellWidth = cells[index], column.share * width
      cell:ClearAllPoints()
      if index == 1 then
         cell:SetPoint("LEFT", cell.indent or CELL_PAD, 0)
         cell:SetWidth(cellWidth - (cell.indent or CELL_PAD))
      else
         cell:SetPoint("LEFT", left, 0)
         cell:SetWidth(cellWidth - CELL_PAD)
      end
      left = left + cellWidth
   end
end

---Makes one row of the table.
local function CreateRow(index)
   local row = CreateFrame("Button", nil, window.List)
   row:SetHeight(ROW_HEIGHT)
   row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
   row:SetPoint("TOPRIGHT", 0, -(index - 1) * ROW_HEIGHT)
   row.Stripe = ns.UI.Fill(row, "BACKGROUND", ns.STYLE.stripe)
   row.Stripe:SetAllPoints()
   ns.UI.Fill(row, "HIGHLIGHT", ns.STYLE.hover):SetAllPoints()
   row.Icon = row:CreateTexture(nil, "ARTWORK")
   row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
   row.Icon:SetPoint("LEFT", CELL_PAD, 0)
   row.Icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
   row.Cells = {}
   for column = 1, #COLUMNS do
      row.Cells[column] = ns.UI.Text(row, FONT_TEXT, nil, column > 1 and "RIGHT" or "LEFT")
   end
   row.Cells[1].indent = CELL_PAD + ICON_SIZE + CELL_PAD
   row:SetScript("OnEnter", ShowRowTip)
   row:SetScript("OnLeave", function()
      GameTooltip:Hide()
   end)
   row:SetScript("OnClick", function(self)
      if self.item then
         HandleModifiedItemClick(self.item.link)
      end
   end)
   rows[index] = row
   return row
end

---Writes one item into a row.
local function FillRow(row, item, isEven)
   row.item = item
   row.Stripe:SetShown(isEven)
   row.Icon:SetTexture(item.icon)
   local name, bags, bank, auction, age, vendor, total = unpack(row.Cells)
   local color = ITEM_QUALITY_COLORS[item.quality or 1] or ITEM_QUALITY_COLORS[1]
   name:SetText(item.name)
   name:SetTextColor(color.r, color.g, color.b)
   bags:SetText(item.bags > 0 and item.bags or "-")
   bank:SetText(item.bank > 0 and item.bank or "-")
   -- A bank that is closed is as it was last seen, and says so in grey.
   bank:SetTextColor(unpack(ns.IsBankOpen() and ns.STYLE.text or ns.STYLE.dim))
   auction:SetText(item.ah and (item.isExact and "" or "~ ") .. ns.Money(item.ah) or "No price")
   vendor:SetText(item.sell > 0 and ns.Money(item.sell) or "No price")
   total:SetText(ns.Money(item.worth))
   local ageText, ageColor = AgeText(item)
   age:SetText(ageText)
   age:SetTextColor(unpack(ageColor))
end

------------------------------------------------------------------------------
--  Function Name:   ShowRows
------------------------------------------------------------------------------
---Shows the items at the scroll position in as many rows as fit.
local function ShowRows()
   local width = window.List:GetWidth()
   local fitting = max(0, floor(window.List:GetHeight() / ROW_HEIGHT))
   local furthest = max(0, #items - fitting)
   offset = max(0, min(offset, furthest))

   for index = 1, max(fitting, #rows) do
      local item = index <= fitting and items[offset + index]
      if item then
         local row = rows[index] or CreateRow(index)
         PlaceColumns(row.Cells, width)
         FillRow(row, item, (offset + index) % 2 == 0)
         row:Show()
      elseif rows[index] then
         rows[index].item = nil
         rows[index]:Hide()
      end
   end

   window.Scroll:SetMinMaxValues(0, furthest)
   window.Scroll:SetValue(offset)
   window.Scroll:SetShown(furthest > 0)
end

---Remakes the list for the place, search and sorting chosen, and counts its old prices.
local function ListItems()
   local all = ns.Ledger.Items(place)
   local search = searchText:lower()
   local oldCount = 0
   items = {}
   for _, item in ipairs(all) do
      if item.name:lower():find(search, 1, true) then
         items[#items + 1] = item
      end
      if item.ah and (item.age or NO_AGE) > AGING_DAYS then
         oldCount = oldCount + 1
      end
   end
   sort(items, IsBefore)

   local message = ""
   if not ns.Ledger.HasData() then
      message = TEXT_WAITING
   elseif #items == 0 then
      message = (#all > 0 and TEXT_NO_MATCH)
         or (place == "bank" and not ns.CharEntry().bank and TEXT_NO_BANK) or TEXT_NO_ITEMS
   end
   window.Message:SetText(message)

   local note = "All auction prices seen in the last " .. AGING_DAYS .. " days"
   if not ns.Prices.HasAuctionator() then
      note = TEXT_NO_ADDON
   elseif oldCount > 0 then
      note = format("%d auction price%s older than %d days: scan again in Auctionator",
         oldCount, oldCount == 1 and "" or "s", AGING_DAYS)
   end
   window.Note:SetText(note)
end

---Writes the totals across the top.
local function ShowTotals(change)
   local totals = ns.Ledger.Totals()
   window.Total:SetText(ns.Money(totals.total))
   window.TotalLabel:SetText(totals.bankAt and "Coin, bags and bank" or "Coin and bags")
   window.Gain:SetText(ns.SignedMoney(change))
   window.Gain:SetTextColor(unpack(ns.UI.ChangeColor(change)))
   window.GainLabel:SetText(isDaily and "in 14 days" or "in 24 hours")

   local isOpen = ns.IsBankOpen()
   local bankLabel, bankWorth = "Bank", ns.Money(totals.bank)
   if not totals.bankAt then
      bankWorth = "Not seen yet"
   elseif not isOpen then
      bankLabel = "Bank, seen " .. Ago(time() - totals.bankAt)
   end
   local stats = {
      { "Coin", ns.Money(totals.coin) }, { "Bags", ns.Money(totals.bags) },
      { bankLabel, bankWorth }, { "Items to vendor", ns.Money(totals.vendor) },
   }
   for index, stat in ipairs(window.Stats) do
      stat.Label:SetText(stats[index][1])
      stat.Value:SetText(stats[index][2])
      stat:SetWidth(max(stat.Label:GetStringWidth(), stat.Value:GetStringWidth()))
   end
end

---Marks the chosen buttons and the sorted column.
local function ShowChoices()
   window.GainButton:SetOn(not isTotal)
   window.TotalButton:SetOn(isTotal)
   window.HourButton:SetOn(not isDaily)
   window.DayButton:SetOn(isDaily)
   for _, button in ipairs(window.PlaceButtons) do
      button:SetOn(button.place == place)
   end
   for index, column in ipairs(COLUMNS) do
      local title = window.Titles[index]
      local isSorted = column.key == sortKey
      title.Label:SetTextColor(unpack(isSorted and ns.STYLE.total or ns.STYLE.dim))
      title.Arrow:SetShown(isSorted)
      title.Arrow:SetTexture(isDescending and ARROW_DOWN or ARROW_UP)
   end
end

------------------------------------------------------------------------------
--  Function Name:   Refresh
------------------------------------------------------------------------------
---Draws the whole window again, when it shows.
local function Refresh()
   if not window or not window:IsShown() then
      return
   end
   local points, change = ns.Ledger.Series(isDaily)
   ShowChoices()
   ShowTotals(change)
   window.Chart:Draw(points, isTotal)
   PlaceColumns(window.Titles, window.List:GetWidth())
   ListItems()
   ShowRows()
end

---Folds the window to the small bar.
local function Fold()
   window:Hide()
   ns.MiniBar.SetShown(true)
end

--------------------------------------------------------
-- Building the window:
--------------------------------------------------------

---The title bar: drag it to move the window.
local function CreateHeader(frame)
   local header = CreateFrame("Frame", nil, frame)
   header:SetPoint("TOPLEFT", 1, -1)
   header:SetPoint("TOPRIGHT", -1, -1)
   header:SetHeight(HEADER_HEIGHT)
   ns.UI.Fill(header, "BACKGROUND", ns.STYLE.header):SetAllPoints()
   ns.UI.MakeMovable(frame, header, ns.DB().window)

   local title = ns.UI.Text(header, FONT_TITLE)
   title:SetPoint("LEFT", PAD, 0)
   title:SetText("Bruken Wealth")

   local close = ns.UI.Button(header, BUTTON_HEIGHT, function()
      frame:Hide()
   end)
   close:SetLabel("Close")
   close:SetPoint("RIGHT", -6, 0)
   local fold = ns.UI.Button(header, BUTTON_HEIGHT, Fold)
   fold:SetLabel("Small bar")
   fold:SetPoint("RIGHT", close, "LEFT", -BUTTON_GAP, 0)
end

---The total on the left and its parts on the right.
local function CreateSummary(frame)
   frame.TotalLabel = ns.UI.Text(frame, FONT_TEXT, ns.STYLE.dim)
   frame.TotalLabel:SetPoint("TOPLEFT", PAD, -HEADER_HEIGHT - 12)
   frame.Total = ns.UI.Text(frame, FONT_TOTAL)
   frame.Total:SetPoint("TOPLEFT", frame.TotalLabel, "BOTTOMLEFT", 0, -2)
   frame.Gain = ns.UI.Text(frame, FONT_GAIN)
   frame.Gain:SetPoint("BOTTOMLEFT", frame.Total, "BOTTOMRIGHT", 12, 4)
   frame.GainLabel = ns.UI.Text(frame, FONT_TEXT, ns.STYLE.dim)
   frame.GainLabel:SetPoint("LEFT", frame.Gain, "RIGHT", 6, 0)

   frame.Stats = {}
   local statCount = 4
   for index = statCount, 1, -1 do
      local stat = CreateFrame("Frame", nil, frame)
      stat:SetHeight(38)
      if index == statCount then
         stat:SetPoint("TOPRIGHT", -PAD, -HEADER_HEIGHT - 20)
      else
         stat:SetPoint("TOPRIGHT", frame.Stats[index + 1], "TOPLEFT", -STAT_GAP, 0)
      end
      stat.Label = ns.UI.Text(stat, FONT_SMALL, ns.STYLE.dim)
      stat.Label:SetPoint("TOPLEFT")
      stat.Value = ns.UI.Text(stat, FONT_STAT)
      stat.Value:SetPoint("TOPLEFT", 0, -17)
      frame.Stats[index] = stat
   end
end

---The box with the graph and the buttons that choose what it shows.
local function CreateChartBox(frame)
   local box = CreateFrame("Frame", nil, frame)
   box:SetPoint("TOPLEFT", PAD, -HEADER_HEIGHT - SUMMARY_HEIGHT)
   box:SetPoint("TOPRIGHT", -PAD, -HEADER_HEIGHT - SUMMARY_HEIGHT)
   box:SetHeight(CHART_HEIGHT)
   ns.UI.Panel(box, ns.STYLE.box)

   local function Choice(label, Choose)
      local button = ns.UI.Button(box, BUTTON_HEIGHT, function()
         Choose()
         Refresh()
      end)
      button:SetLabel(label)
      return button
   end
   frame.GainButton = Choice("Gain / loss", function() isTotal = false end)
   frame.GainButton:SetPoint("TOPLEFT", CHART_PAD, -CHART_PAD)
   frame.TotalButton = Choice("Total", function() isTotal = true end)
   frame.TotalButton:SetPoint("LEFT", frame.GainButton, "RIGHT", BUTTON_GAP, 0)
   frame.DayButton = Choice("Daily", function() isDaily = true end)
   frame.DayButton:SetPoint("TOPRIGHT", -CHART_PAD, -CHART_PAD)
   frame.HourButton = Choice("Hourly", function() isDaily = false end)
   frame.HourButton:SetPoint("RIGHT", frame.DayButton, "LEFT", -BUTTON_GAP, 0)

   frame.Chart = ns.UI.Chart(box)
   frame.Chart:SetPoint("TOPLEFT", CHART_PAD, -2 * CHART_PAD - BUTTON_HEIGHT)
   frame.Chart:SetPoint("BOTTOMRIGHT", -CHART_PAD, CHART_PAD - 4)
end

---The row above the table: whose items, and the search box.
local function CreateToolbar(frame, top)
   frame.PlaceButtons = {}
   for index, choice in ipairs(PLACES) do
      local button = ns.UI.Button(frame, BUTTON_HEIGHT, function(self)
         place, offset = self.place, 0
         Refresh()
      end)
      button.place = choice[1]
      button:SetLabel(choice[2])
      if index == 1 then
         button:SetPoint("TOPLEFT", PAD, -top - CHART_PAD)
      else
         button:SetPoint("LEFT", frame.PlaceButtons[index - 1], "RIGHT", BUTTON_GAP, 0)
      end
      frame.PlaceButtons[index] = button
   end

   local search = CreateFrame("EditBox", nil, frame)
   search:SetSize(SEARCH_WIDTH, BUTTON_HEIGHT)
   search:SetPoint("TOPRIGHT", -PAD, -top - CHART_PAD)
   search:SetAutoFocus(false)
   search:SetFont(ns.MEDIA .. "Fonts\\AtkinsonHyperlegible-Bold.ttf", FONT_TEXT, "")
   search:SetTextInsets(CELL_PAD, CELL_PAD, 0, 0)
   ns.UI.Panel(search, ns.STYLE.header)
   local hint = ns.UI.Text(search, FONT_TEXT, ns.STYLE.dim)
   hint:SetPoint("LEFT", CELL_PAD, 0)
   hint:SetText("Search items")
   search:SetScript("OnTextChanged", function(self)
      searchText, offset = self:GetText(), 0
      hint:SetShown(searchText == "")
      Refresh()
   end)
   search:SetScript("OnEscapePressed", function(self)
      self:SetText("")
      self:ClearFocus()
   end)
   search:SetScript("OnEnterPressed", search.ClearFocus)
end

---The table: titles that sort it, the rows' area and its scroll bar.
local function CreateTable(frame, top)
   local titles = CreateFrame("Frame", nil, frame)
   titles:SetPoint("TOPLEFT", PAD, -top)
   titles:SetPoint("TOPRIGHT", -PAD - SCROLL_WIDTH, -top)
   titles:SetHeight(TITLE_ROW)
   ns.UI.Fill(titles, "BACKGROUND", ns.STYLE.control):SetAllPoints()

   frame.Titles = {}
   for index, column in ipairs(COLUMNS) do
      local title = CreateFrame("Button", nil, titles)
      title:SetHeight(TITLE_ROW)
      title.Label = ns.UI.Text(title, FONT_SMALL, ns.STYLE.dim)
      title.Label:SetPoint(index == 1 and "LEFT" or "RIGHT")
      title.Label:SetText(column.title)
      title.Arrow = title:CreateTexture(nil, "ARTWORK")
      title.Arrow:SetSize(ARROW_SIZE, ARROW_SIZE)
      if index == 1 then
         title.Arrow:SetPoint("LEFT", title.Label, "RIGHT", 2, 0)
      else
         title.Arrow:SetPoint("RIGHT", title.Label, "LEFT", -2, 0)
      end
      title:SetScript("OnClick", function()
         -- Names start from A and ages from the oldest; numbers from the largest.
         isDescending = sortKey ~= column.key and column.key ~= "name"
            or sortKey == column.key and not isDescending
         sortKey, offset = column.key, 0
         Refresh()
      end)
      frame.Titles[index] = title
   end

   frame.List = CreateFrame("Frame", nil, frame)
   frame.List:SetPoint("TOPLEFT", titles, "BOTTOMLEFT")
   frame.List:SetPoint("BOTTOMRIGHT", -PAD - SCROLL_WIDTH, FOOTER_HEIGHT)
   frame.List:EnableMouseWheel(true)
   frame.List:SetScript("OnMouseWheel", function(_, delta)
      offset = offset - delta * WHEEL_ROWS
      ShowRows()
   end)
   frame.Message = ns.UI.Text(frame.List, FONT_TEXT, ns.STYLE.dim)
   frame.Message:SetPoint("TOPLEFT", CELL_PAD, -CELL_PAD)

   local scroll = CreateFrame("Slider", nil, frame)
   scroll:SetOrientation("VERTICAL")
   scroll:SetPoint("TOPLEFT", frame.List, "TOPRIGHT", 2, 0)
   scroll:SetPoint("BOTTOMLEFT", frame.List, "BOTTOMRIGHT", 2, 0)
   scroll:SetWidth(SCROLL_WIDTH - 2)
   scroll:SetValueStep(1)
   scroll:SetObeyStepOnDrag(true)
   ns.UI.Fill(scroll, "BACKGROUND", ns.STYLE.line):SetAllPoints()
   local thumb = ns.UI.Fill(scroll, "ARTWORK", ns.STYLE.dim)
   thumb:SetSize(SCROLL_WIDTH - 2, THUMB_HEIGHT)
   scroll:SetThumbTexture(thumb)
   scroll:SetScript("OnValueChanged", function(_, value, isByUser)
      if isByUser then
         offset = floor(value + 0.5)
         ShowRows()
      end
   end)
   frame.Scroll = scroll
end

---The notes at the bottom and the corner that resizes the window.
local function CreateFooter(frame)
   frame.Note = ns.UI.Text(frame, FONT_SMALL, ns.STYLE.dim)
   frame.Note:SetPoint("BOTTOMLEFT", PAD, 9)
   local rule = ns.UI.Text(frame, FONT_SMALL, ns.STYLE.dim, "RIGHT")
   rule:SetPoint("BOTTOMRIGHT", -PAD - GRIP_SIZE, 9)
   rule:SetText(TEXT_RULE)

   local grip = CreateFrame("Button", nil, frame)
   grip:SetSize(GRIP_SIZE, GRIP_SIZE)
   grip:SetPoint("BOTTOMRIGHT", -2, 2)
   grip:SetNormalTexture(GRIP)
   grip:SetScript("OnMouseDown", function()
      frame:StartSizing("BOTTOMRIGHT")
   end)
   grip:SetScript("OnMouseUp", function()
      frame:StopMovingOrSizing()
      local saved = ns.DB().window
      saved.width, saved.height = frame:GetSize()
      ns.UI.SavePlace(frame, saved)
   end)
end

------------------------------------------------------------------------------
--  Function Name:   CreateWindow
------------------------------------------------------------------------------
---Builds the window, hidden, at its saved place and size.
local function CreateWindow()
   local saved = ns.DB().window
   local frame = CreateFrame("Frame", FRAME_NAME, UIParent)
   frame:Hide()
   window = frame
   frame:SetSize(saved.width or WIDTH,
      saved.height or max(MIN_HEIGHT, min(HEIGHT, UIParent:GetHeight() - 2 * SCREEN_MARGIN)))
   frame:SetFrameStrata("HIGH")
   frame:SetToplevel(true)
   frame:EnableMouse(true)
   frame:SetResizable(true)
   frame:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
   ns.UI.Panel(frame, ns.STYLE.back)
   ns.UI.RestorePlace(frame, saved)
   UISpecialFrames[#UISpecialFrames + 1] = FRAME_NAME

   local toolbarTop = HEADER_HEIGHT + SUMMARY_HEIGHT + CHART_HEIGHT
   CreateHeader(frame)
   CreateSummary(frame)
   CreateChartBox(frame)
   CreateTable(frame, toolbarTop + TOOLBAR_HEIGHT)
   CreateToolbar(frame, toolbarTop)
   CreateFooter(frame)

   frame:SetScript("OnShow", Refresh)
   frame:SetScript("OnSizeChanged", Refresh)
end

--------------------------------------------------------
-- Global Functions:
--------------------------------------------------------

ns.Window = {}

---Opens the window, or closes it when it shows.
function ns.Window.Toggle()
   if not window then
      CreateWindow()
   end
   if window:IsShown() then
      window:Hide()
   else
      window:Show()
   end
end

--------------------------------------------------------
-- Initialization:
--------------------------------------------------------

ns.OnChange(Refresh)
