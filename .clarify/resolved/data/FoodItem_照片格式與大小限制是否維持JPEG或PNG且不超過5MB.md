# 釐清問題

物品照片與位置照片的限制是否維持 JPEG 或 PNG、不超過 5 MB？（spec.md 第 10 節 #8）

# 定位

ERM：FoodItem.item_photo、FoodItem.location_photo
Feature：新增包裝食品、新增無標示食品「照片格式須為 JPEG 或 PNG」「照片不可超過 5 MB」

# 多選題

| 選項 | 描述 |
|--------|-------------|
| A | 維持 JPEG／PNG、5 MB |
| B | JPEG／PNG／HEIC（iPhone 預設格式）、5 MB |
| C | JPEG／PNG／HEIC、10 MB |
| Short | 提供其他簡短答案（<=5 字）|

# 影響範圍

兩個新增 Feature 的照片格式與大小 Example；照片儲存介面。

# 優先級

Low

---
# 解決記錄

- **回答**：A - 維持 JPEG／PNG、5 MB（含），與辨識照片一致
- **更新的規格檔**：無（spec/erm.dbml 與兩個新增 Feature 已為此規則）
- **變更內容**：確認既有規格，不需修改。spec.md 第 10 節 #8 可標為已確認。
