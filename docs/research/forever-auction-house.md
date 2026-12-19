# WoW: Forever's auction house, for addons

What Loot Goblin assumes about the client, where each assumption comes from, and how to confirm it. Update this when
the self-check, a screenshot or a source settles something. Last checked 2026-12-19.

## Known

- Forever (interface 16001, game version 1.60.1) runs the **modern auction house**: the `C_AuctionHouse` API and
  Blizzard's current Auction House window (`AuctionHouseFrame`), not the old `QueryAuctionItems` one. Other Forever
  auction house addons say so on their pages, and Leon's Academy already checks for `AuctionHouseFrame`.
- Combat can hide values from addons ("secret values"): every read goes through `NS.V`.

## Assumed (confirm with `/goblin selftest` at the auction house, or a screenshot)

| What | Assumption | How it shows if wrong |
|---|---|---|
| Full scan | `C_AuctionHouse.ReplicateItems` works and allows one scan every 15 minutes, like retail | self-check "api" warns; Full scan greys out with "use Quick scan" |
| Replicate rows | `GetReplicateItemInfo(index)` counts from 0 and returns retail's 18 values (count 3rd, buyout 10th, owner 14th, itemID 17th) | Full scan finds 0 items or nonsense prices |
| Commodities | stackable trade goods are commodities (`PostCommodity`, unit price); gear is items (`PostItem`, buyout per item) | Post errors in chat, or posts at the wrong price |
| Whole silver | **settled 2026-12-18 (screenshot):** Forever's auction house lists copper prices (11s 88c): no whole-silver rule. Default undercut is 1 copper | - |
| Replicate quantities | **seen 2026-12-18:** some stackable goods come out of the full scan priced per stack with quantity 1 (Stormwind Brie at 5g instead of 12s). Each full scan is now checked against a quick scan; the self-check "scanrows" line reports the raw count field | self-check "scanrows" warns that every sampled listing reports 1 |
| Vendor prices | **settled 2026-12-18 (in game):** the game's own sell price is right, the built-in data's isn't always: Glowing Scorpid Blood vendors for about 11s in game (its tooltip) and is 20s 80c in the data. During a full scan most items aren't loaded, so the data's price was used. Vendor flips now use only the game's price (`S.gameVendor`, `S.confirmVendor`). (2.16.0) Every price the game reports is saved (`LootGoblinDB.vendor`) and a background loader asks for the rest with `C_Item.RequestLoadItemDataByID`, read on `GET_ITEM_INFO_RECEIVED(itemID, success)` | - |
| Item loading | **unconfirmed (2.16.0):** `C_Item.RequestLoadItemDataByID` answers with `GET_ITEM_INFO_RECEIVED(itemID, success)` like retail, `success` false for an item that doesn't exist, and 8 asks every 0.25 s (at most 40 unanswered) is gentle enough for Forever's server | self-check "vendor" shows many "never answered" and few saved after a scan; a disconnect right after a full scan |
| Bids | **unconfirmed (2.18.0):** gear search results (`GetItemSearchResultInfo`) carry `minBid` (the least next bid, whole auction; none on a buyout-only auction, which takes no bids), `bidAmount` (the bid on it now) and `bidder` (the highest bidder's GUID, matched against `UnitGUID("player")`), like retail; an auction may have no `buyoutAmount` (bids only). `PlaceBid(auctionID, amount)` under the buyout is a bid, answered with `BID_ADDED`; at the buyout it buys the auction (`AUCTION_HOUSE_PURCHASE_COMPLETED`). Stackable goods (commodities) take no bids. Without an answer in 10 s Browse stops waiting | self-check "bids" reads 0 listings with a next bid even on items with bids (Bid stays grey); Bid stays on Bidding... for 10 s |
| Starting bid | **unconfirmed (2.18.0):** `PostItem(item, duration, quantity, bid, buyout)` takes a starting bid each as its 4th value, under the buyout, and a nil buyout posts an auction that only takes bids, like retail. `PostCommodity` takes no bid | the post is refused in chat, or the auction shows no bid in My auctions |
| Cancelled auctions | **unconfirmed (2.19.0):** `CancelAuction(auctionID)` is answered with `AUCTION_CANCELED(auctionID)` and the items come back by mail, like retail (Repost waits for them in the bags, so it works either way) | Repost stays grey with "in the mail" after the items are back in your bags; a cancel never shows up to repost |
| Cut | 5% of the sale | Ledger's cut differs from 5% of the price |
| Factions | each faction has its own auction house (data is kept per realm and faction) | the same prices under both factions |
| Buying | commodities: `StartCommoditiesPurchase`, then `COMMODITY_PRICE_UPDATED`, then `ConfirmCommoditiesPurchase` on a click; items: `PlaceBid(auctionID, buyout)` on a click, then `AUCTION_HOUSE_PURCHASE_COMPLETED` | Buy stays on Checking..., or Confirm errors in chat |
| Commodity or not | an item that stacks above 1 is a commodity | Buy on stackable goods says it can't find one listed |
| Taking over | `AuctionHouseFrame` keeps working shrunk to scale 0.001, invisible and off screen; `HideUIPanel` on it closes the auction house | the auction house closes when Loot Goblin opens, or the game's window shows through: self-check "takeover" |
| Browse | `SendBrowseQuery` with a search string and `itemClassFilters = {{classID = n}}` (classic item class ids) | a category returns nothing or the wrong things |
| Owned auctions | `OwnedAuctionInfo.buyoutAmount` is per item for both kinds | My auctions shows a stack's price as each |
| Mail | invoices from `GetInboxInvoiceInfo` ("seller", "buyer"); subjects from `AUCTION_EXPIRED_MAIL_SUBJECT` and `AUCTION_REMOVED_MAIL_SUBJECT` | Ledger stays empty after opening the mailbox |
| Disenchanting | Forever keeps the original game's disenchant results (`tools/disenchant.json`): dust, essences and shards by quality and item level | a disenchant shows other results than the Database page says |
| Shift-click linking | a shift-clicked item goes through `ChatEdit_InsertLink` (or `ChatFrameUtil.InsertLink`), which we hook after the game's code; the hidden game window doesn't run its own search on it | shift-clicking does nothing on Browse (self-check "link"), or Browse's results flicker to the game's search |
| Right-click to sell | a right-click on a bag item at the auction house goes through `C_Container.UseContainerItem` and/or `AuctionHouseFrame:SetPostItem`; we hook both after the game's code | right-clicking at the auction house doesn't open Sell (self-check "rightclick") |
| Sale notices | a sale shows the game's `ERR_AUCTION_SOLD_S` ("A buyer has been found for your auction of %s.") as a `CHAT_MSG_SYSTEM` message, with the item's plain name; the deposit comes back with a sale | no "sold ..." line from Loot Goblin after the game's own sale message |
| Browse filters | the game's `AuctionCategories` (once its auction house has loaded) has the categories and subcategories with `filters`; `Enum.AuctionHouseFilter` has PoorQuality to EpicQuality for `SendBrowseQuery`'s `filters`; `GetItemKeyInfo(itemKey).itemName` includes a random suffix; the browse search matches names without the suffix | self-check "browse"; a subcategory search returns the wrong items; suffix gear shows without its suffix |
| Throttle | **unconfirmed (2.12.0):** `C_AuctionHouse.IsThrottledMessageSystemReady()` says false while the auction house is still answering a query, and `AUCTION_HOUSE_THROTTLED_SYSTEM_READY` fires when it will take the next, like retail. Browse's Refresh buttons grey out on false | Refresh stays grey, or a click does nothing: self-check "refresh" |
| Chart lines | the frame's `CreateLine` with `SetStartPoint`/`SetEndPoint`/`SetThickness` (the modern client has them) | charts show only dots: self-check "charts" says "dots" |
| Sales between scans | (2.13.0) the full scan's 14th value names each listing's seller, and a listing keeps the same seller, unit price and stack size until it sells, runs out or is taken back; buyers take the cheapest first | self-check "sales" warns that no sampled listing names its seller (sales are then matched by price and stack size only); Goblin's haul looks too low or too high next to your own sales |
| Item levels | **unconfirmed (2.14.0):** a browse result's `itemKey.itemLevel` is the gear's level when it's above 0 (0 or missing for everything else), and the game's item tooltip line uses `ITEM_LEVEL` ("Item Level %d"). Otherwise the built-in data's level is used, and the tooltip line is added only when the game's tooltip has none | self-check "ilvl" says no gear result names its level (the data fills in); a tooltip shows the item level twice |
| Item counts | **unconfirmed (2.17.0):** `C_Item.GetItemCount(itemID, true)` (or the old `GetItemCount`) counts bags and bank, the bank once it has been opened, like retail. Shopping lists count what you've bought from it; without it, only the bags are counted | self-check "lists" fails (the count is under what the bags hold) or warns that there's no GetItemCount |
| Item keys | **unconfirmed (2.17.0):** `C_AuctionHouse.MakeItemKey(itemID)` gives an itemKey that `SendSearchQuery` takes, for a favorite's or a list item's live look (a random suffix is set on it by hand) | self-check "lists" warns; Refresh on Favorites and Check prices find nothing |
| Item data | Forever's items are the original game's (wow-classic-items); Forever's own new items aren't in the data and fall back to the game | an item shows "Not in the built-in data" |

## Open questions

- Is the replicate scan throttled per account or per character on Forever?
- Do Forever's auction houses ever merge factions (a neutral house)?
- Does `TooltipDataProcessor` reach every item tooltip on Forever (bags, links, the auction house's own list)?
