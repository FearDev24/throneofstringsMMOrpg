# Player market (D-057)

Server: `server/scripts/market/market_service.gd`. Client: `client/scripts/ui/market_window.gd`
(opened with the **Market** button of the depot window). Tests: `tests/unit/test_market.gd`.
Saved in `<data>/market/market.json` after every change.

## How it works
- Open a depot, press **Market**. You can only trade while standing at a depot.
- **Browse:** what is on offer (lowest sell price, highest buy price), the items in your depot,
  and a search over every tradeable item. **Open** an item to see its offers and statistics
  (trades of the last 30 days: amount, average, lowest, highest).
- **Sell offer:** the items leave your depot when the offer is made.
- **Buy offer:** the money for the whole offer is paid with the coins in your backpack when the
  offer is made (docs/MONEY.md).
- **Accepting** an offer: choose an amount (any part of it) or **All**. The trade happens at the
  offer's price. Bought items arrive in your depot (deliveries ignore the depot's slot limit);
  the money of a sale arrives as coins in the seller's depot (or the backpack, when the seller
  accepts a buy offer).
- **Fee:** 2% of the offer's total, at least 20 and at most 1,000,000 gold, paid when the offer is
  made. It is never returned.
- **Cancel** (My offers): what is left comes back (items to the depot, gold to the purse).
- **Expiry:** offers last 30 days, then what is left comes back the same way.
- **Offline:** if the other side is offline, their gold or items wait in the market and are
  delivered at their next login.
- Items with a tier (docs/FORGE.md) are listed separately per tier; the tier goes with the item.

## Limits
- 100 active offers per character; amount 1-10,000; price 1-100,000,000 gold per item.
- Quest items and training gear (charged items) cannot be traded.
- You cannot accept offers of your own account.

## Safety
- The client only sends "create / accept / cancel this". The server checks the depot
  distance, the item, the tier, the amounts, the gold and who owns the offer.
- Every offer, trade, cancel and expiry is logged (`market` channel). Both sides are saved
  right after a trade.
