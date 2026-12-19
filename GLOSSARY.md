# Glossary

The words the addon, its code, commits and our conversations use. Use these; don't invent synonyms.

- **Full scan**: every auction at once (`C_AuctionHouse.ReplicateItems`). Once every 15 minutes. Sets market prices
  and finds deals.
- **Quick scan**: an empty browse search, page by page. Each item's lowest price and how many are listed; no market
  price, no deals. Any time.
- **Live check**: one item's listings right now (`S.search`), when you pick it on Sell.
- **Listing / auction**: one auction. Its **unit price** is its buyout divided by how many it holds.
- **Lowest** (lowest other seller): the cheapest unit price not yours, at the last scan or live check.
- **Market price**: one day's price for an item (`P.market`): the lowest listing by other sellers, setting aside
  listings under half the median (deals and mistakes). Several scans in a day are averaged.
- **Goblin's haul** (2.17.1; Goblin worth in 2.15.0, Sell at in 2.13.0): what an item really sells for (`P.value`, also `P.sell`): the weighted median of the last 14
  days' **sales** when there are 3 or more, else the **asking price**. Each day back counts 0.8 of the day after.
  Replaced the single **Goblin value**; every old caller of `P.value` (Deals, the floor, disenchant value, the API's
  `GetPrice`) gets Goblin's haul. Never "price" alone.
- **Snatch at** (2.15.0; Buy at in 2.13.0, then the cheap-day price): the deal line (Settings, `dealPct`) of Goblin's
  haul (`P.buy`, `P.snatch`). Buying at or under it and reselling at Goblin's haul leaves a good profit after the cut.
- **Asking price**: the weighted median of the last 14 days' market prices (`P.calc(id).ask`). Days with more
  listings count more (up to 5 times), quick-scan-only days half; with 3 days or more, a day over 3 times or under a
  third of the usual is set aside.
- **Sale** (seen): a listing by someone else that's gone between two full scans up to 4 hours apart, with no cheaper
  listing of the item left up (`P.sales`, matched by seller, unit price and stack size); also your own sales from the
  Ledger (`P.sale`). Kept per day in `it.s`, 40 a day at most. The last full scan's listings are `realm.snap`.
- **Rough / stale**: a price resting on one day of scans or under 3 listings (and not on sales) is **rough**; one whose
  newest day is over 3 days old is **stale** (shown as "N days old").
- **Trend**: the last 3 days' average market price against the 11 before, in percent.
- **Movers**: the items with the biggest trends, up and down (Overview), each with a **sparkline** of 14 days.
- **Price index**: how a category's or the whole market's prices moved (Charts): each day, the median of every item's
  price against its own usual (its median over the range), 100 on the range's first day. 108 means 8% dearer.
  Needs 3 items with prices on 2 days or more. Never "average price".
- **History**: the daily records behind the charts, kept 90 days, plus one **point** an hour for the last 24 hours
  (`it.h`, the latest scan in each hour), for the 24 hours chart.
- **Deal**: a listing at or under the **deal line** (Settings, 70%) of its Goblin's haul that makes at least 50s after
  the cut; or a **vendor flip**: a listing a vendor pays more for than it costs.
- **Cut**: the auction house's 5% of a sale. **Deposit**: what posting costs, lost if it doesn't sell.
- **Floor**: the least a post goes for: the higher of Floor% (Settings, 80%) of Goblin's haul and what a vendor pays
  plus the cut.
- **Undercut**: how far under the lowest a post goes (1 silver, 1%, 5% or match). On My auctions, **undercut** means
  someone else asks less than you.
- **Posts at**: the price Sell would post an item at (`SL.suggest`).
- **Price key**: what a price is filed under: the item id, or `id:suffix` for random-suffix gear ("of the Monkey").
  **Any suffix**: the plain id's price, every variant together.
- **Disenchant value**: what disenchanting an item is worth: each result's chance x average count x Goblin's haul.
- **Built-in data**: the item database shipped in `Data.lua` (names, levels, qualities, kinds, vendor prices,
  disenchant table). Never auction prices.
- **Buy / Confirm**: the two clicks of a purchase from Deals: Buy checks the price now, Confirm spends it.
- **Edges**: Rounded or Square, the whole window's corners (Settings > Look).
- **Take over**: Loot Goblin is the auction house window (the game's is hidden). **Beside it**: the game's window with
  Loot Goblin docked on its right. **Game window**: the header button that switches between them.
- **Browse**: Loot Goblin's Buy tab: search, results, an item's **listings**, buying.
- **Favorite** (2.17.0): an item you starred (Favorite on Browse or the Database, `/goblin fav`). **Favorites** is
  Browse's category for them: their last prices, a search by name, and Refresh to look each one up now.
- **Shopping list** (2.17.0): a named list of items to buy (the Shopping lists page). **To buy**: how many you wanted;
  **Got**: what you've gained since it went on the list (bags and bank); **Left**: what's still to buy. The **current
  list** is the one picked on Shopping lists; Browse's Add to list and Next item use it.
- **Ledger**: your auction house history on this realm: Sold, Bought, Posted, Cancelled, Expired.
- **Auction house** (in code `realm`): a realm and faction, `Realm-Faction`. Each has its own prices and ledger.
- **Soft Slate**: the look from Leon's Academy 3.0: rounded slate cards, Inter, the theme's colour through the slate.
- **Theme**: an accent colour from `NS.THEMES`, the same 20 as Leon's Academy. Undermine is Loot Goblin's default.
- **The player**: Matthew (geckoz3), who plays and tests it. Write pull requests and the changelog for him.
