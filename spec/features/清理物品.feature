# 來源：FR-08、BR-05、BR-14、BR-15、BR-16、4.3 節、4.4 節、情境三
# 字串中的 \t 表示 Tab 控制字元（U+0009）；\uXXXX 表示該碼位的 Unicode 字元（林 為相容字元「林」，NFC 後為 U+6797「林」）
# 長度以 Unicode 字元數計算；失敗原因與 HTTP 狀態碼的對應見 spec.md 2.4 節
# API：清理一律使用 POST /clearances（BR-28）。「清理物品 X」即只含一個物品的批次清理：
# 整個請求不合法（金鑰、身分、清理者名稱、批次數量、重複物品）時操作失敗，沒有任何物品被清理；
# 個別物品不符合清理條件、不存在或狀態不是 in_fridge 時不算操作失敗，該物品列入略過清單並附原因
Feature: 清理物品
  管理員把已過期或已達管理清理期限的物品標記為已清理，並記錄清理者名稱與清理時間。

  Background:
    Given 系統中已有以下住戶：
      | label    |
      | 208-阿哲 |
    And 系統中已有以下物品：
      | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
      | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | 2026-12-20            | in_fridge |

  Rule: 清理物品必須附上有效的管理金鑰
    # 來源：BR-05、BR-31、2.3 節

    Example: 管理金鑰無效時無法清理
      Given 今天是 "2026-11-28"
      When 管理金鑰無效的使用者以清理者名稱 "舍監王小姐" 清理物品 "蛋糕"
      Then 操作因金鑰無效而失敗
      And 系統中的物品如下：
        | name | status    |
        | 蛋糕 | in_fridge |

    Example: 住戶無法清理物品
      Given 今天是 "2026-11-28"
      When 住戶 "208-阿哲" 以清理者名稱 "阿哲" 清理物品 "蛋糕"
      Then 操作因權限不足而失敗

    Example: 訪客未附金鑰時無法清理
      Given 今天是 "2026-11-28"
      When 訪客以清理者名稱 "路人" 清理物品 "蛋糕"
      Then 操作因權限不足而失敗

  Rule: 清理者名稱長度不可少於 1 字
    # 來源：BR-05

    Example: 清理者名稱為空時無法清理
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "" 清理物品 "蛋糕"
      Then 操作失敗

    Example: 1 字的清理者名稱可以清理
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "王" 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | status  | cleared_by |
        | 蛋糕 | cleared | 王         |

  Rule: 清理者名稱長度不可超過 20 字
    # 來源：BR-05

    Example: 20 字的清理者名稱可以清理
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "舍監王小姐舍監王小姐舍監王小姐舍監王小姐" 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | status  | cleared_by                               |
        | 蛋糕 | cleared | 舍監王小姐舍監王小姐舍監王小姐舍監王小姐 |

    Example: 21 字的清理者名稱無法清理
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "舍監王小姐舍監王小姐舍監王小姐舍監王小姐王" 清理物品 "蛋糕"
      Then 操作失敗

  Rule: 清理者名稱去除前後空白後再檢查長度與儲存
    # 釐清：FoodItem_文字欄位是否先去除前後空白再檢查長度

    Example: 前後有空白的清理者名稱以去除空白後的值儲存
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 " 舍監王小姐 " 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | cleared_by |
        | 蛋糕 | 舍監王小姐 |

    Example: 全由空白組成的清理者名稱無法清理
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "   " 清理物品 "蛋糕"
      Then 操作失敗

  Rule: 清理者名稱不可包含控制字元
    # 釐清：登記標籤_標籤是否必須符合房號加稱呼的格式

    Example: 含 Tab 控制字元的清理者名稱無法清理
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "舍監\t王小姐" 清理物品 "蛋糕"
      Then 操作失敗

  Rule: 清理者名稱只能包含中文字、英文字母、數字、空格與 - _ . ( ) % & ' 、，
    # 釐清：FoodItem_名稱標籤與清理者名稱的字數以何種單位計算
    # 由後端執行白名單驗證，不依賴前端

    Example: 含空格的清理者名稱可以清理
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "舍監 王小姐" 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | cleared_by  |
        | 蛋糕 | 舍監 王小姐 |

    Example: 含白名單外符號的清理者名稱無法清理
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "舍監王小姐★" 清理物品 "蛋糕"
      Then 操作失敗

  Rule: 清理者名稱以 NFC 正規化後再檢查與儲存
    # 釐清：FoodItem_名稱標籤與清理者名稱的字數以何種單位計算

    Example: 相容字元以正規化後的字元儲存
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "舍監林小姐" 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | cleared_by |
        | 蛋糕 | 舍監林小姐 |

  Rule: 未過期且未達管理清理期限的物品不會被清理，列入略過清單
    # 來源：BR-15、BR-28、4.4 節；釐清：FoodItem_是否限制物品的最長存放天數

    Example: 到期日當天仍算即將到期，不會被清理
      Given 今天是 "2026-11-25"
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "蛋糕"
      Then 回傳的略過清單如下：
        | name | reason                   |
        | 蛋糕 | 未過期且未達管理清理期限 |
      And 系統中的物品如下：
        | name | status    |
        | 蛋糕 | in_fridge |

    Example: 新鮮的物品不會被清理
      Given 今天是 "2026-11-21"
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "蛋糕"
      Then 回傳的略過清單如下：
        | name | reason                   |
        | 蛋糕 | 未過期且未達管理清理期限 |

    Example: 管理清理期限前一天且未過期，不會被清理
      Given 今天是 "2026-11-30"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 208-阿哲 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "醬料"
      Then 回傳的略過清單如下：
        | name | reason                   |
        | 醬料 | 未過期且未達管理清理期限 |

  Rule: 新鮮度為 expired 的物品可以清理
    # 來源：BR-15、4.4 節

    Example: 到期日隔天已過期，可以清理
      Given 今天是 "2026-11-26"
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | status  |
        | 蛋糕 | cleared |

  Rule: 今天大於等於管理清理期限的物品，即使未過期也可以清理
    # 釐清：FoodItem_是否限制物品的最長存放天數

    Example: 管理清理期限當天可以清理未過期的醬料
      Given 今天是 "2026-12-01"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 208-阿哲 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "醬料"
      Then 系統中的物品如下：
        | name | status  |
        | 醬料 | cleared |

  Rule: 只有狀態為 in_fridge 的物品可以清理，其他狀態的物品列入略過清單
    # 來源：BR-14、BR-28、4.4 節

    Example: 已取走的物品不會被清理
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status |
        | 布丁 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | taken  |
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "布丁"
      Then 回傳的略過清單如下：
        | name | reason                 |
        | 布丁 | 物品狀態不是 in_fridge |
      And 系統中的物品如下：
        | name | status |
        | 布丁 | taken  |

    Example: 已清理的物品不會再被清理
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  |
        | 布丁 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared |
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "布丁"
      Then 回傳的略過清單如下：
        | name | reason                 |
        | 布丁 | 物品狀態不是 in_fridge |

  Rule: 清理後物品狀態為 cleared，紀錄保留不刪除
    # 來源：FR-08、4.4 節、BR-16、情境三

    Example: 舍監清理阿哲的蛋糕
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | owner    | status  |
        | 蛋糕 | 208-阿哲 | cleared |

  Rule: 清理後記錄清理時間
    # 來源：FR-08、4.3 節

    Example: 清理時間為清理當下
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | cleared_at                |
        | 蛋糕 | 2026-11-28T10:00:00+08:00 |

  Rule: 清理後更新最後修改時間
    # 釐清：FoodItem_狀態變更時是否更新最後修改時間

    Example: 最後修改時間為清理當下
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | updated_at                |
        | 蛋糕 | 2026-11-28T10:00:00+08:00 |

  Rule: 清理後記錄清理者名稱
    # 來源：FR-08、BR-05、情境三

    Example: 清理者名稱為舍監王小姐
      Given 今天是 "2026-11-28"
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "蛋糕"
      Then 系統中的物品如下：
        | name | cleared_by |
        | 蛋糕 | 舍監王小姐 |

  Rule: 批次清理時，已過期或已達管理清理期限的物品標記為 cleared，並記錄清理時間、清理者名稱與最後修改時間
    # 釐清：清理物品_是否支援一次清理多個物品

    Example: 批次清理已過期的蛋糕與已達管理清理期限的舊醬料
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 舊醬料 | 208-阿哲 | packaged  | 2026-10-25 | 2027-05-01 | label         | 2027-04-28  | 2026-11-24            | in_fridge |
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以下物品：
        | name   |
        | 蛋糕   |
        | 舊醬料 |
      Then 系統中的物品如下：
        | name   | status  | cleared_at                | cleared_by | updated_at                |
        | 蛋糕   | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 | 2026-11-28T10:00:00+08:00 |
        | 舊醬料 | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 | 2026-11-28T10:00:00+08:00 |

  Rule: 批次清理時，不符合清理條件的物品維持原狀
    # 釐清：清理物品_是否支援一次清理多個物品

    Example: 未過期且未達管理清理期限的醬料、已取走的布丁不被修改
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    | updated_at                |
        | 醬料 | 208-阿哲 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge | 2026-11-01T08:00:00+08:00 |
        | 布丁 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | 2026-12-20            | taken     | 2026-11-23T08:00:00+08:00 |
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以下物品：
        | name |
        | 蛋糕 |
        | 醬料 |
        | 布丁 |
      Then 系統中的物品如下：
        | name | status    | cleared_at | cleared_by | updated_at                |
        | 醬料 | in_fridge |            |            | 2026-11-01T08:00:00+08:00 |
        | 布丁 | taken     |            |            | 2026-11-23T08:00:00+08:00 |

  Rule: 批次清理回傳成功清理清單，以及略過清單與各筆略過原因
    # 釐清：清理物品_是否支援一次清理多個物品
    # 略過原因對應清理的前置規則；實際錯誤碼於 docs/02-api-design.md 決定
    # 成功清單與略過清單各自依請求中的物品順序排列（spec.md 2.5.5）

    Example: 蛋糕清理成功，醬料與布丁被略過
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 208-阿哲 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
        | 布丁 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | 2026-12-20            | taken     |
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以下物品：
        | name |
        | 蛋糕 |
        | 醬料 |
        | 布丁 |
      Then 回傳的清理成功清單如下：
        | name |
        | 蛋糕 |
      And 回傳的略過清單如下：
        | name | reason                     |
        | 醬料 | 未過期且未達管理清理期限   |
        | 布丁 | 物品狀態不是 in_fridge     |

  Rule: 處理批次時發生資料庫故障等未預期錯誤，整批回滾，沒有任何物品被清理
    # 來源：BR-28、spec.md 2.5.5；預期的略過結果不回滾，只有未預期的錯誤才整批回滾

    Example: 處理第 2 個物品時資料庫故障
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      And 系統中已有 3 個屬於住戶 "208-阿哲" 且已過期的物品
      And 資料庫在處理批次中第 2 個物品時會發生故障
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以上 3 個物品
      Then 操作失敗
      And 失敗原因代碼為 "INTERNAL_SERVER_ERROR"
      And 系統中狀態為 "cleared" 的物品數量為 0

  Rule: 同一批次不得重複包含相同物品
    # 釐清：清理物品_是否支援一次清理多個物品

    Example: 批次中重複出現蛋糕時整批操作失敗
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以下物品：
        | name |
        | 蛋糕 |
        | 蛋糕 |
      Then 操作失敗
      And 系統中的物品如下：
        | name | status    |
        | 蛋糕 | in_fridge |

  Rule: 批次清理必須附上有效的管理金鑰
    # 來源：BR-05、BR-31；釐清：清理物品_是否支援一次清理多個物品
    # 清理者名稱的長度、字元與正規化規則與單筆清理相同

    Example: 管理金鑰無效時整批無法清理
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      When 管理金鑰無效的使用者以清理者名稱 "舍監王小姐" 批次清理以下物品：
        | name |
        | 蛋糕 |
      Then 操作因金鑰無效而失敗
      And 系統中的物品如下：
        | name | status    |
        | 蛋糕 | in_fridge |

  Rule: 批次清理至少要包含 1 個物品
    # 釐清：清理物品_批次清理的物品數量限制為何

    Example: 空的批次無法清理
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以下物品：
        | name |
      Then 操作失敗

  Rule: 批次清理最多包含 50 個物品
    # 釐清：清理物品_批次清理的物品數量限制為何

    Example: 剛好 50 個物品可以批次清理
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      And 系統中已有 50 個屬於住戶 "208-阿哲" 且已過期的物品
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以上 50 個物品
      Then 回傳的清理成功清單共 50 筆

    Example: 51 個物品無法批次清理，且沒有任何物品被清理
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      And 系統中已有 51 個屬於住戶 "208-阿哲" 且已過期的物品
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以上 51 個物品
      Then 操作失敗
      And 系統中狀態為 "cleared" 的物品數量為 0

  Rule: 批次中包含不存在的物品時，略過該筆並回報原因，其他物品照常處理
    # 釐清：清理物品_批次中包含不存在的物品時如何處理

    Example: 不存在的物品被略過，蛋糕照常清理
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以下物品：
        | name     |
        | 蛋糕     |
        | 不存在品 |
      Then 回傳的清理成功清單如下：
        | name |
        | 蛋糕 |
      And 回傳的略過清單如下：
        | name     | reason     |
        | 不存在品 | 物品不存在 |

  Rule: 清理與住戶取走同時送出時，先完成者成功，後到的清理略過該物品
    # 來源：BR-29；釐清：清理物品_住戶取走與管理員清理同時發生時如何處理
    # 實作以資料庫條件式更新（狀態仍為 in_fridge 且符合清理條件才更新），確保物品狀態只會從 in_fridge 改變一次

    Example: 住戶的取走先完成，管理員清理單一物品時略過該物品
      Given 今天是 "2026-11-28"
      And 住戶 "208-阿哲" 將物品 "蛋糕" 標記為已取走的請求先完成
      When 管理員以清理者名稱 "舍監王小姐" 清理物品 "蛋糕"
      Then 回傳的略過清單如下：
        | name | reason                 |
        | 蛋糕 | 物品狀態不是 in_fridge |
      And 系統中的物品如下：
        | name | status |
        | 蛋糕 | taken  |

    Example: 住戶的取走先完成，批次清理略過該物品
      Given 現在時間是 "2026-11-28T10:00:00+08:00"
      And 住戶 "208-阿哲" 將物品 "蛋糕" 標記為已取走的請求先完成
      When 管理員以清理者名稱 "舍監王小姐" 批次清理以下物品：
        | name |
        | 蛋糕 |
      Then 回傳的略過清單如下：
        | name | reason                 |
        | 蛋糕 | 物品狀態不是 in_fridge |
