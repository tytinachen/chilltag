> **v0.4（2026-11-23）部分取代**：管理清理期限與最長存放天數的決定維持；修改最長存放天數改為只影響之後新增的物品，既有物品不重新計算（BR-22）。詳見 spec.md 第 10.2 節。

# 釐清問題

是否加入「物品最長存放 N 天」的規則？宿舍常有此規定，而包裝食品（例如醬料）的到期日可能在數個月後。（spec.md 第 10 節 #6）

# 定位

ERM：FoodItem.placed_on、FoodItem.expires_on；FoodItem Note 新鮮度定義
Feature：新增包裝食品、清理物品「只有新鮮度為 expired 的物品可以清理」

# 多選題

| 選項 | 描述 |
|--------|-------------|
| A | 不限制（維持目前暫定做法） |
| B | 限制包裝食品的到期日不可晚於放入日 + N 天，超過則新增失敗 |
| C | 不限制到期日，但放入超過 N 天即可被管理員清理 |
| Short | 提供其他簡短答案（<=5 字）|

# 影響範圍

可能新增 FoodItem 不變條件、新增包裝食品的前置 Rule、新鮮度定義與清理物品的前置 Rule；N 值需一併決定。

# 優先級

Medium

---
# 解決記錄

- **回答**：C - 不限制到期日，但放入超過 N 天即可被管理員清理。細節：
  - expires_on 維持原判斷；新增 management_expired_on = placed_on + N（管理清理期限）。
  - 達到管理清理期限後（today >= management_expired_on，期限當天即可），管理員可以清理，即使未過期。
  - N 預設 30，管理員可修改，範圍 1～365 的整數。
  - 修改 N 時，只重新計算 status = in_fridge 的物品；taken、cleared 維持原紀錄；批次更新使用資料庫交易，避免部分成功部分失敗。
- **更新的規格檔**：spec/erm.dbml、spec/features/清理物品.feature、新增包裝食品.feature、新增無標示食品.feature、修改最長存放天數.feature（新增）
- **變更內容**：
  - ERM：FoodItem 新增 management_expired_on；新增 FridgeSetting 實體（max_storage_days）；不變條件 8 改寫、新增 9。
  - 清理物品：原「只有新鮮度為 expired 的物品可以清理」拆為「未過期且未達管理清理期限的物品無法清理」「新鮮度為 expired 的物品可以清理」「今天大於等於管理清理期限的物品，即使未過期也可以清理」；Background 補 management_expired_on。
  - 兩個新增 Feature 新增「管理清理期限為放入日加最長存放天數」Rule。
  - 新增 Feature「修改最長存放天數」：8 條 Rule（管理金鑰、1～365、整數、更新值、重算 in_fridge、不動 taken/cleared、交易一致性）。
- **衍生待確認（本輪結束時回報）**：住戶在管理清理期限前是否收到提醒；看板與提醒清單是否顯示管理清理期限；看板「已過期」篩選是否包含已達管理清理期限的物品；spec.md 的 BR-15、FR-08 需同步修改。
