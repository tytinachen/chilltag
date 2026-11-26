# 來源：FR-09、BR-03、BR-04、BR-14、BR-16、BR-29、BR-31、4.3 節、4.4 節、情境一
# API：POST /takeouts（body 帶 item_id），只供物品主人使用（修正名稱、到期日等另見「修正物品」）
# 失敗原因與 HTTP 狀態碼的對應見 spec.md 2.4 節
Feature: 標記已取走
  住戶把自己冰箱中的物品標記為已取走。

  Background:
    Given 系統中已有以下住戶：
      | label    |
      | 305-小林 |
      | 512-小美 |
    And 系統中已有以下物品：
      | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
      | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |

  Rule: 標記取走必須附上有效的擁有者金鑰
    # 來源：BR-03、BR-31

    Example: 訪客未附金鑰時無法標記取走
      Given 今天是 "2026-11-12"
      When 訪客將物品 "鮮奶" 標記為已取走
      Then 操作因權限不足而失敗

    Example: 擁有者金鑰無效時無法標記取走
      Given 今天是 "2026-11-12"
      When 擁有者金鑰無效的使用者將物品 "鮮奶" 標記為已取走
      Then 操作因金鑰無效而失敗

  Rule: 管理金鑰不能標記取走
    # v0.5：管理金鑰呼叫住戶專用的操作時，操作因權限不足而失敗（BR-31、2.4 節）

    Example: 管理員無法代主人標記取走
      Given 今天是 "2026-11-12"
      When 管理員將物品 "鮮奶" 標記為已取走
      Then 操作因權限不足而失敗
      And 系統中的物品如下：
        | name | status    |
        | 鮮奶 | in_fridge |

  Rule: 住戶只能標記自己的物品為已取走
    # 來源：BR-04、2.1 節

    Example: 標記他人的物品為已取走
      Given 今天是 "2026-11-12"
      When 住戶 "512-小美" 將物品 "鮮奶" 標記為已取走
      Then 操作因權限不足而失敗
      And 系統中的物品如下：
        | name | status    |
        | 鮮奶 | in_fridge |

  Rule: 只有狀態為 in_fridge 的物品可以標記為已取走
    # 來源：BR-14、4.4 節

    Example: 已取走的物品無法再標記取走
      Given 今天是 "2026-11-12"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status |
        | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  |
      When 住戶 "305-小林" 將物品 "優格" 標記為已取走
      Then 操作因狀態衝突而失敗

    Example: 已清理的物品無法標記取走
      Given 今天是 "2026-11-12"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  |
        | 優格 | 305-小林 | packaged  | 2026-11-01 | 2026-11-05 | label         | 2026-11-02  | cleared |
      When 住戶 "305-小林" 將物品 "優格" 標記為已取走
      Then 操作因狀態衝突而失敗

  Rule: 已過期或已達管理清理期限的物品，主人仍可以標記為已取走
    # 來源：BR-14；主人自己拿出就標記已取走，不論吃掉或丟掉；「已清理」只用於管理員清理

    Example: 小林拿出已過期的鮮奶
      Given 今天是 "2026-11-20"
      When 住戶 "305-小林" 將物品 "鮮奶" 標記為已取走
      Then 系統中的物品如下：
        | name | status |
        | 鮮奶 | taken  |

    Example: 小林拿出已達管理清理期限、尚未過期的醬料
      Given 今天是 "2026-12-01"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 305-小林 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
      When 住戶 "305-小林" 將物品 "醬料" 標記為已取走
      Then 系統中的物品如下：
        | name | status |
        | 醬料 | taken  |

  Rule: 標記取走後物品狀態為 taken，紀錄保留不刪除
    # 來源：4.4 節、BR-16、情境一

    Example: 小林喝完鮮奶後標記取走
      Given 今天是 "2026-11-12"
      When 住戶 "305-小林" 將物品 "鮮奶" 標記為已取走
      Then 系統中的物品如下：
        | name | owner    | status |
        | 鮮奶 | 305-小林 | taken  |

  Rule: 標記取走後記錄取走時間
    # 來源：4.3 節

    Example: 取走時間為標記當下
      Given 現在時間是 "2026-11-12T20:00:00+08:00"
      When 住戶 "305-小林" 將物品 "鮮奶" 標記為已取走
      Then 系統中的物品如下：
        | name | taken_at                  |
        | 鮮奶 | 2026-11-12T20:00:00+08:00 |

  Rule: 標記取走後更新最後修改時間
    # 釐清：FoodItem_狀態變更時是否更新最後修改時間

    Example: 最後修改時間為標記當下
      Given 現在時間是 "2026-11-12T20:00:00+08:00"
      When 住戶 "305-小林" 將物品 "鮮奶" 標記為已取走
      Then 系統中的物品如下：
        | name | updated_at                |
        | 鮮奶 | 2026-11-12T20:00:00+08:00 |

  Rule: 取走與管理員清理同時送出時，先完成者成功，後到的取走因狀態衝突而失敗
    # 來源：BR-29；釐清：清理物品_住戶取走與管理員清理同時發生時如何處理
    # 實作以資料庫條件式更新（狀態仍為 in_fridge 才更新），確保物品狀態只會從 in_fridge 改變一次

    Example: 管理員的清理先完成，住戶的取走失敗
      Given 今天是 "2026-11-15"
      And 管理員以清理者名稱 "舍監王小姐" 清理物品 "鮮奶" 的請求先完成
      When 住戶 "305-小林" 將物品 "鮮奶" 標記為已取走
      Then 操作因狀態衝突而失敗
      And 系統中的物品如下：
        | name | status  |
        | 鮮奶 | cleared |
