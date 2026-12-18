# WoW: Forever's auction house, for addons

What Loot Goblin assumes about the client, where each assumption comes from, and how to confirm it. Update this when
the self-check, a screenshot or a source settles something. Last checked 2026-12-18.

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
| Whole silver | commodity prices must be whole silver, as on retail | posts refused with copper prices: keep **Prices in whole silver** on |
| Cut | 5% of the sale | Ledger's cut differs from 5% of the price |
| Factions | each faction has its own auction house (data is kept per realm and faction) | the same prices under both factions |
| Owned auctions | `OwnedAuctionInfo.buyoutAmount` is per item for both kinds | My auctions shows a stack's price as each |
| Mail | invoices from `GetInboxInvoiceInfo` ("seller", "buyer"); subjects from `AUCTION_EXPIRED_MAIL_SUBJECT` and `AUCTION_REMOVED_MAIL_SUBJECT` | Ledger stays empty after opening the mailbox |
| Disenchanting | not used yet: Forever's disenchant table isn't in the repo | (a later feature) |

## Open questions

- Is the replicate scan throttled per account or per character on Forever?
- Do Forever's auction houses ever merge factions (a neutral house)?
- Does `TooltipDataProcessor` reach every item tooltip on Forever (bags, links, the auction house's own list)?
