# 釐清問題

名稱、標籤、清理者名稱在檢查長度與儲存前，是否先去除前後空白？只有空白組成的字串如何處理？

# 定位

ERM：FoodItem.name、FoodItem.cleared_by、Resident.label
Feature：各功能的「長度不可少於 N 字」Rule

# 多選題

| 選項 | 描述 |
|--------|-------------|
| A | 去除前後空白後再檢查與儲存；全空白視為空字串 |
| B | 不處理，原樣檢查與儲存 |
| C | 原樣儲存，但全由空白組成時視為空字串 |
| Short | 提供其他簡短答案（<=5 字）|

# 影響範圍

各長度下限 Rule 可能新增「全空白」Example；影響標籤唯一性比對。

# 優先級

Low

---
# 解決記錄

- **回答**：A - 去除前後空白後再檢查與儲存；全空白視為空字串（提前處理，承接第 5 題「空白驗證」要求）
- **更新的規格檔**：spec/erm.dbml、spec/features/登記標籤.feature、新增包裝食品.feature、新增無標示食品.feature、修正物品.feature、清理物品.feature
- **變更內容**：Resident.label、FoodItem.name、FoodItem.cleared_by note 補充去除前後空白規則；5 個 Feature 各新增 1 條 Rule、2 個 Example（去除空白後儲存、全空白操作失敗）；表格新增慣例「以 "" 包住的值表示原樣字串」。
