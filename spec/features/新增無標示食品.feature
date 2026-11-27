# 來源：FR-04、FR-05、BR-03、BR-08、BR-09、BR-10、BR-12、4.2 節、4.3 節、4.5 節、情境二
# 照片表格的 size_mb 以 MiB 計（1 MiB = 1,048,576 bytes），5 即 5,242,880 bytes；照片處理流程見 spec.md 4.13 節
# 表格中空白欄位表示未提供該欄位；以 "" 包住的值表示原樣字串（含前後空白）；字串中的 \t 表示 Tab 控制字元（U+0009）
# \uXXXX 表示該碼位的 Unicode 字元（飯 為相容字元「飯」，NFC 後為 U+98EF「飯」）；長度以 Unicode 字元數計算
Feature: 新增無標示食品
  住戶新增自己分裝、沒有標示的食品，選擇熟食類（cooked）或生鮮類（raw），並填寫名稱、放入日、物品照片、選填的位置照片；
  系統依類型保存天數推算到期日，並決定開始提醒日。

  Background:
    Given 今天是 "2026-11-07"
    And 系統中已有以下住戶：
      | label    |
      | 512-小美 |
    And 住戶準備了以下照片：
      | photo       | format | size_mb |
      | 保鮮盒照    | JPEG   | 2       |
      | 保鮮盒照2   | JPEG   | 2       |
      | 層架位置照  | JPEG   | 2       |
      | PNG保鮮盒照 | PNG    | 2       |
      | GIF照       | GIF    | 2       |
      | 剛好5MB照   | JPEG   | 5       |
      | 超過5MB照   | JPEG   | 5.1     |

  Rule: 新增物品必須附上有效的擁有者金鑰
    # 來源：BR-03、BR-31；失敗原因與 HTTP 狀態碼的對應見 spec.md 2.4 節

    Example: 訪客未附金鑰時無法新增
      When 訪客新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作因權限不足而失敗

    Example: 擁有者金鑰無效時無法新增
      When 擁有者金鑰無效的使用者新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作因金鑰無效而失敗

  Rule: 管理金鑰不能新增物品
    # v0.5：管理金鑰呼叫住戶專用的操作時，操作因權限不足而失敗（BR-31、2.4 節）

    Example: 管理員新增無標示食品
      When 管理員新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作因權限不足而失敗

  Rule: 名稱長度不可少於 1 字
    # 來源：4.3 節

    Example: 名稱為空時無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name | food_type | placed_on  | expires_on | item_photo | location_photo |
        |      | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作失敗

    Example: 1 字的名稱可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 飯   | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name | owner    |
        | 飯   | 512-小美 |

  Rule: 名稱長度不可超過 30 字
    # 來源：4.3 節

    Example: 30 字的名稱可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name                           | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name                           | owner    |
        | 咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯 | 512-小美 |

    Example: 31 字的名稱無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name                            | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖哩飯咖 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作失敗

  Rule: 名稱去除前後空白後再檢查長度與儲存
    # 釐清：FoodItem_文字欄位是否先去除前後空白再檢查長度

    Example: 前後有空白的名稱以去除空白後的值儲存
      When 住戶 "512-小美" 新增無標示食品：
        | name       | food_type | placed_on  | expires_on | item_photo | location_photo |
        | " 咖哩飯 " | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | owner    |
        | 咖哩飯 | 512-小美 |

    Example: 全由空白組成的名稱無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name  | food_type | placed_on  | expires_on | item_photo | location_photo |
        | "   " | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作失敗

  Rule: 名稱不可包含控制字元
    # 釐清：登記標籤_標籤是否必須符合房號加稱呼的格式

    Example: 含 Tab 控制字元的名稱無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name      | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩\t飯  | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作失敗

  Rule: 名稱只能包含中文字、英文字母、數字、空格與 - _ . ( ) % & ' 、，
    # 釐清：FoodItem_名稱標籤與清理者名稱的字數以何種單位計算
    # 由後端執行白名單驗證，不依賴前端

    Example: 含括號的名稱可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name         | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯(大辣) | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name         | owner    |
        | 咖哩飯(大辣) | 512-小美 |

    Example: 含白名單外符號的名稱無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name     | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯♥ | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作失敗

  Rule: 名稱以 NFC 正規化後再檢查與儲存
    # 釐清：FoodItem_名稱標籤與清理者名稱的字數以何種單位計算

    Example: 相容字元以正規化後的字元儲存
      When 住戶 "512-小美" 新增無標示食品：
        | name       | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | owner    |
        | 咖哩飯 | 512-小美 |

  Rule: 備註選填，新增後保存送出的備註
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位

    Example: 填寫備註
      When 住戶 "512-小美" 新增無標示食品：
        | name | food_type | placed_on | expires_on | item_photo | location_photo | remark |
        | 咖哩飯 | cooked | 2026-11-07 |  | 保鮮盒照 |  | 左邊那盒 |
      Then 系統中的物品如下：
        | name | remark   |
        | 咖哩飯 | 左邊那盒 |

    Example: 不填備註也可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name | food_type | placed_on | expires_on | item_photo | location_photo | remark |
        | 咖哩飯 | cooked | 2026-11-07 |  | 保鮮盒照 |  |  |
      Then 系統中的物品如下：
        | name | remark |
        | 咖哩飯 |        |

  Rule: 備註長度不可超過 30 字
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位

    Example: 30 字的備註可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name | food_type | placed_on | expires_on | item_photo | location_photo | remark |
        | 咖哩飯 | cooked | 2026-11-07 |  | 保鮮盒照 |  | 左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊 |
      Then 系統中的物品如下：
        | name | remark |
        | 咖哩飯 | 左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊 |

    Example: 31 字的備註無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name | food_type | placed_on | expires_on | item_photo | location_photo | remark |
        | 咖哩飯 | cooked | 2026-11-07 |  | 保鮮盒照 |  | 左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊盒 |
      Then 操作失敗

  Rule: 備註只能包含中文字、英文字母、數字、空格與 - _ . ( ) % & ' 、，
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位
    # 由後端執行白名單驗證，不依賴前端

    Example: 含白名單外符號的備註無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name | food_type | placed_on | expires_on | item_photo | location_photo | remark |
        | 咖哩飯 | cooked | 2026-11-07 |  | 保鮮盒照 |  | 左邊那盒★ |
      Then 操作失敗

  Rule: 備註以 NFC 正規化並去除前後空白後再檢查與儲存
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位

    Example: 前後有空白的備註以去除空白後的值儲存
      When 住戶 "512-小美" 新增無標示食品：
        | name | food_type | placed_on | expires_on | item_photo | location_photo | remark |
        | 咖哩飯 | cooked | 2026-11-07 |  | 保鮮盒照 |  | " 左邊那盒 " |
      Then 系統中的物品如下：
        | name | remark   |
        | 咖哩飯 | 左邊那盒 |

  Rule: 物品照片必填
    # 來源：BR-09

    Example: 沒有物品照片時無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            |            | 層架位置照     |
      Then 操作失敗

  Rule: 位置照片選填
    # 來源：BR-09、FR-04

    Example: 沒有位置照片也可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | item_photo | location_photo |
        | 咖哩飯 | 保鮮盒照   |                |

  Rule: 每種照片限一張
    # 來源：BR-09

    Example: 物品照片超過一張時無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo         | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照,保鮮盒照2 |                |
      Then 操作失敗

  Rule: 照片格式須為 JPEG 或 PNG
    # 來源：BR-09

    Example: PNG 物品照片可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo  | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | PNG保鮮盒照 |                |
      Then 系統中的物品如下：
        | name   | item_photo  |
        | 咖哩飯 | PNG保鮮盒照 |

    Example: GIF 物品照片無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | GIF照      |                |
      Then 操作失敗

    Example: GIF 位置照片無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   | GIF照          |
      Then 操作失敗

  Rule: 照片格式依實際檔案內容判斷，不只看副檔名
    # 釐清：辨識包裝照片_辨識照片是否也受格式與大小限制
    # 後端須驗證實際 MIME Type 與檔案內容，避免偽裝格式

    Example: 副檔名為 .jpg 但內容為 GIF 的物品照片無法新增
      Given 住戶準備了以下照片：
        | photo  | file_name  | format | size_mb |
        | 偽裝照 | 偽裝照.jpg | GIF    | 2       |
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 偽裝照     |                |
      Then 操作失敗

  Rule: 照片不可超過 5 MiB
    # 來源：BR-09

    Example: 剛好 5 MiB 的照片可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 剛好5MB照  |                |
      Then 系統中的物品如下：
        | name   | item_photo |
        | 咖哩飯 | 剛好5MB照  |

    Example: 超過 5 MiB 的物品照片無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 超過5MB照  |                |
      Then 操作失敗

    Example: 超過 5 MiB 的位置照片無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   | 超過5MB照      |
      Then 操作失敗

  Rule: 放入日不可晚於今天
    # 來源：BR-10

    Example: 放入日為今天可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | placed_on  |
        | 咖哩飯 | 2026-11-07 |

    Example: 放入日為明天無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-08 |            | 保鮮盒照   |                |
      Then 操作失敗

  Rule: 放入日不可早於今天往前 7 天
    # 來源：BR-10

    Example: 放入日為 7 天前可以新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-10-31 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | placed_on  |
        | 咖哩飯 | 2026-10-31 |

    Example: 放入日為 8 天前無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-10-30 |            | 保鮮盒照   |                |
      Then 操作失敗

  Rule: 放入日必須為 YYYY-MM-DD 格式，且為存在的日曆日期
    # 來源：BR-10、4.7 節；v0.5；到期日 3 年上限只適用於包裝食品，無標示食品的到期日由系統推算

    Example: 以斜線分隔的放入日無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026/11/07 |            | 保鮮盒照   |                |
      Then 操作失敗

    Example: 不存在的放入日無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-31 |            | 保鮮盒照   |                |
      Then 操作失敗

  Rule: 食品類型必須為 cooked 或 raw
    # 來源：FR-04；釐清：新增無標示食品_食品類型未提供或不是cooked或raw時如何處理

    Example: 未選擇食品類型時無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 |           | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作失敗

    Example: 食品類型為 packaged 時無法新增
      # 新增物品是同一個 API（POST /items），系統依 food_type 判斷：packaged 且沒有到期日回應 EXPIRY_DATE_REQUIRED（spec.md 2.6.6）
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | packaged  | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作失敗

    Example: 食品類型為未定義的值時無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | frozen    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_FOOD_TYPE"

  Rule: 無標示食品不接受使用者填寫的到期日
    # 來源：BR-12、4.5 節

    Example: 帶有到期日時無法新增
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 | 2026-11-12 | 保鮮盒照   |                |
      Then 操作失敗

  Rule: 無標示食品帶入包裝標示到期日時忽略，到期日仍依類型推算
    # 來源：BR-08、BR-35、spec.md 2.6.6；label_expires_on 只用於判斷包裝食品的到期日來源

    Example: 熟食類帶入包裝標示到期日
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | label_expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 | 2026-11-20       | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | expires_on | expiry_source |
        | 咖哩飯 | 2026-11-10 | type_default  |

  Rule: 新增無標示食品不經過 LLM 辨識
    # 來源：BR-08、情境二

    Example: 新增熟食類咖哩飯時不呼叫辨識服務
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 辨識服務被呼叫的次數為 0

  Rule: 新增後物品屬於新增的住戶、食品類型為所選類型、狀態為 in_fridge
    # 來源：FR-04、4.4 節

    Example: 小美新增熟食類咖哩飯
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   | 層架位置照     |
      Then 系統中的物品如下：
        | name   | owner    | food_type | status    | item_photo | location_photo |
        | 咖哩飯 | 512-小美 | cooked    | in_fridge | 保鮮盒照   | 層架位置照     |

  Rule: 未提供放入日時，放入日為今天
    # 來源：4.3 節

    Example: 不填放入日
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    |           |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | placed_on  |
        | 咖哩飯 | 2026-11-07 |

  Rule: 熟食類的到期日為放入日加 3 天，到期日來源為 type_default
    # 來源：4.2 節、4.5 節、情境二

    Example: 今天放入的咖哩飯
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | expires_on | expiry_source |
        | 咖哩飯 | 2026-11-10 | type_default  |

    Example: 補登 2 天前放入的咖哩飯
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-05 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | expires_on | expiry_source |
        | 咖哩飯 | 2026-11-08 | type_default  |

  Rule: 生鮮類的到期日為放入日加 2 天，到期日來源為 type_default
    # 來源：4.2 節、4.5 節

    Example: 今天放入的生鮮類食品
      When 住戶 "512-小美" 新增無標示食品：
        | name     | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 切好的水果 | raw       | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name     | expires_on | expiry_source |
        | 切好的水果 | 2026-11-09 | type_default  |

  Rule: 推算出的到期日早於今天仍可新增，新增後新鮮度為 expired
    # 釐清：FoodItem_新增時到期日已早於今天是否允許新增

    Example: 補登 7 天前放入的咖哩飯
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-10-31 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | expires_on | status    |
        | 咖哩飯 | 2026-11-03 | in_fridge |
      And 物品 "咖哩飯" 的新鮮度為 "expired"

  Rule: 管理清理期限為放入日加最長存放天數
    # 釐清：FoodItem_是否限制物品的最長存放天數

    Example: 最長存放天數為預設的 30 天
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | placed_on  | management_expired_on |
        | 咖哩飯 | 2026-11-07 | 2026-12-07            |

  Rule: 開始提醒日為到期日減 1 天與放入日兩者中較晚的日期
    # 來源：4.2 節、4.5 節、FR-05、情境二

    Example: 熟食類咖哩飯
      When 住戶 "512-小美" 新增無標示食品：
        | name   | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 咖哩飯 | cooked    | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name   | remind_from |
        | 咖哩飯 | 2026-11-09  |

    Example: 生鮮類食品
      When 住戶 "512-小美" 新增無標示食品：
        | name     | food_type | placed_on  | expires_on | item_photo | location_photo |
        | 切好的水果 | raw       | 2026-11-07 |            | 保鮮盒照   |                |
      Then 系統中的物品如下：
        | name     | remind_from |
        | 切好的水果 | 2026-11-08  |
