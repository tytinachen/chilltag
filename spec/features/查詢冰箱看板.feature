# 來源：FR-07、BR-16、BR-23、BR-24、BR-25、BR-26、BR-27、BR-31、2.1 節、2.3 節、4.4 節、情境三
# 表格中空白欄位表示該欄位沒有值（篩選條件表格中空白表示未提供該條件）；"" 表示空字串
# 失敗原因與 HTTP 狀態碼的對應見 spec.md 2.4 節
# item_photo、location_photo 在回應中是照片 API 路徑（spec.md 2.6.4），表格以照片名稱表示該路徑指向的照片；空白表示回應中省略該欄位
Feature: 查詢冰箱看板
  任何人都可以查詢冰箱看板，看到物品的名稱、食品類型、主人標籤、物品照片、放入日、到期日、新鮮度、剩餘天數、
  管理清理期限、管理清理期限狀態與狀態；位置照片、備註與取走／清理紀錄只給物品主人與管理員。
  預設只顯示冰箱中的物品；已取走、已清理的物品，住戶只能查到自己的，管理員可以查到所有人的，訪客不能查詢。
  可以依新鮮度、主人標籤、狀態、可清理篩選，預設依剩餘天數由少到多排序。

  Background:
    Given 系統中已有以下住戶：
      | label    |
      | 305-小林 |
      | 512-小美 |
      | 208-阿哲 |

  Rule: 不需任何金鑰即可查詢冰箱看板
    # 來源：FR-07、2.3 節

    Example: 訪客查詢看板
      Given 今天是 "2026-11-07"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    | item_photo | location_photo |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | 2026-12-07            | in_fridge | 鮮奶照     | 門邊位置照     |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | food_type | owner_label | item_photo | placed_on  | expires_on | freshness | management_expired_on |
        | 鮮奶 | packaged  | 305-小林    | 鮮奶照     | 2026-11-07 | 2026-11-14 | fresh     | 2026-12-07            |

  Rule: 帶無效的金鑰查詢時操作因金鑰無效而失敗，不降級為訪客
    # 來源：BR-31、2.4 節；避免使用者誤以為自己的物品消失

    Example: 擁有者金鑰無效時無法查詢
      Given 今天是 "2026-11-07"
      When 擁有者金鑰無效的使用者查詢冰箱看板
      Then 操作因金鑰無效而失敗

    Example: 管理金鑰無效時無法查詢
      Given 今天是 "2026-11-07"
      When 管理金鑰無效的使用者查詢冰箱看板
      Then 操作因金鑰無效而失敗

  Rule: 同時附上擁有者金鑰與管理金鑰時操作失敗
    # 來源：BR-31；避免身分不明確

    Example: 同時帶兩種金鑰查詢
      Given 今天是 "2026-11-07"
      When 同時附上擁有者金鑰與管理金鑰的使用者查詢冰箱看板
      Then 操作失敗
      And 失敗原因代碼為 "CONFLICTING_CREDENTIALS"

  Rule: 同一種金鑰 Header 重複提供時操作失敗
    # 來源：BR-31、spec.md 2.6.1；後端須檢查原始 Header 清單，不能只讀取其中一個值

    Example: 重複附上兩個擁有者金鑰查詢
      Given 今天是 "2026-11-07"
      When 附上兩個擁有者金鑰 Header 的使用者查詢冰箱看板
      Then 操作失敗
      And 失敗原因代碼為 "CONFLICTING_CREDENTIALS"

  Rule: 管理清理期限與管理清理期限狀態回傳給所有人
    # 來源：BR-23；v0.4 公開（取代釐清：查詢冰箱看板_看板是否回傳管理清理期限、查詢冰箱看板_看板是否回傳管理清理期限狀態）
    # 放入日與最長存放天數本來就公開，管理清理期限可直接推算，因此不另外隱藏
    # 計算方式同提醒清單：approaching 為期限 − 3 天起，reached 為期限當天起，其餘為空

    Example: 訪客看到即將達到管理清理期限的醬料
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 305-小林 | packaged  | 2026-10-31 | 2027-05-01 | label         | 2027-04-28  | 2026-11-30            | in_fridge |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | management_expired_on | management_status |
        | 醬料 | 2026-11-30            | approaching       |

    Example: 其他住戶看到已達管理清理期限的醬料
      Given 今天是 "2026-11-30"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 醬料 | 305-小林 | packaged  | 2026-10-31 | 2027-05-01 | label         | 2027-04-28  | 2026-11-30            | in_fridge |
      When 住戶 "512-小美" 查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | management_expired_on | management_status |
        | 醬料 | 2026-11-30            | reached           |

  Rule: 訪客查詢看板時不回傳位置照片與備註
    # 來源：BR-23；釐清：查詢冰箱看板_位置照片是否對所有人公開、FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位
    # 後端依身分驗證與授權決定是否回傳，不能只在前端隱藏

    Example: 訪客看不到鮮奶的位置照片與備註
      Given 今天是 "2026-11-07"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | item_photo | location_photo | remark   |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 鮮奶照     | 門邊位置照     | 左邊那瓶 |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | item_photo | location_photo | remark |
        | 鮮奶 | 鮮奶照     |                |        |

  Rule: 住戶查詢看板時只回傳自己物品的位置照片與備註
    # 來源：BR-23；釐清：查詢冰箱看板_位置照片是否對所有人公開、FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位

    Example: 小林看得到自己鮮奶的位置照片與備註，看不到小美咖哩飯的
      Given 今天是 "2026-11-07"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | item_photo | location_photo | remark   |
        | 鮮奶   | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 鮮奶照     | 門邊位置照     | 左邊那瓶 |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-07 | 2026-11-10 | type_default  | 2026-11-09  | in_fridge | 保鮮盒照   | 層架位置照     | 藍色蓋子 |
      When 住戶 "305-小林" 查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name   | item_photo | location_photo | remark   |
        | 咖哩飯 | 保鮮盒照   |                |          |
        | 鮮奶   | 鮮奶照     | 門邊位置照     | 左邊那瓶 |

  Rule: 管理員查詢看板時回傳所有物品的位置照片與備註
    # 來源：BR-23

    Example: 管理員看得到所有物品的位置照片與備註
      Given 今天是 "2026-11-07"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | item_photo | location_photo | remark   |
        | 鮮奶   | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 鮮奶照     | 門邊位置照     | 左邊那瓶 |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-07 | 2026-11-10 | type_default  | 2026-11-09  | in_fridge | 保鮮盒照   | 層架位置照     | 藍色蓋子 |
      When 管理員查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name   | item_photo | location_photo | remark   |
        | 咖哩飯 | 保鮮盒照   | 層架位置照     | 藍色蓋子 |
        | 鮮奶   | 鮮奶照     | 門邊位置照     | 左邊那瓶 |

  Rule: 未指定狀態時，看板只顯示狀態為 in_fridge 的物品
    # 來源：BR-16；適用於所有身分

    Example: 已取走與已清理的物品不顯示
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶   | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken     |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared   |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-27 | 2026-11-30 | type_default  | 2026-11-29  | in_fridge |
      When 管理員查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name   | owner_label |
        | 咖哩飯 | 512-小美    |

  Rule: 訪客以狀態 taken 或 cleared 篩選時，操作因權限不足而失敗
    # 來源：BR-16、BR-24；v0.4（取代釐清：查詢冰箱看板_是否可以查詢已取走或已清理的物品中訪客可查詢的部分）
    # 不回傳空清單，避免讓人誤以為沒有紀錄；前端顯示白話提示，例如「取走與清理紀錄只有物品主人與管理員可以查看」

    Example: 訪客篩選已取走的物品
      Given 今天是 "2026-11-28"
      When 訪客以狀態 "taken" 篩選冰箱看板
      Then 操作因權限不足而失敗

    Example: 訪客篩選已清理的物品
      Given 今天是 "2026-11-28"
      When 訪客以狀態 "cleared" 篩選冰箱看板
      Then 操作因權限不足而失敗

    Example: 訪客同時以已取走狀態與可清理篩選，仍因權限不足而失敗
      # v0.5：權限檢查先於篩選，不論其他條件為何
      Given 今天是 "2026-11-28"
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status | clearable |
        |           |             | taken  | true      |
      Then 操作因權限不足而失敗

    Example: 訪客重複傳送狀態，只要其中一個是歷史狀態就先因權限不足而失敗
      # spec.md 2.6.6：權限檢查先於重複參數檢查
      Given 今天是 "2026-11-28"
      When 訪客以 Query "status=in_fridge&status=taken" 查詢冰箱看板
      Then 操作因權限不足而失敗
      And 失敗原因代碼為 "HISTORY_FORBIDDEN"

  Rule: 同一個 Query 參數重複提供或使用未定義的參數時操作失敗
    # 來源：BR-25、spec.md 2.6.6；有權限者重複傳送歷史狀態也屬重複參數

    Example: 住戶重複傳送狀態
      Given 今天是 "2026-11-28"
      When 住戶 "305-小林" 以 Query "status=taken&status=cleared" 查詢冰箱看板
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_PARAMETER"

    Example: 訪客重複傳送冰箱中狀態
      Given 今天是 "2026-11-28"
      When 訪客以 Query "status=in_fridge&status=in_fridge" 查詢冰箱看板
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_PARAMETER"

    Example: 使用未定義的參數
      Given 今天是 "2026-11-28"
      When 訪客以 Query "fresh=expired" 查詢冰箱看板
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_PARAMETER"

  Rule: 住戶以狀態 taken 或 cleared 篩選時，結果只包含自己的物品
    # 來源：BR-16、BR-24；釐清：查詢冰箱看板_是否限制其他住戶已取走或已清理物品的可見資訊
    # 結果自動限定為自己的物品；取走時間、清理時間與清理者名稱屬於主人，一併回傳

    Example: 小林只看到自己已取走的鮮奶，看不到小美的優格
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status | taken_at                  |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  | 2026-11-12T20:00:00+08:00 |
        | 優格 | 512-小美 | packaged  | 2026-11-07 | 2026-11-13 | label         | 2026-11-10  | taken  | 2026-11-11T08:00:00+08:00 |
      When 住戶 "305-小林" 以狀態 "taken" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | status | taken_at                  |
        | 鮮奶 | taken  | 2026-11-12T20:00:00+08:00 |

    Example: 阿哲看到自己被清理的蛋糕與清理者名稱
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
        | 布丁 | 512-小美 | packaged  | 2026-11-20 | 2026-11-24 | label         | 2026-11-21  | cleared | 2026-11-27T10:00:00+08:00 | 舍監王小姐 |
      When 住戶 "208-阿哲" 以狀態 "cleared" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | status  | cleared_at                | cleared_by |
        | 蛋糕 | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |

  Rule: 管理員可以篩選所有住戶已取走或已清理的物品，並看到取走時間、清理時間與清理者名稱
    # 來源：BR-16、BR-23；釐清：查詢冰箱看板_是否可以查詢已取走或已清理的物品
    # 後端依身分驗證與授權決定是否回傳，不能只在前端隱藏

    Example: 管理員看得到已取走物品的取走時間
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status | taken_at                  |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  | 2026-11-12T20:00:00+08:00 |
      When 管理員以狀態 "taken" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | owner_label | status | freshness | taken_at                  | cleared_at | cleared_by |
        | 鮮奶 | 305-小林    | taken  |           | 2026-11-12T20:00:00+08:00 |            |            |

    Example: 管理員看得到已清理物品的清理時間與清理者名稱
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
      When 管理員以狀態 "cleared" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | owner_label | status  | freshness | taken_at | cleared_at                | cleared_by |
        | 蛋糕 | 208-阿哲    | cleared |           |          | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |

  Rule: 看板回傳物品狀態
    # 釐清：查詢冰箱看板_是否可以查詢已取走或已清理的物品
    # 新鮮度只適用於 in_fridge 的物品，taken、cleared 的物品新鮮度為空

    Example: 冰箱中的物品狀態為 in_fridge
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-27 | 2026-11-30 | type_default  | 2026-11-29  | in_fridge |
      When 訪客以狀態 "in_fridge" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name   | status    | freshness |
        | 咖哩飯 | in_fridge | fresh     |

  Rule: 已取走或已清理的物品，剩餘天數、新鮮度與管理清理期限狀態為空
    # 來源：BR-26；釐清：查詢冰箱看板_已取走或已清理的物品是否回傳剩餘天數

    Example: 已取走的鮮奶沒有剩餘天數與管理清理期限狀態
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status | taken_at                  |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | 2026-12-07            | taken  | 2026-11-12T20:00:00+08:00 |
      When 管理員以狀態 "taken" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | status | days_left | freshness | management_status |
        | 鮮奶 | taken  |           |           |                   |

  Rule: 新鮮度依今天、開始提醒日與到期日計算
    # 來源：4.4 節

    Example: 今天早於開始提醒日為 fresh
      Given 今天是 "2026-11-10"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | freshness |
        | 鮮奶 | fresh     |

    Example: 今天等於開始提醒日為 expiring
      Given 今天是 "2026-11-11"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | freshness |
        | 鮮奶 | expiring  |

    Example: 今天等於到期日仍為 expiring
      Given 今天是 "2026-11-14"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | freshness |
        | 鮮奶 | expiring  |

    Example: 今天晚於到期日為 expired
      Given 今天是 "2026-11-15"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | freshness |
        | 鮮奶 | expired   |

  Rule: 可以依新鮮度篩選
    # 來源：FR-07、情境三

    Example: 管理員月底篩選已過期的物品
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | in_fridge |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-27 | 2026-11-30 | type_default  | 2026-11-29  | in_fridge |
      When 管理員以新鮮度 "expired" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | owner_label | expires_on | freshness |
        | 蛋糕 | 208-阿哲    | 2026-11-25 | expired   |

  Rule: 可以依主人標籤篩選
    # 來源：FR-07、2.2 節

    Example: 篩選 208-阿哲 的物品
      Given 今天是 "2026-11-21"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-20 | 2026-11-27 | label         | 2026-11-24  | in_fridge |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | in_fridge |
      When 訪客以主人標籤 "208-阿哲" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | owner_label |
        | 蛋糕 | 208-阿哲    |

  Rule: 主人標籤篩選採開頭相符，不分英文大小寫
    # 釐清：查詢冰箱看板_依主人標籤篩選採完全相符或部分相符

    Example: 以房號 305 找出 305 房所有住戶的物品
      Given 今天是 "2026-11-21"
      And 系統中已有以下住戶：
        | label   |
        | 305-Amy |
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-20 | 2026-11-27 | label         | 2026-11-24  | in_fridge |
        | 優格 | 305-Amy  | packaged  | 2026-11-20 | 2026-11-26 | label         | 2026-11-23  | in_fridge |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | in_fridge |
      When 訪客以主人標籤 "305" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | owner_label |
        | 優格 | 305-Amy     |
        | 鮮奶 | 305-小林    |

    Example: 英文大小寫不同仍可找到
      Given 今天是 "2026-11-21"
      And 系統中已有以下住戶：
        | label   |
        | 305-Amy |
      And 系統中已有以下物品：
        | name | owner   | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 優格 | 305-Amy | packaged  | 2026-11-20 | 2026-11-26 | label         | 2026-11-23  | in_fridge |
      When 訪客以主人標籤 "305-amy" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | owner_label |
        | 優格 | 305-Amy     |

    Example: 不在開頭的文字無法篩選到
      Given 今天是 "2026-11-21"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-20 | 2026-11-27 | label         | 2026-11-24  | in_fridge |
      When 訪客以主人標籤 "小林" 篩選冰箱看板
      Then 回傳的看板物品為空

  Rule: 主人標籤篩選值先做 NFC 正規化並去除前後空白再比對
    # 釐清：查詢冰箱看板_主人標籤篩選值是否先正規化
    # 處理後為空字串時，依「篩選條件提供空值時操作失敗」處理

    Example: 前後有空白的房號仍可找到
      Given 今天是 "2026-11-21"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-20 | 2026-11-27 | label         | 2026-11-24  | in_fridge |
      When 訪客以主人標籤 " 305 " 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | owner_label |
        | 鮮奶 | 305-小林    |

    Example: 相容字元正規化後仍可找到
      # \uF9F4 為相容字元「林」，NFC 後為 U+6797「林」
      Given 今天是 "2026-11-21"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-20 | 2026-11-27 | label         | 2026-11-24  | in_fridge |
      When 訪客以主人標籤 "305-小\uF9F4" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | owner_label |
        | 鮮奶 | 305-小林    |

    Example: 只有空白的主人標籤篩選值操作失敗
      Given 今天是 "2026-11-21"
      When 訪客以主人標籤 "   " 篩選冰箱看板
      Then 操作失敗

  Rule: 剩餘天數為到期日減今天的天數，到期日當天為 0，已過期為負數
    # 來源：FR-07、情境一；釐清：查詢冰箱看板_剩餘天數如何定義
    # 前端顯示：正數「剩 N 天」、0「今天到期」、負數「已過期 N 天」

    Example: 未到期、今天到期與已過期的剩餘天數
      Given 今天是 "2026-11-11"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶   | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-08 | 2026-11-11 | type_default  | 2026-11-10  | in_fridge |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-05 | 2026-11-09 | label         | 2026-11-06  | in_fridge |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name   | expires_on | days_left | freshness |
        | 蛋糕   | 2026-11-09 | -2        | expired   |
        | 咖哩飯 | 2026-11-11 | 0         | expiring  |
        | 鮮奶   | 2026-11-14 | 3         | expiring  |

  Rule: 預設依剩餘天數由少到多排序
    # 來源：FR-07、BR-27；適用於 in_fridge 的物品（已取走、已清理的排序見後續 Rule）

    Example: 三個物品依剩餘天數排序
      Given 今天是 "2026-11-07"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶   | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-07 | 2026-11-25 | label         | 2026-11-22  | in_fridge |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-07 | 2026-11-10 | type_default  | 2026-11-09  | in_fridge |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name   | expires_on |
        | 咖哩飯 | 2026-11-10 |
        | 鮮奶   | 2026-11-14 |
        | 蛋糕   | 2026-11-25 |

    Example: 已過期越久的物品排越前面
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-27 | 2026-11-30 | type_default  | 2026-11-29  | in_fridge |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | in_fridge |
        | 鮮奶   | 305-小林 | packaged  | 2026-11-21 | 2026-11-27 | label         | 2026-11-24  | in_fridge |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name   | days_left |
        | 蛋糕   | -3        |
        | 鮮奶   | -1        |
        | 咖哩飯 | 2         |

  Rule: 剩餘天數相同時，依放入日由早到晚排序
    # 釐清：查詢冰箱看板_剩餘天數相同時如何排序

    Example: 同一天到期的優格放得較早，排在鮮奶前面
      Given 今天是 "2026-11-07"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
        | 優格 | 512-小美 | packaged  | 2026-11-05 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | placed_on  | days_left |
        | 優格 | 2026-11-05 | 7         |
        | 鮮奶 | 2026-11-07 | 7         |

  Rule: 剩餘天數與放入日都相同時，依建立時間由早到晚排序
    # 釐清：查詢冰箱看板_剩餘天數與放入日皆相同時如何排序

    Example: 同一天放入、同一天到期，較早建立的優格排在鮮奶前面
      Given 今天是 "2026-11-07"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | created_at                |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 2026-11-07T12:00:00+08:00 |
        | 優格 | 512-小美 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 2026-11-07T09:00:00+08:00 |
      When 訪客查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | placed_on  | days_left |
        | 優格 | 2026-11-07 | 7         |
        | 鮮奶 | 2026-11-07 | 7         |

  Rule: 多個篩選條件同時使用時，只回傳同時符合所有條件的物品
    # 來源：BR-25；釐清：查詢冰箱看板_新鮮度與主人標籤篩選是否可以同時使用

    Example: 同時篩選已過期與 208-阿哲
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | in_fridge |
        | 優格   | 208-阿哲 | packaged  | 2026-11-27 | 2026-12-05 | label         | 2026-12-02  | in_fridge |
        | 鮮奶   | 305-小林 | packaged  | 2026-11-20 | 2026-11-26 | label         | 2026-11-23  | in_fridge |
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status |
        | expired   | 208-阿哲    |        |
      Then 回傳的看板物品依序如下：
        | name | owner_label | freshness |
        | 蛋糕 | 208-阿哲    | expired   |

    Example: 新鮮度條件與已取走狀態同時使用時沒有符合的物品
      # 新鮮度只適用於 in_fridge 的物品
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status | taken_at                  |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  | 2026-11-12T20:00:00+08:00 |
      When 管理員以以下條件篩選冰箱看板：
        | freshness | owner_label | status |
        | expired   |             | taken  |
      Then 回傳的看板物品為空

  Rule: 未提供的新鮮度或主人標籤條件不限制結果
    # 來源：BR-25；釐清：查詢冰箱看板_新鮮度與主人標籤篩選是否可以同時使用

    Example: 只指定狀態時回傳所有主人、所有新鮮度的物品
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | in_fridge |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-27 | 2026-11-30 | type_default  | 2026-11-29  | in_fridge |
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status    |
        |           |             | in_fridge |
      Then 回傳的看板物品依序如下：
        | name   | owner_label | freshness |
        | 蛋糕   | 208-阿哲    | expired   |
        | 咖哩飯 | 512-小美    | fresh     |

  Rule: 篩選條件提供空值時操作失敗
    # 來源：BR-25；釐清：查詢冰箱看板_新鮮度與主人標籤篩選是否可以同時使用
    # 「未提供條件」與「提供空值」須明確區分：前者不限制，後者為不合法的篩選值

    Example: 主人標籤為空字串
      Given 今天是 "2026-11-28"
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status |
        |           | ""          |        |
      Then 操作失敗

    Example: 新鮮度為空字串
      Given 今天是 "2026-11-28"
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status |
        | ""        |             |        |
      Then 操作失敗

    Example: 狀態為空字串
      Given 今天是 "2026-11-28"
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status |
        |           |             | ""     |
      Then 操作失敗

  Rule: 任何身分都可以依可清理篩選，可清理為新鮮度 expired 或管理清理期限狀態 reached
    # 來源：BR-24；情境三；v0.4 開放所有身分（取代釐清：查詢冰箱看板_訪客與住戶是否可以使用可清理篩選）
    # 可清理 = freshness = expired OR management_status = reached（只適用於 in_fridge 的物品）
    # 要只看自己的物品時，再加上主人標籤篩選，或查看提醒清單

    Example: 管理員月底找出已過期的蛋糕與已達管理清理期限的舊醬料
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | 2026-12-20            | in_fridge |
        | 舊醬料 | 305-小林 | packaged  | 2026-10-25 | 2027-05-01 | label         | 2027-04-28  | 2026-11-24            | in_fridge |
        | 醬料   | 305-小林 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-27 | 2026-11-30 | type_default  | 2026-11-29  | 2026-12-27            | in_fridge |
      When 管理員以以下條件篩選冰箱看板：
        | freshness | owner_label | status | clearable |
        |           |             |        | true      |
      Then 回傳的看板物品依序如下：
        | name   | freshness | management_status |
        | 蛋糕   | expired   |                   |
        | 舊醬料 | fresh     | reached           |

    Example: 訪客也能找出所有可清理的物品
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | 2026-12-20            | in_fridge |
        | 舊醬料 | 305-小林 | packaged  | 2026-10-25 | 2027-05-01 | label         | 2027-04-28  | 2026-11-24            | in_fridge |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-27 | 2026-11-30 | type_default  | 2026-11-29  | 2026-12-27            | in_fridge |
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status | clearable |
        |           |             |        | true      |
      Then 回傳的看板物品依序如下：
        | name   | owner_label |
        | 蛋糕   | 208-阿哲    |
        | 舊醬料 | 305-小林    |

    Example: 住戶看到的可清理物品不限於自己的
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | 2026-12-20            | in_fridge |
        | 舊醬料 | 305-小林 | packaged  | 2026-10-25 | 2027-05-01 | label         | 2027-04-28  | 2026-11-24            | in_fridge |
      When 住戶 "305-小林" 以以下條件篩選冰箱看板：
        | freshness | owner_label | status | clearable |
        |           |             |        | true      |
      Then 回傳的看板物品依序如下：
        | name   | owner_label |
        | 蛋糕   | 208-阿哲    |
        | 舊醬料 | 305-小林    |

  Rule: 可清理篩選值為 false 時，回傳冰箱中不可清理的物品
    # 來源：BR-24；釐清：查詢冰箱看板_可清理篩選值不是true時如何處理
    # 不可清理：新鮮度不是 expired，且管理清理期限狀態不是 reached；任何身分皆可使用

    Example: 管理員找出還不能清理的物品
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | 2026-12-20            | in_fridge |
        | 舊醬料 | 305-小林 | packaged  | 2026-10-25 | 2027-05-01 | label         | 2027-04-28  | 2026-11-24            | in_fridge |
        | 醬料   | 305-小林 | packaged  | 2026-11-01 | 2027-05-01 | label         | 2027-04-28  | 2026-12-01            | in_fridge |
        | 咖哩飯 | 512-小美 | cooked    | 2026-11-27 | 2026-11-30 | type_default  | 2026-11-29  | 2026-12-27            | in_fridge |
      When 管理員以以下條件篩選冰箱看板：
        | freshness | owner_label | status | clearable |
        |           |             |        | false     |
      Then 回傳的看板物品依序如下：
        | name   | freshness |
        | 咖哩飯 | fresh     |
        | 醬料   | fresh     |

  Rule: 可清理篩選值不是 true 或 false 時操作失敗
    # 來源：BR-25；釐清：查詢冰箱看板_可清理篩選值不是true時如何處理

    Example: 可清理篩選值為 yes
      Given 今天是 "2026-11-28"
      When 管理員以以下條件篩選冰箱看板：
        | freshness | owner_label | status | clearable |
        |           |             |        | yes       |
      Then 操作失敗

    Example: 可清理條件為空字串時操作失敗
      Given 今天是 "2026-11-28"
      When 管理員以以下條件篩選冰箱看板：
        | freshness | owner_label | status | clearable |
        |           |             |        | ""        |
      Then 操作失敗

  Rule: 可清理條件可以與其他篩選條件同時使用
    # 來源：BR-25；釐清：查詢冰箱看板_已過期篩選是否包含已達管理清理期限的物品

    Example: 只找 305-小林 可清理的物品
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | management_expired_on | status    |
        | 蛋糕   | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | 2026-12-20            | in_fridge |
        | 舊醬料 | 305-小林 | packaged  | 2026-10-25 | 2027-05-01 | label         | 2027-04-28  | 2026-11-24            | in_fridge |
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status | clearable |
        |           | 305-小林    |        | true      |
      Then 回傳的看板物品依序如下：
        | name   | owner_label |
        | 舊醬料 | 305-小林    |

  Rule: 可清理條件與狀態 taken 或 cleared 同時使用時，回傳空清單
    # 來源：BR-24、BR-25；可清理只適用於 in_fridge 的物品，篩選條件取交集

    Example: 管理員同時篩選可清理與已清理
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
      When 管理員以以下條件篩選冰箱看板：
        | freshness | owner_label | status  | clearable |
        |           |             | cleared | true      |
      Then 回傳的看板物品為空

  Rule: 新鮮度條件與狀態 taken 或 cleared 同時使用時，回傳空清單
    # 來源：BR-24、BR-26；新鮮度只適用於 in_fridge 的物品

    Example: 住戶同時篩選已過期與已取走
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status | taken_at                  |
        | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-13 | label         | 2026-11-10  | taken  | 2026-11-12T20:00:00+08:00 |
      When 住戶 "305-小林" 以以下條件篩選冰箱看板：
        | freshness | owner_label | status |
        | expired   |             | taken  |
      Then 回傳的看板物品為空

  Rule: 看板回傳目前的最長存放天數
    # 釐清：修改最長存放天數_是否提供查詢目前的最長存放天數
    # 最長存放天數為看板整體的資訊，不屬於個別物品；任何人都看得到

    Example: 訪客查詢看板時取得最長存放天數
      Given 今天是 "2026-11-10"
      And 最長存放天數為 14 天
      When 訪客查詢冰箱看板
      Then 回傳的最長存放天數為 14 天

  Rule: 已取走的物品依取走時間由新到舊排序
    # 來源：BR-27；釐清：查詢冰箱看板_已取走或已清理的物品如何排序

    Example: 較晚取走的鮮奶排在優格前面
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status | taken_at                  |
        | 優格 | 512-小美 | packaged  | 2026-11-07 | 2026-11-13 | label         | 2026-11-10  | taken  | 2026-11-11T08:00:00+08:00 |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  | 2026-11-12T20:00:00+08:00 |
      When 管理員以狀態 "taken" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | taken_at                  |
        | 鮮奶 | 2026-11-12T20:00:00+08:00 |
        | 優格 | 2026-11-11T08:00:00+08:00 |

  Rule: 已清理的物品依清理時間由新到舊排序
    # 來源：BR-27；釐清：查詢冰箱看板_已取走或已清理的物品如何排序

    Example: 較晚清理的蛋糕排在布丁前面
      Given 今天是 "2026-11-28"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by |
        | 布丁 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-24 | label         | 2026-11-21  | cleared | 2026-11-27T10:00:00+08:00 | 舍監王小姐 |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |
      When 管理員以狀態 "cleared" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | cleared_at                |
        | 蛋糕 | 2026-11-28T10:00:00+08:00 |
        | 布丁 | 2026-11-27T10:00:00+08:00 |

  Rule: 新鮮度或狀態的篩選值不是合法值時操作失敗
    # 來源：BR-25；釐清：查詢冰箱看板_篩選值不是合法值時如何處理
    # 新鮮度合法值：fresh、expiring、expired；狀態合法值：in_fridge、taken、cleared

    Example: 新鮮度篩選值打錯
      Given 今天是 "2026-11-28"
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status |
        | expird    |             |        |
      Then 操作失敗

    Example: 狀態篩選值不是合法值
      Given 今天是 "2026-11-28"
      When 訪客以以下條件篩選冰箱看板：
        | freshness | owner_label | status  |
        |           |             | deleted |
      Then 操作失敗

  Rule: 冰箱中的物品持續保留照片
    # 來源：BR-36；v0.5

    Example: 已過期 60 天但仍在冰箱中的物品保留照片
      Given 今天是 "2027-01-13"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | item_photo | location_photo |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 鮮奶照     | 門邊位置照     |
      And 照片清理作業已執行
      When 管理員查詢冰箱看板
      Then 回傳的看板物品依序如下：
        | name | item_photo | location_photo |
        | 鮮奶 | 鮮奶照     | 門邊位置照     |

  Rule: 已取走或已清理的物品，自取走或清理時間起滿 30 天後，刪除物品照片與位置照片，文字紀錄保留
    # 來源：BR-36、NFR-04；v0.5
    # 30 天 ＝ 30 × 24 小時；照片清理作業在同一交易中清空照片欄位並加入待刪除照片紀錄，之後再刪除實際檔案（4.12 節）
    # 與提醒清單的 168 小時互不取代：提醒清單不再顯示時，照片仍保留到滿 30 天

    Example: 清理後 29 天照片仍保留
      Given 現在時間是 "2026-12-27T10:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by | item_photo | location_photo |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 | 蛋糕照     | 層架位置照     |
      And 照片清理作業已執行
      When 管理員以狀態 "cleared" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | item_photo | location_photo |
        | 蛋糕 | 蛋糕照     | 層架位置照     |

    Example: 清理後滿 30 天刪除照片，文字紀錄仍在
      Given 現在時間是 "2026-12-28T10:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by | item_photo | location_photo |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 | 蛋糕照     | 層架位置照     |
      And 照片清理作業已執行
      When 管理員以狀態 "cleared" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | placed_on  | expires_on | cleared_at                | cleared_by | item_photo | location_photo |
        | 蛋糕 | 2026-11-20 | 2026-11-25 | 2026-11-28T10:00:00+08:00 | 舍監王小姐 |            |                |
      And 儲存空間中沒有照片 "蛋糕照"
      And 儲存空間中沒有照片 "層架位置照"

    Example: 取走後滿 30 天刪除照片
      Given 現在時間是 "2026-12-12T20:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status | taken_at                  | item_photo |
        | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  | 2026-11-12T20:00:00+08:00 | 鮮奶照     |
      And 照片清理作業已執行
      When 住戶 "305-小林" 以狀態 "taken" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | taken_at                  | item_photo |
        | 鮮奶 | 2026-11-12T20:00:00+08:00 |            |
      And 儲存空間中沒有照片 "鮮奶照"

  Rule: 實際照片檔案刪除失敗時，照片欄位仍已清空，待刪除照片紀錄保留，下次照片清理作業重試
    # 來源：BR-36、4.12 節；v0.7 補充改為 Outbox：使用者不會看到已失效的照片，未刪除的檔案仍由待刪除紀錄追蹤

    Example: 刪除檔案失敗時照片已不再提供，檔案由待刪除紀錄追蹤
      Given 現在時間是 "2026-12-28T10:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  | cleared_at                | cleared_by | item_photo |
        | 蛋糕 | 208-阿哲 | packaged  | 2026-11-20 | 2026-11-25 | label         | 2026-11-22  | cleared | 2026-11-28T10:00:00+08:00 | 舍監王小姐 | 蛋糕照     |
      And 刪除照片 "蛋糕照" 的實際檔案會失敗
      And 照片清理作業已執行
      When 管理員以狀態 "cleared" 篩選冰箱看板
      Then 回傳的看板物品依序如下：
        | name | item_photo |
        | 蛋糕 |            |
      And 儲存空間中有照片 "蛋糕照"
      And 照片 "蛋糕照" 有一筆尚未完成的待刪除紀錄

    Example: 下次作業刪除成功後待刪除紀錄標記完成
      Given 現在時間是 "2026-12-29T10:00:00+08:00"
      And 照片 "蛋糕照" 有一筆尚未完成的待刪除紀錄
      When 照片清理作業已執行
      Then 儲存空間中沒有照片 "蛋糕照"
      And 照片 "蛋糕照" 的待刪除紀錄已完成

    Example: 照片檔案已不存在時，重複執行刪除仍視為成功
      Given 照片 "蛋糕照" 有一筆尚未完成的待刪除紀錄
      And 儲存空間中沒有照片 "蛋糕照"
      When 照片清理作業已執行
      Then 照片 "蛋糕照" 的待刪除紀錄已完成
