# Changelog

## 2.24.1 (2026-12-29)
- **Fixed: the Guide cut off long topics.** It showed only a topic's first 8 entries and two lines of each, so most of
  Browse was missing. A topic now scrolls with the mouse wheel, with a bar at its right edge, and every entry shows in
  full (the page drew a fixed number of fixed-height rows in `UI.lua`).

## 2.24.0 (2026-12-29)
- **Comment and Report issue** are two small buttons in the header, as in Leon's Academy. Each shows a web address to
  copy with Ctrl+C: Comment for the CurseForge page, Report issue for the GitHub page where bugs and ideas go.
- **A pop-up for Leon's other addons.** After your first scan, it shows a few seconds after login with Leon's Academy,
  Leon's Beautiful UI and the two feedback buttons. An addon you already have says Installed.
  - **Later** brings it back in a week; **Got it** closes it for good. It waits while you're in combat or at the
    auction house, and `/goblin mods` opens it any time.

## 2.23.0 (2026-12-22)
- Browse clears the old item name when you switch to a different main item category. Subcategories keep the name.
- Consumables opens into groups when the game supplies multiple item types.

## 2.22.2 (2026-12-19)
- **Crafting:** reagent names have more room (the source now says "low" for lowest), and the recipe's name shows
  under the item only when it's different.
- **Lists everywhere:** the "1-20 of 110 (scroll)" line no longer sits on top of the last row.

## 2.22.1 (2026-12-19)
- **Fixed: Crafting didn't remember vendor prices** (thread, vials, flux), so those reagents stayed +?. It read the
  wrong value from the vendor (`CR.readVendor` took "usable" for "costs tokens"). Open the vendor once more after this.
- **Fixed: Browse picked a bid-only auction first** when its next bid was the cheapest, leaving Buy grey. It now picks
  the cheapest auction you can buy out; bid-only ones are still there to pick and Bid on.
- **My auctions:** the note under the title now sits below the buttons instead of under them.

## 2.22.0 (2026-12-19)
- **Auction mail in chat.** Open your mailbox and each new auction house mail gets a line in chat: what sold and what
  you got after the cut, what you won, what expired or was cancelled and came back, and outbid gold coming back.
  - Several mails at once end with one line that sums them up ("5 new auction house mails: 3 sold for 52g after the
    cut, 2 expired"). A big batch shows the first 8 and counts the rest. Each mail is said once, never again.
  - **Settings > Posts and sales in chat** turns these lines off with the others.
- **Take auction mail is gone**, from the mailbox, the Ledger page and `/goblin mail`: the game's own mailbox already
  takes all your mail.
- **Self-check:** "Auction mail in chat" replaces "Mail pickup": whether the game names its auction mail the way the
  lines expect.

## 2.21.1 (2026-12-19)
- **Take auction mail moved.** The button sat at the top of the game's Inbox, over the mail list. It now sits on the
  tab row under the mailbox, right of the Send Mail tab, where it covers nothing. It still shows only on the Inbox.

## 2.21.0 (2026-12-19)
- **Take auction mail.** At the mailbox, one click takes the gold and items out of every auction house mail: sales,
  outbid bids coming back, and expired, cancelled and won auctions.
  - The button sits on the game's mailbox and says what's waiting ("Take 26g 50s + 4"). The Ledger page has the same
    button, and `/goblin mail` does it from chat.
  - It takes one thing at a time, waiting for the mailbox each time, and chat sums it up at the end: how much gold and
    how many items from how many mails.
  - Every mail is read into the Ledger before it's emptied, so nothing goes missing from your sales.
  - Mail from players and cash-on-delivery mail are left alone. It stops when your bags are full and says so.
- **Self-check:** a new "Mail pickup" line (at the mailbox): the mail calls it needs and what's waiting.

## 2.20.0 (2026-12-19)
- **Crafting**, a new page under My auctions: what each of your recipes costs to craft against what it fetches.
  - **Your recipes:** open a profession window (Tailoring, Alchemy, Blacksmithing...) and its recipes are read and
    kept, for each of your characters. The buttons at the top pick the profession; another character's say whose.
  - **Cost:** each reagent at your last scan's lowest price (else its Goblin's haul), or what a vendor sells it for when
    that's less. Open a vendor once and Loot Goblin remembers what it sells (thread, vials, flux). **+?** means a
    reagent has no price yet.
  - **Goblin's haul, Profit, Margin:** what one craft's items fetch at Goblin's haul, and what's left after the 5% cut
    and the reagents, in gold and as a share of the cost. Most profit first; click a column title to sort by it.
  - **The recipe picked:** its reagents with each one's price and where it's from, the sums, **Reagents to list**
    (puts its reagents on your shopping list, enough for Crafts crafts) and **Find in the auction house**.
- `/goblin crafting` opens Crafting.
- **Self-check:** a new "Crafting recipes" line: which profession window the game has and how many recipes were read.

## 2.19.0 (2026-12-19)
- **Undercut watch on My auctions.** Undercut now means someone asks less than you right now, not at your last scan.
  - Opening **My auctions** at the auction house looks up every item you have up, one after another, and chat says how
    many of your auctions are undercut. **Check now** (it was Refresh) looks again. A lowest price still from your last
    scan is marked *.
  - A new **Repost at** column: what Sell would post it at now, 1 copper under the lowest other seller, never under
    your floor.
- **Cancel, then Repost.** Cancel an auction and it waits at the top of the list with a **Repost** button, which posts
  it again at Repost at, as many as it had. The game only takes one action per click, so it's two clicks: Cancel, then
  Repost.
  - Its items come back by mail first: the row says **in the mail** until they're in your bags, then **to repost**.
  - **Repost next**, beside **Cancel next undercut**, reposts the next one that's back in your bags.
  - A cancelled auction waits 2 days to be reposted, or until you post that item from Sell.
- **Self-check:** a new "Undercut watch" line: how many items were checked live and what's waiting to be reposted.

## 2.18.0 (2026-12-19)
- **Bid on Browse.** Gear can now be bid on, not only bought out.
  - Pick one auction of a piece of gear: **Your bid** (where How many is for stackable goods) starts at the least the
    auction house will take. **Bid** (where Cancel sits) shows the bid; **Confirm bid** places it. Two clicks, as for
    buying. If someone bids more, the auction house mails your gold back.
  - The listings now also show auctions that only take bids (no buyout), marked **bid only** and priced by their next
    bid. **has bids** marks an auction someone has bid on, and **your bid** one where yours is the highest.
  - Under the price, the auction's next bid. Bid says why it's grey: under the least bid, at or over the buyout (use
    Buy), already your bid, or more gold than you have. Stackable goods are still bought by quantity, with no bids.
- **Starting bid on Sell.** Beside **Price each** (the buyout), gear has a **Starting bid** box: buyers can bid from
  there up, or buy it out. Empty, the auction is buyout only, as before. With Price each empty and a starting bid, the
  auction only takes bids. The line under the boxes and the post's chat line say where bids open. Stackable goods say
  "no bids" in its place.
- **Self-check:** a new "Bids on gear" line: whether the game says each gear listing's next bid and bidder.

## 2.17.2 (2026-12-19)
- **CurseForge.** Leon's Loot Goblin now has its own CurseForge project, so new versions can be downloaded and kept
  up to date from there. Nothing changes in game: your saved data and settings stay as they are.

## 2.17.1 (2026-12-19)
- **Goblin worth is now Goblin's haul.** Same price, a name with more goblin in it: what an item really sells for,
  from sales seen between full scans (or the asking price until 3 sales are seen). It sits beside **Snatch at**,
  which keeps its name.
  - The new name shows everywhere the old one did: tooltips, the Database and Sell columns and item cards, Browse,
    Deals, Shopping lists, Settings (Floor and Deal line), the Guide, `/goblin` chat lines and the self-check.
  - Nothing else changes: the price, your saved data and what Leon's Academy reads from Loot Goblin stay the same.
  - Only `/reload` needed.

## 2.17.0 (2026-12-19)
- **Favorites.** Keep the items you watch in one place.
  - **Favorite** sits over an item's listings on Browse and on the Database's item card: click it to make the item a
    favorite (the button lights up), click again to take it off. `/goblin fav` with an item shift-clicked in does the
    same from chat. Favorites are kept for your whole account, on every realm.
  - **Favorites** is a new category on Browse, second after All. Pick it and the results are your favorites, with
    their lowest price and count from your last scan, sorted and filtered like any search.
  - **Search your favorites:** with Favorites picked, the search box searches only your favorites by name (it says
    "Search your favorites..."). It works away from the auction house too.
  - **Refresh** on Favorites looks up every favorite's listings now, one after another, and updates their prices.
    Picking one opens its listings and Buy, as for any result.
- **Shopping lists**, a new page under Browse. Lists of what to buy, that count down as you buy.
  - **Lists:** type a name and press **New**; **Rename** and **Delete** (two clicks) work on the list picked. Click
    a list to see it. Lists are kept for your whole account.
  - **Add an item:** type its name (or shift-click it into the box), how many, and press **Add** or Enter. A name
    that fits several items isn't guessed: it asks for the whole name or a shift-click. With no list yet, a list
    called Shopping list is made. Click an item on the list to put its name and number back in the box; change the
    number and press Add to change how many to buy, or 0 to take it off. The **x** on a row takes it off too.
  - **To buy, Got, Left:** each item remembers how many you had when it went on the list, so **Got** counts what
    you've gained since in your bags and bank (the bank once you've opened it) and **Left** what's still to buy. Buy,
    loot or craft and the list counts down by itself.
  - **Each and Cost:** the lowest price at your last scan (Goblin worth, marked *, when there's none yet) and what
    the ones left would cost. The top line adds up the list.
  - **Find** opens that item on Browse; **Buy next** opens the next item with some left. Either way, How many is set
    to what's left for stackable goods, and Browse says how many are left under the price.
  - **Check prices** looks up the listings of every item with some left, one after another, for today's prices.
- **On Browse,** over the listings, beside **Favorite**: **Add to list** puts the picked item on your current
  shopping list (How many of it, for stackable goods) and **Next item** opens the list's next item with some left.
  The listings are one row shorter to fit them. The Database's item card has **Add to list** too.
- **Leon's Academy's Skill-Up Helper** sends its shopping list here: what a route still needs to buy becomes a list
  named after the profession and skill range, and Loot Goblin opens on it. Sending it again replaces that list.
- **For other addons (Leon's Academy first):** four new calls in `LootGoblin.API.v1`: `SetShoppingList`,
  `OpenShoppingList`, `GetShoppingList` and `IsFavorite`. The existing calls are unchanged.
- `/goblin lists` opens Shopping lists.
- **Self-check:** a new "Favorites and shopping lists" line: what's saved, and whether the game counts items in your
  bank (`GetItemCount`) and makes item keys (`MakeItemKey`) as Loot Goblin expects.
- **Needs a full game restart** (not just `/reload`): this version adds a file.

## 2.16.0 (2026-12-18)
- **Vendor prices come from the game, and are saved.** The game knows every item's vendor price, but only tells an
  addon once the item has loaded on your computer. During a full scan most items haven't, so Loot Goblin fell back on
  its built-in item data, which is wrong for some items on Forever (Glowing Scorpid Blood: 20s 80c in the data, 11s 80c
  in the game). Now:
  - **Every vendor price the game reports is saved**, for every item it tells us about, whoever asked for it. Saved
    prices last through a reload or a relog and count for every character and realm, so an item is priced right even
    when the game hasn't loaded it this session.
  - **Loot Goblin asks the game for the rest in the background:** every item a full or quick scan sees, every item you
    look at, every item priced on this auction house and every saved deal (a few seconds after login). It asks 8 at a
    time, 4 times a second, with no more than 40 waiting for an answer, and rests while a full scan reads the auction
    house, so nothing stutters. An item the game doesn't answer for is asked 3 times, then left alone until the next
    session.
  - **The items in your bags** are saved the moment you log in and each time you open the auction house.
  - If the game's price ever changes, the saved one follows the next time the game shows it.
- **Built-in vendor prices are marked.** Where a vendor price still comes from the built-in data (the game hasn't
  given it yet), it says **built-in** in grey after the price: on tooltips (Vendor line), on the Database's item card,
  and on the Sell page's **A vendor pays** line. With no mark, it's the game's own price.
- **Vendor flips are confirmed at once** from a saved game price: a flip on an item the game hasn't loaded no longer
  waits to be shown. Items the game has never priced still wait, hidden, as in 2.13.1, and a vendor flip is never
  shown on the built-in data's price. With saved prices, wrong built-in prices no longer make false flip candidates at
  all.
- **Your floor on Sell** uses the game's vendor price, so a wrong built-in price can't push your floor too high.
- **For Leon's Academy:** a new `GetVendorPrice` call in Loot Goblin's API gives an item's vendor price and whether it
  came from the game or the built-in data. The existing calls are unchanged.
- **Self-check:** a new "Vendor prices from the game" line: how many prices are saved, how many the built-in data has
  wrong (with an example), how many are waiting to load, and a check that what's saved for the items in your bags is
  what the game says now.

## 2.15.0 (2026-12-18)
- **Goblin worth and Snatch at, in place of Sell at and Buy at.** The two prices from 2.13.0 get names that fit a loot
  goblin, and the buy price now says what you asked for: a buy you can resell at a good profit.
  - **Goblin worth** (was Sell at): what the item really sells for, the middle of real sales seen between full scans and
    your own sales, or the asking price until 3 sales are seen. Post near it. Nothing about how it's worked out changed.
  - **Snatch at** (was Buy at): buy at or under this and resell at Goblin worth for a good profit after the 5% cut. It's
    your Deal line (Settings) of Goblin worth: at 80%, reselling at Goblin worth makes about 19% more than you paid,
    after the cut; at 70%, about 36%. It used to be the price the item drops to on a cheap day, which said nothing about
    profit. Change the Deal line and Snatch at follows at once.
  - Deals and the tooltip now agree: a deal is a listing at or under Snatch at that makes money after the cut.
  - Browse's Value column is the lowest price as a share of Snatch at: 100% or under is a buy that resells at a good
    profit.
  - Tooltips, Browse, Sell, the Database, Settings hints, the Guide and `/goblin price` use the new names. The Goblin
    worth columns on Sell and the Database are a little wider to fit the name.
- **Leon's Academy** reads the same price as before (Goblin worth). `GetBuyPrice` now returns Snatch at.

## 2.14.0 (2026-12-18)
- **Item level on Browse.** A new **iLvl** column, between Item and Lowest, shows each piece of gear's item level.
  Reagents, trade goods, consumables, gems and the rest show nothing there: their level means nothing to a buyer.
  - **Sort by it:** click **iLvl** for the highest first, again for the lowest first. Items without an item level always
    sit at the bottom, whichever way it's turned.
  - **Filter by it:** two new boxes, **Item level** min and max, sit beside the quality chips. Type either or both and
    only gear of those levels stays in the results, at once, with no new search. Empty boxes mean no limit. While a
    limit is set, items without an item level are hidden. The filter works on the results loaded so far: when the list
    says nothing matches and there are more pages, More results may bring some.
  - The level comes from the auction house's own result when it names one, else from the built-in item data.
  - To make room, the listings panel on the right is 20 pixels narrower, and the "of the Owl" hint moved into the
    search box.
- **Item level on the Database.** The list's **iLvl** column (it was **Lvl**, and showed a level for everything) now
  shows gear only. Every column title sorts now: **Item**, **iLvl**, **Sell at** and **Lowest**; click again to turn it
  round. The item card says "Item level 30, Armor" for gear and just the kind ("Trade goods") for the rest.
- **Item level on Deals.** A new **iLvl** column before Qty, for gear.
- **Item level on tooltips.** Gear's item level is the first Loot Goblin line, but only when the game's own tooltip
  doesn't show one already. Settings > Tooltip lines > **Item level (gear)** turns it off.
- **Self-check:** a new "Item levels for gear" line. Run it after a Browse search in Armor or Weapons: it says how many
  gear results the auction house gave an item level, and how many came from the built-in data.

## 2.13.1 (2026-12-18)
- **Vendor flips use the game's own vendor price.** Glowing Scorpid Blood showed as flips worth about 12g each, at
  20s 80c a vendor. It vendors for about 11s, as its tooltip says, and was selling at 16s 53c: no flip at all.
  - Where 20s 80c came from: the built-in item data, which has the wrong price for this item. During a full scan the
    game hasn't loaded most items yet, so Loot Goblin fell back to the data's price, while the tooltip (item loaded)
    showed the game's.
  - Now a listing is only a vendor flip at the price the game itself gives. A flip whose item the game hasn't loaded
    yet stays hidden until it has, then shows with the game's price in Worth and Profit, or goes if it isn't a flip.
  - Flips saved from earlier scans are checked the same way when you open Deals or the Overview.
  - Details: `S.gameVendor`, `S.confirmVendor`, `S.confirmDeals` and `S.showable` in Scan.lua, used by `S.store` and
    the Deals and Overview pages. 2.11.1's `S.recheckSaved` is replaced; its market check (`S.vendorDoubt`) stays as a
    second guard.

## 2.13.0 (2026-12-18)
- **Buy at and Sell at, in place of the one Goblin value.** The Goblin value was each day's cheapest normal listing,
  the middle of 14 days: what sellers ask, not what items sell for. Now every item has two prices:
  - **Sell at:** what the item really sells for. Each full scan is compared with the one before it, when they're up to
    4 hours apart: a listing by someone else that's gone, with nothing cheaper left up behind it, most likely sold, and
    its price counts as a sale. A dear listing that's gone while a cheaper one stays up ran out or was taken back, so it
    doesn't count. Your own sales from the auction house's mail count too. With 3 sales or more in 14 days, Sell at is
    the middle of them (bigger stacks and newer days count more). With fewer, it's the asking price, as before.
  - **Buy at:** the price the item drops to on a cheap day: the low quarter of the last 14 days' prices. Buying at or
    under it means you bought cheap. It's never above Sell at.
- **More accurate prices.** Days with more listings count more (up to 5 times), days with only a quick scan count half,
  and with 3 days or more a day over 3 times (or under a third of) the usual price is set aside as a bad scan.
- **Rough and old prices are marked.** A price from one day of scans or under 3 listings says **rough**; one whose
  newest scan is over 3 days old says how old, for example **5 days old**.
- **Where they show:**
  - **Tooltips:** a Buy at line and a Sell at line (Sell at says "from 12 sales" when it comes from sales). Settings >
    Tooltip lines > Buy at and Sell at turns both off. Shift on a stack still shows the stack's worth, at Sell at.
  - **Browse:** the Value column is the lowest price as a share of Buy at: under 100% is cheaper than it gets on a cheap
    day. The picked item shows both prices.
  - **Sell:** posts against Sell at; the Sell at line says whether it rests on sales or days of scans. The bag list's
    column is Sell at.
  - **Database:** the item card shows Buy at / Sell at; the list's column is Sell at.
  - **Deals, Floor and Deal line** now measure against Sell at: a deal is a listing at or under your deal line of what
    the item really sells for, and your floor is that share of it. `/goblin price` gives both.
- **Leon's Academy** keeps reading the one price it always has, which is now Sell at, so its gold tracker counts loot
  at what it really sells for. Two new calls for other addons: `GetBuyPrice` and `GetSellPrice`.
- **Self-check:** a new "sales" line says whether the full scan names each listing's seller (sales are spotted by
  seller, price and stack size; without sellers, by price and stack size only).
- Open questions: spotting sales needs two full scans up to 4 hours apart, and it relies on the full scan naming the
  seller, which isn't confirmed on Forever yet. Run `/goblin selftest` after two full scans and look at the "sales"
  line.

## 2.12.0 (2026-12-18)
- **Refresh on Browse.** Two new buttons bring prices and counts up to date without a scan:
  - **Refresh beside More results** runs the same search again: the same words, category and qualities, and as many
    pages as you had loaded. The old results stay on screen until the new ones are in, and the item you picked stays
    picked, with its new lowest price and count. Its listings stay as they were.
  - **Refresh over the listings** (top right of the picked item's panel) looks that item's listings up again. The
    listings you picked stay picked where they're still up: an auction by itself, stackable goods by price and count.
    How many stays as you typed it. A Buy waiting for Confirm starts over, so you see the new total before you spend.
    This is the button for "price is up": refresh, then Buy again.
  - Both grey out, with the reason in their tooltip, while the auction house is still answering the last search (the
    game makes the next one wait), during a quick scan and while a purchase goes through. They come back on their own.
  - Rest the mouse on either for how old the results or listings on screen are ("These listings were read 4 min ago").
  - My auctions already had its Refresh; Deals lists a full scan's finds, and Buy there already checks the price live,
    so neither got a new one.
  - `/goblin selftest` checks that the game says when the auction house is ready for the next search.

## 2.11.1 (2026-12-18)
- **Deals > Vendor flips no longer lists items whose vendor price is wrong.** Glowing Scorpid Blood showed as four
  flips worth about 12g each: the game and the built-in data say a vendor pays 20s 80c for it, but four sellers had
  over a thousand listed at 16s 53c. Nobody lists that much under what a vendor pays, so on Forever the vendor price
  is the wrong number, not the auction price.
  - A listing under the vendor price is now a flip only when the market agrees: the item's Goblin value from before
    the scan isn't under the vendor price, and fewer than 3 listings by others are under it or they hold less than
    half of what's listed. One cheap listing in a normal market is still a flip.
  - Flips saved by an older version are checked once against today's Goblin value, so the wrong ones go without a
    new scan.
  - Details: `S.vendorDoubt` and `S.recheckSaved` in Scan.lua; the filter runs in `S.store` after the whole scan is
    read, since a single listing can't tell. The flip's per-each price was right (buyout / quantity).

## 2.11.0 (2026-12-18)
- **An x to clear a search.** Browse's search box now has a small x at its right end while there's text in it. Click
  it to empty the box and clear the results and the picked item's listings, back to how Browse looks before a search.
  The category and qualities you picked stay as they were.
  - The Database's search box and Charts' item box have the same x. On the Database it brings back your priced items;
    on Charts it clears the chart so you can type another name.
  - The x brightens when you rest the mouse on it, and looks the same with square or rounded edges.
  - `/goblin selftest` checks it.

## 2.10.0 (2026-12-18)
- **Browse: subcategories.** Categories with a + open into their subcategories: Weapons > One-Handed Swords, Armor >
  Cloth, Trade goods > Herbs and so on. Loot Goblin uses the game's own list when it has one.
- **Browse: quality.** Chips for Poor, Common, Uncommon, Rare and Epic under the search. Click one to hide or show
  it; Shift-click one to see only it.
- **Browse: sort.** Click Item, Lowest, Up or Value over the results to sort by it, and click again to turn it round.
  Results now start cheapest first.
- **Browse: suffixes.** Search "of the Owl" for every item with that suffix, or "Bands of the Owl" for one. Random
  suffix gear shows its full name ("Abjurer's Bands of the Owl") on Browse and everywhere else.

## 2.9.0 (2026-12-18)
- **Charts > Your gold, in detail:**
  - Sales after the cut (green) and buys (red) are now bars side by side, so a single day stands out.
  - The line under the title sums the range: "7 days: sold 52g after the cut (6 sales), bought 176g (3), net -124g.
    Best: Runecloth 19g".
  - Resting the mouse on a day lists what was sold and bought that day, item by item.
  - Under the chart, every item you sold or bought in the range: how many, sold after the cut, bought, and net.
    Click one to chart its price.

## 2.8.0 (2026-12-18)
- **Posts in chat.** Each post says its fees and what you'd make, for example: "posted 27 Runecloth at 96s 99c each.
  Fees: deposit 8s 10c (back if it sells) and the 5% cut 1g 30s 94c. If it sells you make 24g 87s 79c."
- **Sales in chat.** When the game says a buyer was found for your auction, Loot Goblin adds what you'll get after the
  cut, from your auction's price, and this session's running total. The exact amount still comes with the auction
  house's mail, into the Ledger.
- **Settings > Posts and sales in chat** turns both off.

## 2.7.0 (2026-12-18)
- **Charts: 24 hours.** A new range, first on the row: the last 24 hours, hour by hour. Every hour you scanned in is a
  point (the latest scan that hour), so a single day of scans already draws a line. It works for an item, a category,
  the whole market and your gold. Rest the mouse on an hour for its numbers.
  - Hours count from this version on: scans before it were kept by the day only.

## 2.6.0 (2026-12-18)
- **Browse: buy several listings.** Shift-click a listing to pick every one from the cheapest up to it, or Ctrl-click
  to add or remove one. Picked rows are highlighted.
  - **Stackable goods:** How many becomes their total, and Buy, then Confirm, buys them all in one go.
  - **Gear:** Buy shows how many auctions and their total. Then **Confirm 1 of 3**, **Confirm 2 of 3** and so on buy
    them one click each, because the game only buys one auction per click. Chat says how many are bought so far.

## 2.5.0 (2026-12-18)
- **Right-click to sell.** At the auction house, right-click an item in your bags: Loot Goblin opens Sell with that
  item picked and its price checked now, ready for Post. Items that can't be sold (bound ones, a Hearthstone) do what
  they always do.

## 2.4.0 (2026-12-18)
- **Shift-click an item into a search.** Shift-click an item in your bags, a chat link or a loot window:
  - With Browse open, it searches for it and opens its listings.
  - With the Database open, it shows its card.
  - With Charts open, it charts it.
  It also works while one of those search boxes has the cursor. With a chat line open, shift-click links into chat
  as before.

## 2.3.0 (2026-12-18)
- **Charts** (new page, under Database): prices over 7, 14, 30 or 90 days. Rest the mouse on a day for its numbers.
  - **An item:** type its name and press Enter. Its lowest and market price each day show as lines, and how many
    were listed as bars underneath.
  - **A category** (Trade goods, Consumables, Recipes, Armor, Weapons, Gems, Bags, Other) or **Whole market:** a
    price index, every item's price against its usual, 100 on the first day of the range. 108 means that market is 8%
    dearer; how many were listed shows as bars.
  - **Your gold:** sales after the cut and buys each day, from the Ledger.
  - Under the chart, where the line went: "Lowest: 12s 92c to 11s 88c (-8%) over 14 days".
- **Database:** the item card's chart is now lines (lowest and market price, 30 days, numbers on mouse-over), with a
  **Chart** button that opens the item on Charts.
- **Overview > Movers:** each item shows its last 14 days as small bars.
- **Prices are kept 90 days** (was 30), for the longer charts.

## 2.2.1 (2026-12-18)
- **Guide, reorganized:** topics down the left (Getting started first, then Window and scans, then every page in the
  sidebar's order); pick one and its features show on the right, each name with its full description underneath
  instead of one long list cut off at the edge.
- **Getting started** (new topic): five steps from opening the auction house to counting your gold.

## 2.2.0 (2026-12-18)
The glass look and theme dropdowns from Leon's Academy.
- **Glass:** your theme's game art (its loading screen) now fills the window behind a slate shade, and the cards let
  a little of it through, as in Leon's Academy. Undermine shows Undermine's loading screen.
- **Settings > Look:**
  - **Theme** is a dropdown: every theme with its picture and colour, Classes and Places side by side, and a large
    preview of the picture on mouse-over. It applies after Reload UI, as before.
  - **Picture behind the window:** a dropdown of the theme's pictures this client has. It changes at once.
  - **Game art:** Off, Soft, Medium (the default) or Strong, how strongly the picture shows through the slate and
    the cards. It changes at once.
  - **Edges** sits beside Game art.
- **Self-check:** the "Theme and edges" line also says which picture is behind the window.

## 2.1.0 (2026-12-18)
- **Max** on Sell, beside How many: sets it to every one of the item in your bags.
- **Rules removed:** the Fixed price, Never under and Forget buttons are gone from Sell, with `/goblin rules`. Rules
  you had saved (like Glowing Scorpid Blood's) are dropped, so every item is priced by your Settings again.

## 2.0.3 (2026-12-18)
- **Fixed: Ledger icons.** Sales, buys and returned auctions from the mail showed a question mark: the mail gives the
  item's name, and the game only knows names of items it has loaded. The built-in item data now fills in the item, so
  they show their icon (and their tooltip on mouse-over). Lines already in your Ledger get theirs too.
- **Fixed: sales counted twice.** Some sales showed twice in the Ledger (a Journeyman's Backpack, a Blueprint:
  Sewing Machine, both at the same time and price), which also doubled the Overview's sales. The doubles are removed
  once when you log in, and a mail is now never counted twice, while two real identical sales still count as two.

## 2.0.2 (2026-12-18)
- **Fixed: the Goblin value is the price items list for.** Each day's price is now that day's lowest normal price,
  the cheapest listing by other sellers (listings under half the usual price are set aside as deals or mistakes).
  With one day of scans, the Goblin value is exactly that day's price. Before, it averaged the cheapest 15-30% of
  listings, so it sat above the lowest (Glowing Scorpid Blood: 14s 53c against a lowest of 12s 92c). Prices you've
  already scanned are worked out the new way when you log in.
- **Fixed: your own auctions no longer count** toward an item's price.
- **Fixed: under your floor, Sell posts at your floor** ("the lowest is under your floor: at your floor"), as close
  to the market as your floor allows. Before, it jumped up to the Goblin value, above every other seller.
- **Sell's Goblin value line** says how many days of scans it rests on.

## 2.0.1 (2026-12-18)
- **Fixed:** stackable goods could get a Goblin value many times too high (Stormwind Brie at 5g 6s when it sells for
  12s), so Sell held them at that price. The full scan reported some listings' whole-stack price with a quantity of
  1 (`GetReplicateItemInfo` in `S.readReplicate`), so a stack's price was taken as one item's. Now each full scan is
  followed by a check: a quick scan reads every item's real lowest price each, and any stackable item whose scan price
  came out over twice that gets its price corrected from the check. Chat says how many were corrected. Deals from
  those wrong prices are dropped.
- **Fixed:** Sell trusted a wrong Goblin value. A Goblin value over 3 times what an item sells for now is now ignored:
  it neither sets your floor nor holds the price, and Sell follows the market and says so.
- **Undercut 1 copper** is the new default (Forever's auction house takes copper prices, like 11s 88c), and **Prices
  in whole silver** is off by default. If you had the old defaults (1 silver, whole silver), you're moved to the new
  ones once; a setting you changed yourself stays.
- **Self-check:** a new line reports what the full scan gives for stackable goods' quantities, from a sample of the
  last full scan, so we can see exactly what Forever's client reports.

## 2.0.0 (2026-12-18)
Loot Goblin takes over the auction house window.
- **Take over:** opening the auction house now opens Loot Goblin in place of the game's window, on the new Browse
  page. The game's window stays out of sight while you trade. Closing Loot Goblin (its x or Escape) closes the auction
  house. Settings > Window and tooltip > **At the auction house** chooses **Take over** (new, the default), **Beside it**
  (how 1.x opened) or **Off**.
- **Game window** (header, at the auction house): brings back the game's own window with Loot Goblin docked beside it,
  for anything Loot Goblin doesn't do yet. **Take over** switches back.
- **Browse** (new, first in the sidebar): Loot Goblin's own Buy tab.
  - **Search:** by name and category (Weapons, Armor, Trade goods, Recipes and more). **More results** loads the next page.
  - **Results:** each item's lowest price, how many are up, and that price against its Goblin value.
  - **Listings:** pick an item for its listings now, cheapest first, with yours marked.
  - **Buying:** stackable goods by quantity (type how many: Buy shows the exact total, Confirm buys); gear one auction at
    a time (pick it: Buy shows its buyout, Confirm buys it out).
- **Find** on Deals and the Database now searches on Browse.
- **Bigger window:** 1000 by 620, for Browse's three columns.

## 1.5.1 (2026-12-18)
- **Fixed:** the Overview said "Auction house: -Horde" with no realm, because Forever's client answered the realm
  name question with nothing (`GetRealmName` came back empty in `NS.realmKey`). The realm now comes from the next
  place the game gives it, or reads "Forever", and everything already scanned (prices, deals, the Ledger) moves over
  with it on the next login: nothing to scan again.

## 1.5.0 (2026-12-18)
- **Rules for an item** on the Sell page, under Post. Type a price, then:
  - **Fixed price:** always post this item at that price each, whatever the market does.
  - **Never under:** post as usual, but never under that price (it raises your floor for this item).
  Both remember the duration, and the duration buttons change the rule's while it has one. **Forget** goes back to
  your Settings. Items with a rule have a * after their price in the list, and `/goblin rules` lists them. Rules are
  kept per auction house.

## 1.4.0 (2026-12-18)
- **Buy from Deals:** pick a deal and the bar under the list shows it. **Buy** checks the price now: for stackable
  goods the exact total for that many, for gear the cheapest auction still up. The button turns into **Confirm** with
  the total, and a second click buys it. If the price went up more than 10% since the scan, it says so in red before
  you confirm. **Cancel** drops it. A bought deal leaves the list; it reaches the Ledger with the auction house's mail.
- **Find** stays on each row, to look an item up in the auction house's own Buy tab.

## 1.3.0 (2026-12-18)
Needs a full game restart (two new files).
- **Database** page (sidebar, under Ledger): search every item by name: the 33,000 in the new built-in data and every
  suffix variant you've scanned. With nothing typed, your priced items, most valuable first. Pick one for its card:
  Goblin value, lowest, listings, trend, vendor price, your sales, a **30-day price history** as bars, and what it
  disenchants into.
- **Built-in item data:** names, item levels, qualities and vendor prices for 33,000 items, so prices, Sell and
  tooltips know an item before the game has loaded it.
- **Disenchant value** on tooltips of uncommon, rare and epic gear: what its dust, essences and shards are worth at
  your prices. It can be turned off in Settings > Tooltip lines.
- **Deals > Disenchant:** gear listed at or under your deal line of what it disenchants into, after the cut.
- `/goblin database` (or `/goblin db`) opens the Database.

## 1.2.0 (2026-12-18)
- **Random-suffix gear gets its own price:** a Bandit Cinch of the Monkey and one of the Eagle each have their own
  Goblin value, lowest price and deals, on tooltips, Deals, Sell and My auctions, with the suffix in the name.
  Before, every suffix of an item shared one price.
- **Goblin value (any suffix)** on a tooltip: when a variant hasn't been seen yet, it shows the price of all that
  item's variants together, and says so.

## 1.1.0 (2026-12-18)
- **Edges** in Settings > Look: **Rounded** (as before) or **Square** corners for the whole window: every card,
  button, list, box and the window itself. Square draws sharp corners with a thin outline. Like the theme, a change
  shows after Reload UI; the button reads Reload to apply until then.
- **Theme** moved into the same **Look** card in Settings, above Edges.

## 1.0.0 (2026-12-18)
The first version: an auction house addon for WoW: Forever in the spirit of Auctioneer, built for the modern auction
house Forever runs, with the Soft Slate look of Leon's Academy.
- **Full scan:** reads every auction at once, as often as the game allows (every 15 minutes), without freezing the
  game. It keeps a price for each item for each day, for 30 days.
- **Quick scan:** the lowest price of everything listed, any time, for the days you can't wait for a full scan.
- **Goblin value:** what an item really sells around. Each day's market price comes from the cheapest normal listings
  (one bargain stack or a wall of overpriced ones can't set it), and the Goblin value is the middle of the last 14
  days, recent days counting more.
- **Tooltips:** Goblin value, the lowest price now and how old it is, how many are listed, this week's trend, what a
  vendor pays, and your own sales of the item. Hold Shift on a stack for its whole worth. Each line can be turned off.
- **Deals:** after a full scan, listings at or under 70% of their Goblin value that make money after the cut, and
  listings a vendor pays more for. **Find** searches for one in the auction house's Buy tab.
- **Sell:** what in your bags can be posted, with the price it would post at. Picking an item checks its listings
  live. It posts 1 silver under the lowest other seller, never under your floor (80% of Goblin value, or what a vendor
  pays); under the floor it waits at full value. **Post** posts and picks the next item, with the deposit and what
  you get after the cut shown first.
- **My auctions:** your auctions, with the undercut ones first. **Cancel next undercut** takes one back per click.
- **Ledger:** sales and buys from the auction house's mail, what came back unsold or cancelled, and what you posted,
  with the last 7 days added up on the Overview.
- **Overview:** this auction house at a glance, and the week's biggest price movers.
- **Settings:** undercut, floor, deal line, duration, whole-silver prices, opening with the auction house, tooltip
  lines and the theme (the same 20 as Leon's Academy; Undermine by default).
- **Self-check:** `/goblin selftest`, then `/reload`, saves a report that `tools/read_selfcheck.py` prints.
