# ChillTag 釐清策略總覽

> 本資料夾是 v0.3 規格釐清時的紀錄，統計數字為當時的狀態；v0.4 起的設計調整與細化以 [`spec.md`](../spec.md) 第 10.2～10.6 節為準，被 v0.4 取代的 17 項已在檔案開頭加註。

掃描對象：`spec/erm.dbml`（3 個實體）、`spec/features/*.feature`（10 個，209 條 Rule、305 個 Example）
第一輪：2026-11-07～08，32 項全部 Resolved
第二輪：2026-11-08～10，19 項全部 Resolved
第三輪：2026-11-10，7 項全部 Resolved
已歸檔：`.clarify/resolved/data/` 11 項、`.clarify/resolved/features/` 47 項

## 3.1 釐清項目統計

- 資料模型相關：0 項
- 功能模型相關：0 項
- 總計：0 項

## 3.2 優先級分佈

- High：0 項
- Medium：0 項
- Low：0 項

## 3.3 建議釐清順序

沒有待處理項目。

## 3.4 釐清策略說明

沒有待處理項目。

## 3.5 覆蓋度摘要

| 分類 | 狀態 | 釐清項目 | 說明 |
|---|---|:-:|---|
| A1 實體完整性 | Clear | 0 | Resident、FoodItem、FridgeSetting |
| A2 屬性定義 | Clear | 0 | 所有欄位都有型別與 note |
| A3 屬性值邊界條件 | Clear | 0 | 已釐清 |
| A4 跨屬性不變條件 | Clear | 0 | 已釐清 |
| A5 關係與唯一性 | Clear | 0 | 已釐清 |
| A6 生命週期與狀態 | Clear | 0 | 狀態轉換完整，含並行情境 |
| B1 功能識別 | Clear | 0 | 10 個功能，界線清楚 |
| B2 規則完整性 | Resolved | 0 | 可清理篩選的使用者限制與合法值 |
| B3 例子覆蓋度 | Clear | 0 | 每條 Rule 皆有 Example，無 #TODO |
| B4 邊界條件覆蓋 | Resolved | 0 | 看板管理清理期限狀態、已取走／已清理剩餘天數、提醒排序、設定值相同 |
| B5 錯誤與異常處理 | Resolved | 0 | 取走與清理並行；錯誤碼延後到 `docs/02-api-design.md` |
| C1 詞彙表 | Outstanding | 0 | 用語一致，不影響實作；延後到設計文件 |
| C2 術語衝突 | Clear | 0 | 沒有同義詞混用或同名異義 |
| D1 待決事項 | Clear | 0 | 規格內無 #TODO |
| D2 模糊描述 | Clear | 0 | 無未量化描述 |
