# 來源：FR-06、BR-03、BR-17、4.4 節、情境一、情境三
# 表格中空白欄位表示該欄位沒有值；物品表格未列 management_expired_on 時，其值為 placed_on + 30 天（預設最長存放天數）
Feature: 查詢提醒清單
  住戶查詢自己的提醒清單：(a) 自己冰箱中「即將到期」與「已過期」的物品；
  (b) 自己冰箱中即將達到或已達到管理清理期限的物品；
  (c) 自己在清理時間起未滿 168 小時內被清理的物品，附清理時間與清理者名稱。

  Background:
    Given 系統中已有以下住戶：
      | label    |
      | 305-小林 |
      | 512-小美 |
      | 208-阿哲 |

  Rule: 查看提醒必須附上有效的擁有者金鑰
    # 來源：BR-03、BR-31；失敗原因與 HTTP 狀態碼的對應見 spec.md 2.4 節

    Example: 訪客未附金鑰時無法查詢
      Given 今天是 "2026-11-11"
      When 訪客查詢提醒清單
      Then 操作因權限不足而失敗

    Example: 擁有者金鑰無效時無法查詢
      Given 今天是 "2026-11-11"
      When 擁有者金鑰無效的使用者查詢提醒清單
      Then 操作因金鑰無效而失敗

  Rule: 管理金鑰不能查詢提醒清單
    # v0.5：管理金鑰呼叫住戶專用的操作時，操作因權限不足而失敗（BR-31、2.4 節）

    Example: 管理員查詢提醒清單
      Given 今天是 "2026-11-11"
      When 管理員查詢提醒清單
      Then 操作因權限不足而失敗

  Rule: 自己冰箱中新鮮度為 expiring 的物品列入提醒清單
    # 來源：FR-06、4.4 節、情境一

    Example: 開始提醒日當天，鮮奶列入提醒
      Given 今天是 "2026-11-11"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status    | freshness | expires_on | cleared_at | cleared_by |
        | 鮮奶 | in_fridge | expiring  | 2026-11-14 |            |            |

    Example: 到期日當天，鮮奶仍以即將到期列入提醒
      Given 今天是 "2026-11-14"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status    | freshness | expires_on | cleared_at | cleared_by |
        | 鮮奶 | in_fridge | expiring  | 2026-11-14 |            |            |

  Rule: 自己冰箱中新鮮度為 expired 的物品每天持續列入提醒清單，直到主人取走或管理員清理
    # 來源：FR-06、BR-17、4.4 節；管理員通常月底才清理，在那之前物品仍在冰箱中，主人每天都會看到提醒

    Example: 到期日隔天，鮮奶以已過期列入提醒
      Given 今天是 "2026-11-15"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status    | freshness | expires_on | cleared_at | cleared_by |
        | 鮮奶 | in_fridge | expired   | 2026-11-14 |            |            |

    Example: 過期 20 天、管理員尚未清理，鮮奶仍列入提醒
      Given 今天是 "2026-12-04"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status    | freshness | days_left |
        | 鮮奶 | in_fridge | expired   | -20       |

    Example: 主人取走已過期的鮮奶後，不再列入提醒
      Given 今天是 "2026-12-04"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status | taken_at                  |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  | 2026-12-03T20:00:00+08:00 |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單為空

    Example: 管理員清理已過期的鮮奶後，改以已清理列入提醒
      Given 現在時間是 "2026-12-04T09:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | cleared | 2026-11-30T10:00:00+08:00 | 舍監王小姐 |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status  | freshness | cleared_at                | cleared_by |
        | 鮮奶 | cleared |           | 2026-11-30T10:00:00+08:00 | 舍監王小姐 |

  Rule: 提醒清單中冰箱中的物品附剩餘天數，為到期日減今天的日期差，到期日當天為 0，已過期為負數
    # 來源：情境一；釐清：查詢提醒清單_提醒清單是否回傳剩餘天數

    Example: 即將到期、今天到期與已過期的剩餘天數
      Given 今天是 "2026-11-14"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-10 | 2026-11-17 | label         | 2026-11-14  | in_fridge |
        | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
        | 布丁 | 305-小林 | packaged  | 2026-11-07 | 2026-11-12 | label         | 2026-11-09  | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | freshness | expires_on | days_left |
        | 鮮奶 | expiring  | 2026-11-17 | 3         |
        | 優格 | expiring  | 2026-11-14 | 0         |
        | 布丁 | expired   | 2026-11-12 | -2        |

  Rule: 新鮮度為 fresh 且管理清理期限狀態為空的物品不列入提醒清單
    # 來源：FR-06、4.4 節；釐清：查詢提醒清單_接近或達到管理清理期限的物品是否列入提醒清單

    Example: 開始提醒日前一天、距管理清理期限還很久，鮮奶不列入提醒
      Given 今天是 "2026-11-10"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | 2026-12-07            | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單為空

  Rule: 管理清理期限前 3 天起，冰箱中的物品列入提醒清單，管理清理期限狀態為 approaching
    # 釐清：查詢提醒清單_接近或達到管理清理期限的物品是否列入提醒清單
    # 管理清理期限與食品到期日分開判斷：approaching 為 management_expired_on − 3 天 ≤ 今天 < management_expired_on

    Example: 管理清理期限前 3 天，未過期的醬料列入提醒
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 305-小林 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status    | freshness | management_status |
        | 醬料 | in_fridge | fresh     | approaching       |

    Example: 管理清理期限前 4 天，醬料不列入提醒
      Given 今天是 "2026-11-27"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 305-小林 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單為空

  Rule: 今天大於等於管理清理期限時，冰箱中的物品每天持續列入提醒清單，管理清理期限狀態為 reached，直到主人取走或管理員清理
    # 釐清：查詢提醒清單_接近或達到管理清理期限的物品是否列入提醒清單

    Example: 管理清理期限當天，未過期的醬料以已達期限列入提醒
      Given 今天是 "2026-12-01"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 305-小林 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status    | freshness | management_status |
        | 醬料 | in_fridge | fresh     | reached           |

    Example: 已達管理清理期限 19 天、管理員尚未清理，醬料仍列入提醒
      Given 今天是 "2026-12-20"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 305-小林 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status    | freshness | management_status |
        | 醬料 | in_fridge | fresh     | reached           |

  Rule: 同一物品在提醒清單只出現一列，同時帶新鮮度與管理清理期限狀態
    # 釐清：查詢提醒清單_接近或達到管理清理期限的物品是否列入提醒清單

    Example: 已過期且已達管理清理期限的優格只出現一列
      Given 今天是 "2026-12-08"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | 2026-12-07            | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status    | freshness | management_status |
        | 優格 | in_fridge | expired   | reached           |

    Example: 即將到期但距管理清理期限還很久，管理清理期限狀態為空
      Given 今天是 "2026-11-11"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | 2026-12-07            | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status    | freshness | management_status |
        | 鮮奶 | in_fridge | expiring  |                   |

  Rule: 已取走的物品不列入提醒清單
    # 來源：FR-06

    Example: 鮮奶已取走後不列入提醒
      Given 今天是 "2026-11-12"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單為空

  Rule: 提醒清單只列出主人自己的物品
    # 來源：BR-17、2.1 節

    Example: 小林的提醒清單不包含小美的咖哩飯
      Given 今天是 "2026-11-09"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-07 | 2026-11-10 | type_default  | 2026-11-09  | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單為空

  Rule: 被清理的物品在清理時間起未滿 168 小時內列入提醒清單，附清理時間與清理者名稱
    # 來源：FR-06、BR-17、情境三；釐清：查詢提醒清單_被清理物品列入提醒的7天如何計算邊界
    # 列入條件：清理時間 ≤ 現在時間 < 清理時間 + 168 小時

    Example: 阿哲隔天查看，蛋糕已被清理
      Given 現在時間是 "2026-11-29T09:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
      When 住戶 "208-阿哲" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status  | freshness | expires_on | cleared_at                | cleared_by |
        | 蛋糕 | cleared |           | 2026-11-25 | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |

    Example: 清理後未滿 168 小時仍列入提醒
      Given 現在時間是 "2026-12-05T09:59:59+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
      When 住戶 "208-阿哲" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status  | freshness | expires_on | cleared_at                | cleared_by |
        | 蛋糕 | cleared |           | 2026-11-25 | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |

    Example: 清理後剛好滿 168 小時不再列入提醒
      Given 現在時間是 "2026-12-05T10:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
      When 住戶 "208-阿哲" 查詢提醒清單
      Then 回傳的提醒清單為空

  Rule: 提醒清單中冰箱中的物品排在被清理的物品前面
    # 釐清：查詢提醒清單_提醒清單的排序方式為何

    Example: 即將到期的優格排在被清理的蛋糕前面
      Given 現在時間是 "2026-11-29T09:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | cleared_at                | cleared_by |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared   | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
        | 優格 | 208-阿哲 | packaged  | 2026-11-23 | 2026-11-30 | label         | 2026-11-27  | in_fridge |                           |            |
      When 住戶 "208-阿哲" 查詢提醒清單
      Then 回傳的提醒清單依序如下：
        | name | status    |
        | 優格 | in_fridge |
        | 蛋糕 | cleared   |

  Rule: 提醒清單中已達管理清理期限的物品排在其他冰箱中的物品前面
    # 釐清：查詢提醒清單_管理清理期限狀態是否影響排序
    # reached 的物品之間仍依剩餘天數由少到多排序（使用者已確認）

    Example: 已達管理清理期限的醬料排在即將到期的鮮奶前面
      Given 今天是 "2026-11-30"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-26 | 2026-12-03 | label         | 2026-11-30  | 2026-12-26            | in_fridge |
        | 醬料 | 305-小林 | packaged  | 2026-10-31 | 2027-05-01 | label         | 2027-04-28  | 2026-11-30            | in_fridge |
      When 住戶 "305-小林" 查詢提醒清單
      Then 回傳的提醒清單依序如下：
        | name | management_status | days_left |
        | 醬料 | reached           | 152       |
        | 鮮奶 |                   | 3         |

  Rule: 提醒清單中冰箱中的物品，在同一組內依剩餘天數由少到多排序
    # 釐清：查詢提醒清單_提醒清單的排序方式為何；「同一組」指已達管理清理期限、未達管理清理期限兩組

    Example: 已過期的奶茶排在即將到期的優格前面
      Given 現在時間是 "2026-11-29T09:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 優格 | 208-阿哲 | packaged  | 2026-11-23 | 2026-11-30 | label         | 2026-11-27  | in_fridge |
        | 奶茶 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-27 | label         | 2026-11-24  | in_fridge |
      When 住戶 "208-阿哲" 查詢提醒清單
      Then 回傳的提醒清單依序如下：
        | name | days_left |
        | 奶茶 | -2        |
        | 優格 | 1         |

  Rule: 提醒清單中被清理的物品依清理時間由新到舊排序
    # 釐清：查詢提醒清單_提醒清單的排序方式為何

    Example: 較晚清理的蛋糕排在布丁前面
      Given 現在時間是 "2026-11-29T09:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 布丁 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-24 | label         | 2026-11-21  | cleared | 2026-11-27T10:00:00+08:00 | 舍監王小姐 |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
      When 住戶 "208-阿哲" 查詢提醒清單
      Then 回傳的提醒清單依序如下：
        | name | cleared_at                |
        | 蛋糕 | 2026-11-28T10:00:00+08:00 |
        | 布丁 | 2026-11-27T10:00:00+08:00 |

  Rule: 提醒清單中被清理的物品，剩餘天數為空
    # 釐清：查詢提醒清單_被清理的物品是否回傳剩餘天數
    # 剩餘天數只適用於冰箱中的物品

    Example: 被清理的蛋糕沒有剩餘天數
      Given 現在時間是 "2026-11-29T09:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
      When 住戶 "208-阿哲" 查詢提醒清單
      Then 回傳的提醒清單如下：
        | name | status  | days_left |
        | 蛋糕 | cleared |           |
