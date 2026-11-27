# 來源：FR-09、BR-03、BR-04、BR-11、BR-13、BR-14
# 表格中空白欄位表示未提供該欄位；以 "" 包住的值表示原樣字串（含前後空白，"" 為空字串）；字串中的 \t 表示 Tab 控制字元（U+0009）
# \uXXXX 表示該碼位的 Unicode 字元（茶 為相容字元「茶」，NFC 後為 U+8336「茶」）；長度以 Unicode 字元數計算
# API：PATCH /items/{itemId}，只供物品主人使用；標記已取走另有操作（見「標記已取走」）
# 失敗原因與 HTTP 狀態碼的對應見 spec.md 2.4 節
Feature: 修正物品
  住戶修正自己冰箱中物品的名稱、備註，或包裝食品的到期日。

  Background:
    Given 今天是 "2026-11-09"
    And 系統中已有以下住戶：
      | label    |
      | 305-小林 |
      | 512-小美 |
    And 系統中已有以下物品：
      | name   | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
      | 鮮奶   | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge |
      | 咖哩飯 | 512-小美 | cooked    | 2026-11-07 | 2026-11-10 | type_default  | 2026-11-09  | in_fridge |

  Rule: 修正物品必須附上有效的擁有者金鑰
    # 來源：BR-03、BR-31

    Example: 訪客未附金鑰時無法修正
      When 訪客修正物品 "鮮奶"：
        | name   |
        | 全脂鮮奶 |
      Then 操作因權限不足而失敗

    Example: 擁有者金鑰無效時無法修正
      When 擁有者金鑰無效的使用者修正物品 "鮮奶"：
        | name   |
        | 全脂鮮奶 |
      Then 操作因金鑰無效而失敗

  Rule: 管理金鑰不能修正物品
    # v0.5：管理金鑰呼叫住戶專用的操作時，操作因權限不足而失敗（BR-31、2.4 節）

    Example: 管理員修正物品
      When 管理員修正物品 "鮮奶"：
        | name     |
        | 全脂鮮奶 |
      Then 操作因權限不足而失敗

  Rule: 住戶只能修正自己的物品
    # 來源：BR-04

    Example: 修正他人的物品
      When 住戶 "512-小美" 修正物品 "鮮奶"：
        | name   |
        | 全脂鮮奶 |
      Then 操作因權限不足而失敗

  Rule: 只有狀態為 in_fridge 的物品可以修正
    # 來源：BR-14

    Example: 已取走的物品無法修正
      Given 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status |
        | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  |
      When 住戶 "305-小林" 修正物品 "優格"：
        | name     |
        | 原味優格 |
      Then 操作因狀態衝突而失敗

    Example: 已清理的物品無法修正
      Given 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status  |
        | 優格 | 305-小林 | packaged  | 2026-11-01 | 2026-11-05 | label         | 2026-11-02  | cleared |
      When 住戶 "305-小林" 修正物品 "優格"：
        | name     |
        | 原味優格 |
      Then 操作因狀態衝突而失敗

  Rule: 名稱長度不可少於 1 字
    # 來源：4.3 節

    Example: 名稱改為空字串
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name |
        | ""   |
      Then 操作失敗

  Rule: 名稱長度不可超過 30 字
    # 來源：4.3 節

    Example: 名稱改為 31 字
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name                            |
        | 鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮 |
      Then 操作失敗

  Rule: 名稱去除前後空白後再檢查長度與儲存
    # 釐清：FoodItem_文字欄位是否先去除前後空白再檢查長度

    Example: 前後有空白的新名稱以去除空白後的值儲存
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name         |
        | " 全脂鮮奶 " |
      Then 系統中的物品如下：
        | name     | owner    |
        | 全脂鮮奶 | 305-小林 |

    Example: 名稱改為全由空白組成
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name  |
        | "   " |
      Then 操作失敗

  Rule: 名稱不可包含控制字元
    # 釐清：登記標籤_標籤是否必須符合房號加稱呼的格式

    Example: 名稱改為含 Tab 控制字元
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name       |
        | 全脂\t鮮奶 |
      Then 操作失敗

  Rule: 名稱只能包含中文字、英文字母、數字、空格與 - _ . ( ) % & ' 、，
    # 釐清：FoodItem_名稱標籤與清理者名稱的字數以何種單位計算
    # 由後端執行白名單驗證，不依賴前端

    Example: 名稱改為含 % 的名稱
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name       |
        | 全脂鮮奶 2% |
      Then 系統中的物品如下：
        | name        | owner    |
        | 全脂鮮奶 2% | 305-小林 |

    Example: 名稱改為含白名單外符號
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name   |
        | 鮮奶★ |
      Then 操作失敗

  Rule: 名稱以 NFC 正規化後再檢查與儲存
    # 釐清：FoodItem_名稱標籤與清理者名稱的字數以何種單位計算

    Example: 相容字元以正規化後的字元儲存
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name     |
        | 奶茶 |
      Then 系統中的物品如下：
        | name | owner    |
        | 奶茶 | 305-小林 |

  Rule: 只有包裝食品可以修正到期日
    # 來源：FR-09、BR-12

    Example: 修正熟食類的到期日
      When 住戶 "512-小美" 修正物品 "咖哩飯"：
        | expires_on |
        | 2026-11-12 |
      Then 操作失敗

  Rule: 修正後的到期日不可早於放入日
    # 來源：BR-11

    Example: 到期日改為早於放入日
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | expires_on |
        | 2026-11-06 |
      Then 操作失敗

  Rule: 新鮮度為 expired 的包裝食品，新的到期日不可晚於原到期日
    # 來源：spec.md 第 10 節 #7；釐清：修正物品_是否允許延後已過期包裝食品的到期日

    Example: 已過期的優格無法延後到期日
      Given 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 優格 | 305-小林 | packaged  | 2026-11-03 | 2026-11-07 | label         | 2026-11-04  | in_fridge |
      When 住戶 "305-小林" 修正物品 "優格"：
        | expires_on |
        | 2026-11-12 |
      Then 操作失敗

    Example: 已過期的優格可以提前到期日
      Given 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    |
        | 優格 | 305-小林 | packaged  | 2026-11-03 | 2026-11-07 | label         | 2026-11-04  | in_fridge |
      When 住戶 "305-小林" 修正物品 "優格"：
        | expires_on |
        | 2026-11-06 |
      Then 系統中的物品如下：
        | name | expires_on | expiry_source | remind_from |
        | 優格 | 2026-11-06 | manual        | 2026-11-03  |

  Rule: 修正後的到期日必須為 YYYY-MM-DD 格式，且為存在的日曆日期
    # 來源：4.7 節；v0.5

    Example: 到期日格式錯誤
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | expires_on |
        | 2026/11/20 |
      Then 操作失敗

    Example: 到期日為不存在的日期
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | expires_on |
        | 2026-11-31 |
      Then 操作失敗

  Rule: 修正後的包裝食品到期日不可晚於今天加 3 年（以日曆日期計算）
    # 來源：BR-11；v0.5；與新增時相同

    Example: 到期日改為今天加 3 年
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | expires_on |
        | 2029-11-09 |
      Then 系統中的物品如下：
        | name | expires_on |
        | 鮮奶 | 2029-11-09 |

    Example: 到期日改為晚於今天加 3 年一天
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | expires_on |
        | 2029-11-10 |
      Then 操作失敗

  Rule: 食品類型不能修改為不同的類型，帶入相同的類型視為未修改
    # 來源：BR-13；v0.6：不論前端是否重新送出整份表單，都依此判斷

    Example: 把包裝食品改為熟食類
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | food_type |
        | cooked    |
      Then 操作失敗
      And 系統中的物品如下：
        | name | food_type |
        | 鮮奶 | packaged  |

    Example: 重新送出整份表單時帶入相同的食品類型，只更新名稱
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name     | food_type |
        | 全脂鮮奶 | packaged  |
      Then 系統中的物品如下：
        | name     | food_type |
        | 全脂鮮奶 | packaged  |

  Rule: 修正與取走或清理同時送出時，先完成者成功，後到的修正因狀態衝突而失敗
    # 來源：BR-29、NFR-07；狀態條件與更新欄位寫在同一條條件式 UPDATE 中，依更新筆數判斷，不能先查詢狀態再更新

    Example: 住戶的取走先完成，修正名稱失敗
      Given 住戶 "305-小林" 將物品 "鮮奶" 標記為已取走的請求先完成
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name     |
        | 全脂鮮奶 |
      Then 操作因狀態衝突而失敗
      And 系統中的物品如下：
        | name | status |
        | 鮮奶 | taken  |

  Rule: 修正請求帶入不合法的食品類型時回應 INVALID_FOOD_TYPE，帶入其他合法類型時回應 FOOD_TYPE_NOT_MODIFIABLE
    # 來源：BR-13、spec.md 2.6.6；INVALID_FOOD_TYPE 表示值不是系統支援的類型，FOOD_TYPE_NOT_MODIFIABLE 表示合法類型但不允許修改

    Example: 帶入不支援的食品類型
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | food_type |
        | frozen    |
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_FOOD_TYPE"
      And 系統中的物品如下：
        | name | food_type |
        | 鮮奶 | packaged  |

    Example: 帶入其他合法的食品類型
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | food_type |
        | raw       |
      Then 操作失敗
      And 失敗原因代碼為 "FOOD_TYPE_NOT_MODIFIABLE"

  Rule: 無標示食品帶入與目前相同的到期日時視為未修正
    # 來源：BR-12、BR-13、spec.md 2.6.6；與食品類型相同值忽略的方式一致，讓前端可以重新送出整份表單

    Example: 重新送出咖哩飯的整份表單，只更新名稱
      When 住戶 "512-小美" 修正物品 "咖哩飯"：
        | name       | food_type | expires_on |
        | 牛肉咖哩飯 | cooked    | 2026-11-10 |
      Then 系統中的物品如下：
        | name       | expires_on | expiry_source |
        | 牛肉咖哩飯 | 2026-11-10 | type_default  |

  Rule: 無標示食品帶入格式錯誤的到期日時，仍回應日期格式錯誤
    # 來源：spec.md 2.6.6；格式檢查（400）在業務驗證（422）之前，不因食品類型而略過

    Example: 咖哩飯的到期日格式錯誤
      When 住戶 "512-小美" 修正物品 "咖哩飯"：
        | expires_on |
        | 2026/11/10 |
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_DATE_FORMAT"

  Rule: 修正請求中的放入日、物品照片、位置照片、物品狀態會被忽略，不會更新
    # 來源：FR-09、BR-13；釐清：修正物品_修正請求包含名稱與到期日以外的欄位時如何處理
    # 食品類型不在此列，帶有食品類型仍操作失敗（見「食品類型不能修改」）
    # 物品狀態只能透過「標記已取走」或清理改變

    Example: 同時帶名稱、放入日與位置照片，只更新名稱
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name     | placed_on  | location_photo |
        | 全脂鮮奶 | 2026-11-01 | 新位置照       |
      Then 系統中的物品如下：
        | name     | placed_on  | location_photo |
        | 全脂鮮奶 | 2026-11-07 |                |

    Example: 帶物品狀態 taken 時狀態不變
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name     | status |
        | 全脂鮮奶 | taken  |
      Then 系統中的物品如下：
        | name     | status    | taken_at |
        | 全脂鮮奶 | in_fridge |          |

  Rule: 修正名稱後，物品名稱更新為新名稱
    # 來源：FR-09

    Example: 把鮮奶改名為全脂鮮奶
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name     |
        | 全脂鮮奶 |
      Then 系統中的物品如下：
        | name     | owner    |
        | 全脂鮮奶 | 305-小林 |

  Rule: 修正備註後，物品備註更新為新備註
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位

    Example: 為鮮奶加上備註
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | remark   |
        | 左邊那瓶 |
      Then 系統中的物品如下：
        | name | remark   |
        | 鮮奶 | 左邊那瓶 |

  Rule: 備註修正為空字串或只有空白時，備註被清除
    # 釐清：修正物品_備註可否修正為空以清除備註

    Example: 以空字串清除優格的備註
      Given 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | remark   |
        | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 左邊那盒 |
      When 住戶 "305-小林" 修正物品 "優格"：
        | remark |
        | ""     |
      Then 系統中的物品如下：
        | name | remark |
        | 優格 |        |

    Example: 以只有空白的字串清除優格的備註
      Given 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | remark   |
        | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 左邊那盒 |
      When 住戶 "305-小林" 修正物品 "優格"：
        | remark |
        | "   "  |
      Then 系統中的物品如下：
        | name | remark |
        | 優格 |        |

  Rule: 修正後的備註須符合備註的長度與字元限制
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位
    # 與新增時相同：NFC 正規化、去除前後空白、最多 30 字、名稱字元白名單

    Example: 備註改為 31 字
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | remark                          |
        | 左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊盒 |
      Then 操作失敗

    Example: 備註改為含白名單外符號
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | remark    |
        | 左邊那瓶★ |
      Then 操作失敗

  Rule: 修正後有實際變動時更新最後修改時間
    # 釐清：FoodItem_狀態變更時是否更新最後修改時間、修正物品_只送出相同到期日時是否更新最後修改時間

    Example: 修正名稱後最後修改時間為修正當下
      Given 現在時間是 "2026-11-09T12:00:00+08:00"
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | name     |
        | 全脂鮮奶 |
      Then 系統中的物品如下：
        | name     | updated_at                |
        | 全脂鮮奶 | 2026-11-09T12:00:00+08:00 |

  Rule: 修正後沒有實際變動時，不更新最後修改時間
    # 釐清：修正物品_只送出相同到期日時是否更新最後修改時間

    Example: 只送出相同的到期日，優格的最後修改時間不變
      Given 現在時間是 "2026-11-09T12:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | updated_at                |
        | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 2026-11-07T08:00:00+08:00 |
      When 住戶 "305-小林" 修正物品 "優格"：
        | expires_on |
        | 2026-11-14 |
      Then 系統中的物品如下：
        | name | expiry_source | updated_at                |
        | 優格 | label         | 2026-11-07T08:00:00+08:00 |

  Rule: 送出與原到期日相同的到期日時，視為未修正到期日，到期日來源與開始提醒日維持原值
    # 釐清：修正物品_修正後的到期日與原值相同時到期日來源是否改為manual

    Example: 鮮奶送出相同的到期日 2026-11-14
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | expires_on |
        | 2026-11-14 |
      Then 系統中的物品如下：
        | name | expires_on | expiry_source | remind_from |
        | 鮮奶 | 2026-11-14 | label         | 2026-11-11  |

  Rule: 修正包裝食品的到期日為不同的日期後，到期日更新且到期日來源改為 manual
    # 來源：FR-09、BR-13

    Example: 把鮮奶的到期日改為 2026-11-20
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | expires_on |
        | 2026-11-20 |
      Then 系統中的物品如下：
        | name | expires_on | expiry_source |
        | 鮮奶 | 2026-11-20 | manual        |

  Rule: 修正包裝食品的到期日後，重新計算開始提醒日
    # 來源：BR-13、4.5 節

    Example: 到期日改為 2026-11-20，開始提醒日為 2026-11-17
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | expires_on |
        | 2026-11-20 |
      Then 系統中的物品如下：
        | name | remind_from |
        | 鮮奶 | 2026-11-17  |

    Example: 到期日改為 2026-11-08，開始提醒日為放入日
      When 住戶 "305-小林" 修正物品 "鮮奶"：
        | expires_on |
        | 2026-11-08 |
      Then 系統中的物品如下：
        | name | remind_from |
        | 鮮奶 | 2026-11-07  |

  Rule: 修正內容為空物件時不修改任何資料，回傳物品目前的資料
    # 來源：2.6.2、BR-30；未提供的欄位維持原值

    Example: 送出空的修正內容，優格的資料與最後修改時間都不變
      Given 現在時間是 "2026-11-09T12:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | remark   | updated_at                |
        | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 左邊那盒 | 2026-11-07T08:00:00+08:00 |
      When 住戶 "305-小林" 以空的修正內容修正物品 "優格"
      Then 回傳的物品如下：
        | name | expires_on | expiry_source | remark   | status    |
        | 優格 | 2026-11-14 | label         | 左邊那盒 | in_fridge |
      And 系統中的物品如下：
        | name | expires_on | expiry_source | remark   | updated_at                |
        | 優格 | 2026-11-14 | label         | 左邊那盒 | 2026-11-07T08:00:00+08:00 |

    Example: 對已取走的物品送出空的修正內容仍因狀態衝突而失敗
      Given 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status |
        | 布丁 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  |
      When 住戶 "305-小林" 以空的修正內容修正物品 "布丁"
      Then 操作因狀態衝突而失敗
