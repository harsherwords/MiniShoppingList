# MiniShoppingList

Save vendor items in **World of Warcraft: Forever** and see what you still need to buy, where to buy it, and how much it costs.

[Download](https://github.com/harsherwords/MiniShoppingList/releases/latest) · [Install](#install) · [Shopping list](#shopping-list) · [Vendor tracking](#vendor-tracking) · [Waylaid Crates](#waylaid-crates) · [Changelog](CHANGELOG.md)

![The MiniShoppingList window showing Total Needed, a populated Enchant Formulas category, vendor waypoints, and three ranked Waylaid Crate plans](images/shopping-list.png)

## Install

1. Download **`MiniShoppingList.zip`** from the latest [GitHub Release](https://github.com/harsherwords/MiniShoppingList/releases/latest).
2. Extract it into `World of Warcraft/_forever_/Interface/AddOns/`. The archive contains the addon folder. Confirm that the extracted TOC is at this path.

   ```text
   World of Warcraft/_forever_/Interface/AddOns/MiniShoppingList/MiniShoppingList.toc
   ```

3. Launch Forever, enable **MiniShoppingList** in the AddOns list, and enter `/minilist`. When upgrading an existing installation, run `/reload` if the client is open.

For a manual install from source, copy the [inner MiniShoppingList folder](MiniShoppingList/) into `Interface/AddOns/`.

## Shopping list

- Click **+** on a vendor item to save it in **Unsorted**. Click **−** to remove it. Buying the same item from a vendor, including a different vendor, also clears a matching entry.
- Create and collapse categories, and use the arrows on each item to move it. Empty custom categories can be deleted. Items are saved per character unless you move them to **Global**.
- Check **Total Needed** for the gold, currencies, and trade items on your list alongside the amounts you have on you.
- Hover for the item tooltip or Shift-click to link the item in chat. **Go To Waypoint** uses the position recorded during the vendor visit to set a world-map pin where supported. With TomTom enabled, it also sets the navigation arrow.

## Vendor tracking

Click **Track Vendor** on a merchant window to save the vendor’s catalog. Open **Vendor Tracking** beside your shopping list to expand a saved vendor, search item names across all saved catalogs, or add items without revisiting the vendor.

Known recipes are marked **Already Known**. Use **Hide Already Known** to filter them out, including from search results. The **−** beside a vendor removes the saved catalog while preserving items on your shopping list.

![Innkeeper Allison's merchant window showing item prices, green plus buttons for saving items, and the Track Vendor button](images/vendor.png)

## Waylaid Crates

Enable **Waylaid Crates** in the shopping window header to switch the right pane to the Merchant’s Favor planner. With **AuctionDB (AHDB)** enabled, it uses the latest recorded buyouts for empty crates and their fill materials.

The planner subtracts the Favor you already have from **Total Needed**. It ranks up to three crate mixes for the remaining amount, shows the required materials, and compares plans using only 30- or 40-Favor crates. Estimated costs use recorded unit prices and base Favor rewards. Crate and bundle data come from the [Forever crate catalog](https://timesaver.gg/tools/wow-forever/merchants-favor/waylaid-crates).
