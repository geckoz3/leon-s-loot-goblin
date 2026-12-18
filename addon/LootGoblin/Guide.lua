-- Leon's Loot Goblin: the feature guide (the Guide page). Every feature, grouped by page in the sidebar's order, a line
-- or two each. A pull request that adds, renames, moves or removes a feature updates its entry here, in the same
-- plain words as the changelog.
local _, NS = ...
NS = NS or {}

-- {area, note, {{name, what it does}, ...}}. (2.2.1) Getting started first, then the window, then the pages in the
-- sidebar's order; the Guide page lists the areas on its left and shows one at a time.
NS.GUIDE = {
  {"Getting started", "Five steps from your first auction house visit to your first sale.", {
    {"1. Open the auction house", "Talk to an auctioneer. Loot Goblin opens in place of the game's window, on Browse. Game window in the header brings the game's back."},
    {"2. Full scan", "Click Full scan (top right). It reads every auction and prices every item; the game allows one every 15 minutes. Prices settle over a few days of scans."},
    {"3. Sell your bags", "Right-click an item in your bags (or open Sell and pick one): it checks the price now and fills in 1 copper under the lowest seller. Max posts all of it. Post, then the next item."},
    {"4. Buy bargains", "Deals lists listings well under their price after a full scan. Browse searches anything. Buy shows the total, Confirm spends it."},
    {"5. Count your gold", "Open your mailbox after sales: the Ledger records them, and the Overview adds up your last 7 days."},
  }},
  {"Window and scans", "Is the auction house when you open one, or opens anywhere with /goblin.", {
    {"Take over", "Opening the auction house opens Loot Goblin in place of the game's window, on Browse. Closing it closes the auction house."},
    {"Game window", "In the header at the auction house: the game's own window back, with Loot Goblin beside it. Take over switches back."},
    {"Full scan", "Every auction at once, about once every 15 minutes (the game's limit). Sets market prices and finds deals, then checks stackable goods' prices each with a quick scan."},
    {"Quick scan", "The lowest price of everything listed. Any time; fills in days a full scan hasn't."},
    {"Status line", "What the scanner is doing, the bar while it reads, and when the next full scan is allowed."},
    {"Move it", "Drag the header. /goblin reset puts it back in the middle. Escape closes it."},
  }},
  {"Browse", "Loot Goblin's own Buy tab.", {
    {"Search", "Type a name (or nothing, for everything), pick a category, press Search or Enter. More results loads the next page. The x at the right of the box clears the search and its results."},
    {"Categories", "Each category with a + opens its subcategories (Armor > Cloth, Trade goods > Herbs...). The game's own list when it has one."},
    {"Quality", "Click a quality to show or hide it; Shift-click one for only it. The search asks the game for just those."},
    {"Sort", "Click Item, iLvl, Lowest, Up or Value to sort the results by it; click again to turn it round. iLvl sorts highest first, with items that have no item level last."},
    {"Item level", "The iLvl column shows gear's item level (blank for reagents, trade goods and the rest). Type a min, a max or both beside the qualities to keep only gear of those levels; it filters the results on screen at once, with no new search. Empty boxes: no limit."},
    {"Suffixes", "Search \"of the Owl\" for every item with that suffix, or \"Bands of the Owl\" for one. Results show full names."},
    {"Shift-click", "Shift-click an item (bags, chat, loot) while Browse is open: it searches for it and opens its listings. Works on Database and Charts too."},
    {"Results", "Each item's item level (gear), lowest price, how many are up, and that price as a share of its Snatch at: 100% or under is a buy that resells at a good profit."},
    {"Listings", "Pick an item for its listings now, cheapest first; yours are marked."},
    {"Refresh", "Refresh beside More results runs the same search again for the prices and counts up now; the item you picked stays picked. Refresh over the listings looks up the picked item's listings again and keeps what you picked where it's still up. Both grey out while the auction house is still answering the last search, and their tooltips say how old what's on screen is."},
    {"Buy", "Stackable goods: type how many, Buy shows the exact total, Confirm buys. Gear: pick an auction, Buy, Confirm."},
    {"Several at once", "Shift-click a listing to pick every one from the cheapest up to it; Ctrl-click adds or removes one. Stackable goods buy all of them in one go; gear takes one Confirm click per auction (the game buys one per click)."},
  }},
  {"Overview", "The state of this auction house.", {
    {"This auction house", "Your realm and faction, how many items have a price, and when you last scanned."},
    {"Movers", "Items whose market price moved most: the last 3 days against the 11 before, with 14 days as small bars."},
    {"Last 7 days", "Sales after the cut, buys, deposits and what came back unsold, from the Ledger."},
  }},
  {"Deals", "Bargains from your last full scan.", {
    {"Item level", "The iLvl column shows each deal's item level when it's gear."},
    {"Under value", "Listings at or under your deal line (Settings) of their Goblin worth (at or under Snatch at) that make money after the cut."},
    {"Disenchant", "Gear listed at or under your deal line of what it disenchants into, after the cut."},
    {"Vendor flips", "Listings a vendor pays more for than they cost, by the game's own vendor price (the one on the item's tooltip), saved from the game. An item whose price the game hasn't given yet shows once it has."},
    {"Buy", "Pick a deal, click Buy: it checks the price now. Click Confirm to buy. A price that went up shows in red first."},
    {"Find", "Searches for the item on Browse (or in the game's Buy tab, when Loot Goblin sits beside it)."},
  }},
  {"Sell", "Post what's in your bags at the right price.", {
    {"Posts at", "1 copper under the lowest other seller, never under your floor (a share of Goblin worth; then at your floor). A Goblin worth over 3 times the market is ignored."},
    {"Live check", "Picking an item looks up its listings now, so the price isn't from an old scan."},
    {"Post", "Posts it and picks the next item: click Post down the list to sell your bags."},
    {"Max", "Sets How many to every one of it in your bags."},
    {"Right-click", "At the auction house, right-click an item in your bags: Sell opens with it picked and its price checked."},
    {"Deposit", "The deposit and what you get after the auction house's cut, before you post."},
    {"In chat", "Each post says its fees (the deposit, back if it sells, and the 5% cut) and what you make if it sells. Each sale says what you'll get after the cut and your session's total. Settings turns it off."},
  }},
  {"My auctions", "Your auctions and who undercut them.", {
    {"Undercut", "Another seller asks less than you at your last scan."},
    {"Cancel next undercut", "Takes back the next undercut auction, one per click, to post again from Sell."},
  }},
  {"Ledger", "Your auction house history on this realm.", {
    {"Sold and Bought", "From the auction house's mail: open your mailbox to bring them in."},
    {"Posted, Expired, Cancelled", "What you posted here, and what came back."},
  }},
  {"Database", "Every item, built in or scanned.", {
    {"Search", "Type part of a name: every item in the built-in data, plus every suffix variant you've scanned. Empty: your priced items, most valuable first. The x at the right of the box empties it."},
    {"Sort", "Click Item, iLvl, Goblin worth or Lowest to sort the list by it; click again to turn it round. iLvl shows gear's item level."},
    {"Item card", "Its item level (gear), Snatch at and Goblin worth, lowest, listings, trend, vendor price and your sales."},
    {"Price history", "Lowest and market price over the last 30 days as lines; rest the mouse on a day for its numbers. Chart opens it on Charts."},
    {"Shift-click", "Shift-click an item while the Database is open (or its search box has the cursor) to show its card."},
    {"Disenchant", "What it turns into, the chance of each, and what that's worth at your prices."},
    {"Built-in data", "Names, levels, qualities and vendor prices of 33,000 items, known before any scan. Some of its vendor prices are wrong on Forever, so the game's own price is used once the game has given it."},
    {"Vendor prices", "Every vendor price the game reports is saved, so it's known after a reload even for items the game hasn't loaded. Loot Goblin asks the game for the rest in the background, a few at a time, after a scan and a few seconds after login. A price still from the built-in data says built-in."},
  }},
  {"Charts", "Prices over time, from your scans.", {
    {"An item", "Type a name, press Enter: its lowest and market price each day as lines, how many were listed as bars. The Database's Chart button opens one here. The x in the box clears it for another name."},
    {"A category, Whole market", "A price index: every item's price against its usual, 100 on the range's first day. 108 means 8% dearer."},
    {"Your gold", "Sales after the cut (green) and buys (red) as bars, each day or hour. The line above sums them: sold, bought, net and your best seller. Rest the mouse on a day for what was sold and bought; the list below has every item's sold, bought and net, and clicking one charts its price."},
    {"Shift-click", "Shift-click an item while Charts is open to chart it."},
    {"Range and numbers", "24 hours, 7, 14, 30 or 90 days (prices are kept 90 days). Rest the mouse on a day for its numbers."},
    {"24 hours", "Today hour by hour: each hour you scanned is a point (the latest scan that hour), so one day of scans already draws a line."},
  }},
  {"Tooltips", "Prices on every item tooltip.", {
    {"Goblin worth", "What the item really sells for: post near it. Two full scans up to 4 hours apart show what sold: a listing that's gone with nothing cheaper left behind it. Your own sales count too. With 3 sales or more in 14 days it's the middle of them; with fewer, the middle of each day's lowest normal price."},
    {"Snatch at", "Buy it at or under this and resell at Goblin worth for a good profit after the 5% cut. It's your deal line (Settings) of Goblin worth: at 80%, about 19% profit."},
    {"Rough, days old", "A price from one day of scans or under 3 listings says rough; one whose newest scan is over 3 days old says how old. Days with more listings count more, quick scans half."},
    {"Random suffixes", "Gear like Bandit Cinch of the Monkey has its own price per suffix. With none yet, the tooltip shows every variant's, marked any suffix."},
    {"Item level", "Gear's item level, first, when the game's own tooltip doesn't show one already."},
    {"Lowest now", "The lowest other seller at your last scan, and how long ago."},
    {"Listed, Trend, Vendor", "How many are up, how the price moved this week, and what a vendor pays: the game's own price, or the built-in data's marked built-in until the game has given it."},
    {"Disenchant", "What the item's disenchant results are worth at your prices, for uncommon, rare and epic gear."},
    {"Your sales", "How many you've sold and for how much each, and how many came back."},
    {"Shift", "Hold Shift on a stack in your bags for the whole stack's worth."},
  }},
  {"Settings", "How it sells, and how it looks.", {
    {"At the auction house", "Take over (Loot Goblin is the auction house), Beside it (the game's window with Loot Goblin on its right), or Off."},
    {"Undercut, Floor, Deal line, Duration", "How far under to post, the least you'll take, what counts as a deal, and how long auctions last."},
    {"Tooltip lines", "Turn each line on or off."},
    {"Posts and sales in chat", "A chat line for each post and each sale; off for none."},
    {"Theme", "The dropdown lists every theme, Classes and Places, with its picture; a big preview on mouse-over. Applies after Reload UI."},
    {"Picture and Game art", "The theme's game art behind the window, and how strongly it shows through the slate and cards: Off, Soft, Medium, Strong. Both change at once."},
    {"Edges", "Rounded or Square corners for the whole window: cards, buttons, lists and boxes. Shows after Reload UI."},
  }},
}
