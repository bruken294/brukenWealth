# Bruken Wealth

An addon for WoW Forever that shows what your bags, bank and coin are worth, and how much gold you gained or lost each hour and day. Auction prices come from your own [Auctionator](https://www.curseforge.com/wow/addons/auctionator) scans.

**[Download Bruken Wealth 0.1.0](https://github.com/bruken294/brukenWealth/releases/download/v0.1.0/BrukenWealth-0.1.0.zip)**

![Bruken Wealth screenshot](docs/screenshot.png)

## What it shows

- **Your total**, with coin, bags and bank separately, and what the items would sell for at a vendor.
- **A graph** of gold gained or lost, or of your total, for the last 24 hours or the last 14 days.
- **Every item you could sell on the auction house**: how many are in your bags and bank, the auction price, the vendor price and the total. Click a column to sort, or search by name.
- **How old each auction price is.** Green is up to 2 days, yellow up to 7, red is older or unknown. A `~` marks an estimate: the price of the plain item, without its suffix (such as "of the Bear").
- **A small bar** with your total and the last 24 hours, for while you play.

## Install

1. Close the game.
2. Download [BrukenWealth-0.1.0.zip](https://github.com/bruken294/brukenWealth/releases/download/v0.1.0/BrukenWealth-0.1.0.zip). Don't use "Code > Download ZIP" or the "Source code" files: their folder has the wrong name and the addon won't load.
3. Unzip it into `World of Warcraft\_forever_\Interface\AddOns`, so that you have `AddOns\BrukenWealth\BrukenWealth.toc`.
4. Install Auctionator too. Bruken Wealth runs without it, but then has only vendor prices.

## Use

1. Scan the auction house with Auctionator.
2. Type `/wealth` to open or close the window.
3. Open your bank once so it gets counted. After that it is remembered, and still counts while it is closed.

Drag the title bar to move the window and the bottom right corner to resize it. **Small bar** folds it down: click the bar to open the window again, right-click it to put it away.

## How it counts

- Only your bags, your bank and your coin count, for each character separately. Mail and auctions do not, so listing an item shows as a loss until you collect the gold.
- Soulbound, quest and account bound items are left out.
- An item with no auction price counts at its vendor price.
- When an auction price changes, your total changes, but it is not shown as gold gained or lost.
- The graph starts on the day you install the addon.

## Credits

Made by Bruken. The font is Atkinson Hyperlegible, under the [SIL Open Font License](Media/Fonts/OFL.txt).
