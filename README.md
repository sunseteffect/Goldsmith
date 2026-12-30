# Goldsmith

A World of Warcraft addon that tells you what to craft for gold, on which character, and how to get the materials, then tracks what you actually earned.

Most players don't want to study the auction house. Goldsmith gives you a short list: **Do this next**.

## What it does
- **Do this next:** the best crafts right now, where to spend concentration, cooldowns ready to use, salvage worth doing, finished crafts to post, and materials selling cheap. How many to make follows how fast your own batches sell: more when they sell out quickly, fewer when they slow down. Gear you haven't sold yet starts at one. Suggestions are kept to solid bets: a craft has to make a profit *and* sell. When they cost more than a character has, the best return per gold comes first and the rest waits for gold.
- **Crafts:** every recipe your characters know, costed with each character's own stats (multicraft and resourcefulness) and the cheapest mix of material qualities for each tier, with and without concentration. Show Recommended, All crafts, or Not learned yet (recipes you haven't learned, with what they'd earn and where to learn them). Hide gear, show only crafts that still give a skill point (Forever), search (type cooldown for every recipe with a cooldown), or ignore items you never want to see. Each craft shows how well it sells (Sells, Slow or Hardly sells) and how many you have: bags, banks, mail and your AH listings, on every character. Right-click a column name to hide or show columns (Crafts, Queue, Items and History); Crafts shows Make and Batch profit (how many to make and what that batch earns), and has AH price, Break-even, Vs usual and Listed to show; Items has Listed, Vs usual, Break-even and Sell all; History has Character, Each and ROI. Drag the window's bottom-right corner to make it wider, for more columns at once.
- **Planner:** for any craft, whether to buy, craft, mill or prospect each material (right-click one to choose another way, remembered for every plan, or which item to salvage for it; salvaging on another character only when you pick it). Settings > Suggestions > Make materials when it saves sets how much cheaper making one must be, or Never to always buy, and a Craft button that walks you through each step. What to craft is picked on today's prices; the plan's profit is on what your materials cost you. Shopping lists cover the unlucky case, so one trip is always enough.
- **Queue:** queue crafts on each character and shop for all of them at once; right-click a craft in Overview or Characters to queue it in one click, or in Crafts to queue the Make number or choose how many. Then press Craft next (or its key binding) to work through them: mill, make materials, then craft. A material several crafts need is made for all of them in one go. One only another of your characters can make (your blacksmith's buckle for your tailor's belt) goes on their queue, and the mailbox panel sends it over. The queue panel lists your stops before crafting (AH, mailbox, bank, vendor); tick Directions to pin the next vendor or bank on your map. Its pin keeps it on screen with the profession closed. A button swaps in the profession tool that suits the next craft.
- **Shopping:** Goldsmith scans the AH itself for every price. **Buy next** buys your queue's materials one item at a time right from the AH, for this character or every character's queue, and warns you when the AH asks more than the plan counted on. The vendor panel buys the exact vendor materials in one click. At the mailbox, a panel sends each character what their queue needs ; at the bank, one click puts it in the warband bank instead (retail). To keep a character's bank out of it, turn off Settings > Buy next > Use what's in the bank (set for each character): its plans and Buy next count only bags and mail. (Or send the list to Auctionator: turn its button on in Settings.)
- **Before you lose gold:** a raid warning and a popup when a craft you're buying for would lose money (Buy next asks twice). The AH's sell screen and Auctionator's Selling tab show your break-even and the profit each at the price you type; posting under it gets a red line in chat. Break-even counts only the gold you spent, so what you mine or gather is free. A queued craft whose price fell says Now a loss, and Craft next asks once.
- **Sell now:** when something you've held for days sells above break-even, a green line in chat, a notice and a Do this next card tell you. On the Items tab's Held board those go first; mark anything you keep for yourself (potions you use) and it's left out.
- **Salvage:** milling, prospecting, crushing and recycling as profit rows, from the yields you actually get. The planner shows whether salvaging beats buying.
- **Characters:** a to-do list for each alt, with their professions, concentration and craft cooldowns. Cooldowns that are ready and worth making show up in Do this next.
- **Items and History:** prices and price history, Craft it into on an item's page (every recipe that uses it, with its profit: sell it or craft it?), your stock across bags, banks and the warband bank (In stock), every sale, purchase, deposit and craft with real profit after the AH cut (crafts kept 90 days; search History by item or pick dates), and your total gold over time with where it is. Collecting AH sales from the mailbox lists what each sold for, then the total. Cheap materials suggests stock-ups from what you actually use; right-click one to queue it for Buy next. Settings > History > Export copies every sale, purchase and deposit for Excel or Google Sheets, for all dates or only some.
- **Stats:** lifetime numbers to compare with friends: a Goldsmith title earned by profit, best sale, best day, profit streaks, biggest mailbox haul, multicraft procs, your most profitable professions and characters, and how much of the profit it expected Goldsmith's suggestions made.
- **Themes:** Settings > Display > Theme picks Goldsmith's own dark look, the game's own windows and buttons, Alliance, Horde, or Match my faction. Coin icons shows money with the game's coins.
- **Hovers that explain themselves:** hovers stay short, just the numbers. Hold Ctrl over one to see what each number means and how it's worked out.

## Requirements
- English game client (other languages aren't supported yet)
- [Goldsmith Data](https://github.com/sunseteffect/GoldsmithData): region-wide AH prices for US, EU, KR and TW, refreshed daily, and how well each item sells. CurseForge installs it with Goldsmith.

## WoW Forever
Goldsmith works in WoW Forever with the same install. Forever has no Goldsmith Data, so prices come from your own AH scans: press **Scan the AH** first. Parts of Midnight that Forever doesn't have (concentration, material qualities, crafting orders) stay hidden, and money reads in silver and copper.

Made for Forever:
- **Buy under value:** after a scan, the AH panel lists things that cost less than they're worth, with the gold and ROI of each: sell to a vendor (V), or disenchant (DE) if one of your characters can. Click once to load one, again to buy it, only at the scan's price. It shows only what your gold covers, and stays up to 20 minutes. Settings > Buy under value picks what it lists and the least it must make.
- **Disenchanting:** hovers say when gear is worth more disenchanted than sold. A panel lists everything worth disenchanting, what the pile usually makes and the chance it loses money. It opens when you place an Arcane Salvager, from Do this next, with its key or with `/gsm de`. One click or key press disenchants the next item. The bank and mailbox panels help get gear from your other characters to your enchanter. Goldsmith logs your results and learns from them.
- **Crafts to disenchant:** a craft worth more disenchanted than sold is marked DE and priced that way. Settings > Suggestions turns it off.
- **Neutral AH** (both off by default): flips from the neutral AH that sell for more at your faction's (marked AH), and plans that buy materials there when they're cheaper.
- **Flips count:** what you buy on the AH and sell to a vendor, or on an AH again, counts in your profit and in Stats.
- **The bank:** Forever crafts from your bags only. The Queue tab says what to take out of the bank for the whole queue, and at the bank Take all moves just that much. Or turn off Settings > Buy next > Use what's in the bank to buy fresh and leave the bank alone.
- **Failed posts:** Forever drops an item auction with copper in its price. Goldsmith tells you, so use whole silver.
- **Worth a try:** crafts that make a profit but haven't shown they sell yet, on the Overview. Make one or two and list them; one that sells moves to the best crafts.
- **Price history for every item:** each scan saves a day's price for everything it sees, so any item's page has a chart and usual price.
- **Each AH's prices kept apart:** a scan at Booty Bay, Gadgetzan or Everlook doesn't change your prices, and Horde and Alliance characters each keep their own AH's.
- **Sales count when they sell:** "A buyer has been found" counts right away, so how many to make doesn't wait for you to take the gold from the mail.
- **Waylaid Crates:** the tooltip says what filling one costs at today's prices, each material it takes, cheapest first.
- **Craftsman's Writs:** the tooltip says what completing one costs at the AH price of the item it asks for, the rep it gives, the cost per point of rep, and where it's handed in with the zone's levels.
- **Trade company tab:** Durotar Supply & Logistics (Horde) or Azeroth Commerce Authority (Alliance). Every Craftsman's Writ this character hasn't done (each is once per character; right-click one > Already done if it still shows) and every Waylaid Crate, with what it costs today, the coin pouch or crate pay taken off, and the cost per rep or per Merchant's Favor. Sort by any column, group writs by hand-in zone or by area (zones next to each other) to do several in one trip, hide zones over your level. Settings > Display > Trade company turns it off.
- **Enchants:** on the Crafts tab with what their materials cost and their skill-up color. They can't go on the AH, so in a trade, charge at least the cost.
- **Skill-ups:** a craft's hover says when it turns yellow, green and grey, and about how many crafts to the next color.
- **Not learned yet:** what you can learn now that makes gold or still gives a skill point, and what's coming up to 25 skill ahead (a red "Needs" until you get there). Hover one for the trainers and vendors you've opened that teach it, with zone and cost; right-click to pin it on your map. With the What's Training? addon installed, it also knows places you haven't been: vendors, quests and drops. "~" is an estimate. A search finds the rest.

## Using Auctionator?
Not needed: Goldsmith scans the AH itself and Buy next does the shopping. If you have it, Goldsmith reads its scans, and its Selling tab shows Goldsmith's break-even. To shop with Auctionator's shopping lists instead, turn on Settings > Send to Auctionator button.

## If you already use TSM
Not needed: Goldsmith Data covers prices and how well each item sells. If TradeSkillMaster and its desktop app are installed anyway, Goldsmith uses TSM's region sales per day and sale rates instead of Goldsmith Data's Sells / Slow / Hardly sells, plus prices between your AH scans and a check on listings far from the usual price.

## Getting started
1. Install Goldsmith (with Goldsmith Data), then log in.
2. Open each of your professions once so Goldsmith can load your recipes.
3. For live prices, open the auction house and press **Scan the AH**. Until then, Goldsmith Data's prices fill in.
4. Type `/gsm` or click the minimap button. The Overview shows a checklist until you're set up.

Repeat step 2 on each alt with professions.

## Commands
- `/gsm`: show or hide the window
- `/gsm help`: list every command
- `/gsm setup`: show the getting started checklist again
- `/gsm report`: copy a bug report to paste into a GitHub issue
- `/gsm de`: gear to disenchant (Forever)

You can also set keys for opening Goldsmith, Craft next, Buy next and, on Forever, Disenchant next in the game's Key Bindings, in their own Goldsmith section.

## Good to know
- Goldsmith never crafts, buys or posts on its own. Every craft and every purchase is one press of a button or key.
- Posting your crafts on the AH is up to you.
- Items you sell to a player in the trade window count as sales, with no AH cut. Items you get in the trade count at their AH price. Trades with your own characters and enchants for a tip don't count.
- Characters on more than one realm group: material prices from your AH scan count everywhere in your region (one AH for the whole region), gear prices only on the realms they came from.

## Support and feedback
- Found a bug or have an idea? [Leave a comment on CurseForge](https://www.curseforge.com/wow/addons/goldsmith-crafting-profit-planner/comments), or [open an issue on GitHub](https://github.com/sunseteffect/Goldsmith/issues) if you use it. In game, Settings > Support and feedback has both links and a Copy bug report button that gathers the details for you.
- Goldsmith is free. If it makes you gold and you'd like to say thanks, you can [buy the goldsmith a mana potion on Ko-fi](https://ko-fi.com/the_goldsmith).

## License
All rights reserved. You're welcome to use Goldsmith, read the code, report bugs and suggest changes; copying or republishing it needs permission. See [LICENSE](LICENSE).
