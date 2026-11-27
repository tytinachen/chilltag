# 來源：FR-03、FR-05、BR-03、BR-07、BR-09、BR-10、BR-11、4.3 節、4.5 節、情境一
# 照片表格的 size_mb 以 MiB 計（1 MiB = 1,048,576 bytes），5 即 5,242,880 bytes；照片處理流程見 spec.md 4.13 節
# 表格中空白欄位表示未提供該欄位；以 "" 包住的值表示原樣字串（含前後空白）；字串中的 \t 表示 Tab 控制字元（U+0009）
# \uXXXX 表示該碼位的 Unicode 字元（茶 為相容字元「茶」，NFC 後為 U+8336「茶」）；長度以 Unicode 字元數計算
# 失敗原因與 HTTP 狀態碼的對應見 spec.md 2.4 節
Feature: 新增包裝食品
  住戶新增有標示的包裝食品，資料包含名稱、到期日、放入日、物品照片、選填的位置照片；
  系統決定到期日來源與開始提醒日。

  Background:
    Given 今天是 "2026-11-07"
    And 系統中已有以下住戶：
      | label    |
      | 305-小林 |
    And 住戶準備了以下照片：
      | photo      | format | size_mb |
      | 鮮奶包裝照 | JPEG   | 2       |
      | 鮮奶照     | JPEG   | 2       |
      | 鮮奶照2    | JPEG   | 2       |
      | 門邊位置照 | JPEG   | 2       |
      | PNG鮮奶照  | PNG    | 2       |
      | GIF照      | GIF    | 2       |
      | 剛好5MB照  | JPEG   | 5       |
      | 超過5MB照  | JPEG   | 5.1     |

  Rule: 新增物品必須附上有效的擁有者金鑰
    # 來源：BR-03、BR-31

    Example: 訪客未附金鑰時無法新增
      When 訪客新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作因權限不足而失敗

    Example: 擁有者金鑰無效時無法新增
      When 擁有者金鑰無效的使用者新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作因金鑰無效而失敗

  Rule: 管理金鑰不能新增物品
    # v0.5：管理金鑰呼叫住戶專用的操作時，操作因權限不足而失敗（BR-31、2.4 節）
    # 管理員本人要冰東西時，另外登記住戶標籤並以擁有者金鑰操作

    Example: 管理員新增包裝食品
      When 管理員新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作因權限不足而失敗

  Rule: 名稱長度不可少於 1 字
    # 來源：4.3 節

    Example: 名稱為空時無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        |      | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

    Example: 1 字的名稱可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 奶   | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | owner    |
        | 奶   | 305-小林 |

  Rule: 名稱長度不可超過 30 字
    # 來源：4.3 節

    Example: 30 字的名稱可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name                           | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name                           | owner    |
        | 鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶 | 305-小林 |

    Example: 31 字的名稱無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name                            | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮奶鮮 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

  Rule: 名稱去除前後空白後再檢查長度與儲存
    # 釐清：FoodItem_文字欄位是否先去除前後空白再檢查長度

    Example: 前後有空白的名稱以去除空白後的值儲存
      When 住戶 "305-小林" 新增包裝食品：
        | name     | expires_on | placed_on  | item_photo | location_photo |
        | " 鮮奶 " | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | owner    |
        | 鮮奶 | 305-小林 |

    Example: 全由空白組成的名稱無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name  | expires_on | placed_on  | item_photo | location_photo |
        | "   " | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

  Rule: 名稱不可包含控制字元
    # 釐清：登記標籤_標籤是否必須符合房號加稱呼的格式

    Example: 含 Tab 控制字元的名稱無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name    | expires_on | placed_on  | item_photo | location_photo |
        | 鮮\t奶  | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

  Rule: 名稱只能包含中文字、英文字母、數字、空格與 - _ . ( ) % & ' 、，
    # 釐清：FoodItem_名稱標籤與清理者名稱的字數以何種單位計算
    # 由後端執行白名單驗證，不依賴前端

    Example: 含 % 的名稱可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name    | expires_on | placed_on  | item_photo | location_photo |
        | 2% 牛奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name    | owner    |
        | 2% 牛奶 | 305-小林 |

    Example: 含 & 的名稱可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name     | expires_on | placed_on  | item_photo | location_photo |
        | B&B 布丁 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name     | owner    |
        | B&B 布丁 | 305-小林 |

    Example: 含 emoji 的名稱無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name     | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶😀   | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

    Example: 顏文字名稱無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name     | expires_on | placed_on  | item_photo | location_photo |
        | (｡◕‿◕｡) | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

    Example: 含白名單外符號的名稱無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name   | expires_on | placed_on  | item_photo | location_photo |
        | 布丁★ | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

  Rule: 名稱以 NFC 正規化後再檢查與儲存
    # 釐清：FoodItem_名稱標籤與清理者名稱的字數以何種單位計算

    Example: 相容字元以正規化後的字元儲存
      When 住戶 "305-小林" 新增包裝食品：
        | name     | expires_on | placed_on  | item_photo | location_photo |
        | 綠茶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | owner    |
        | 綠茶 | 305-小林 |

  Rule: 備註選填，新增後保存送出的備註
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位

    Example: 填寫備註
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on | item_photo | location_photo | remark |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照 |  | 左邊那盒 |
      Then 系統中的物品如下：
        | name | remark   |
        | 鮮奶 | 左邊那盒 |

    Example: 不填備註也可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on | item_photo | location_photo | remark |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照 |  |  |
      Then 系統中的物品如下：
        | name | remark |
        | 鮮奶 |        |

  Rule: 備註長度不可超過 30 字
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位

    Example: 30 字的備註可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on | item_photo | location_photo | remark |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照 |  | 左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊 |
      Then 系統中的物品如下：
        | name | remark |
        | 鮮奶 | 左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊 |

    Example: 31 字的備註無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on | item_photo | location_photo | remark |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照 |  | 左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊那盒左邊盒 |
      Then 操作失敗

  Rule: 備註只能包含中文字、英文字母、數字、空格與 - _ . ( ) % & ' 、，
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位
    # 由後端執行白名單驗證，不依賴前端

    Example: 含白名單外符號的備註無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on | item_photo | location_photo | remark |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照 |  | 左邊那盒★ |
      Then 操作失敗

  Rule: 備註以 NFC 正規化並去除前後空白後再檢查與儲存
    # 釐清：FoodItem_同一主人的外觀相同物品是否需要額外的區分欄位

    Example: 前後有空白的備註以去除空白後的值儲存
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on | item_photo | location_photo | remark |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照 |  | " 左邊那盒 " |
      Then 系統中的物品如下：
        | name | remark   |
        | 鮮奶 | 左邊那盒 |

  Rule: 物品照片必填
    # 來源：BR-09

    Example: 沒有物品照片時無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 |            | 門邊位置照     |
      Then 操作失敗

  Rule: 沿用辨識時的照片作為物品照片時，前端重新上傳同一份照片檔案
    # 來源：情境一、BR-09；v0.4 取消照片參照（取代釐清：辨識包裝照片_辨識用的照片是否直接作為物品照片）
    # 辨識完成後系統不保留照片；新增時重新上傳的照片與一般上傳的物品照片適用相同的驗證

    Example: 辨識後重新上傳鮮奶包裝照作為物品照片
      Given 辨識服務對照片 "鮮奶包裝照" 回傳以下結果：
        | suggested_name | label_expires_on |
        | 鮮奶           | 2026-11-14       |
      And 住戶 "305-小林" 已上傳照片 "鮮奶包裝照" 進行辨識
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | label_expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-14       | 2026-11-07 | 鮮奶包裝照 | 門邊位置照     |
      Then 系統中的物品如下：
        | name | item_photo | location_photo | expiry_source |
        | 鮮奶 | 鮮奶包裝照 | 門邊位置照     | label         |

  Rule: 位置照片選填
    # 來源：BR-09、FR-03

    Example: 沒有位置照片也可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | item_photo | location_photo |
        | 鮮奶 | 鮮奶照     |                |

  Rule: 每種照片限一張
    # 來源：BR-09

    Example: 物品照片超過一張時無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo     | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照,鮮奶照2 |                |
      Then 操作失敗

  Rule: 照片格式須為 JPEG 或 PNG
    # 來源：BR-09

    Example: PNG 物品照片可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | PNG鮮奶照  |                |
      Then 系統中的物品如下：
        | name | item_photo |
        | 鮮奶 | PNG鮮奶照  |

    Example: GIF 物品照片無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | GIF照      |                |
      Then 操作失敗

    Example: GIF 位置照片無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     | GIF照          |
      Then 操作失敗

  Rule: 照片格式依實際檔案內容判斷，不只看副檔名
    # 釐清：辨識包裝照片_辨識照片是否也受格式與大小限制
    # 後端須驗證實際 MIME Type 與檔案內容，避免偽裝格式

    Example: 副檔名為 .jpg 但內容為 GIF 的物品照片無法新增
      Given 住戶準備了以下照片：
        | photo  | file_name  | format | size_mb |
        | 偽裝照 | 偽裝照.jpg | GIF    | 2       |
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 偽裝照     |                |
      Then 操作失敗

  Rule: 儲存的照片已移除中繼資料並重新編碼
    # 來源：BR-09、NFR-04、spec.md 4.13 節；依 EXIF 方向轉正後以原格式重新編碼，不保留 GPS、拍攝時間、裝置資訊與內嵌縮圖

    Example: 含 GPS 與拍攝時間的照片，儲存後不含中繼資料
      Given 住戶準備了以下照片：
        | photo    | format | size_mb | metadata                       | orientation |
        | 含定位照 | JPEG   | 3       | GPS、拍攝時間、裝置型號、縮圖 | 旋轉 90 度  |
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 含定位照   |                |
      Then 儲存的物品照片格式為 "JPEG"
      And 儲存的物品照片不含任何中繼資料
      And 儲存的物品照片已依方向轉正

    Example: 重新編碼後超過 5 MiB 時由系統壓縮，新增仍成功
      Given 住戶準備了以下照片：
        | photo      | format | size_mb | size_after_reencode_mb |
        | 高畫質照   | PNG    | 4.9     | 5.4                    |
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 高畫質照   |                |
      Then 系統中的物品如下：
        | name | item_photo |
        | 鮮奶 | 高畫質照   |
      And 儲存的物品照片大小不超過 5 MiB

  Rule: 照片尺寸不可超過長邊 16,384 px 或總像素 50,000,000
    # 來源：BR-09、spec.md 4.13 節；先讀取影像標頭判斷尺寸，避免解壓縮炸彈

    Example: 總像素超過上限的照片無法新增
      Given 住戶準備了以下照片：
        | photo    | format | size_mb | width | height |
        | 巨幅照   | PNG    | 1       | 10000 | 6000   |
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 巨幅照     |                |
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_IMAGE"

    Example: 0 byte 的照片無法新增
      Given 住戶準備了以下照片：
        | photo  | format | size_mb |
        | 空檔照 | JPEG   | 0       |
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 空檔照     |                |
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_IMAGE"

  Rule: 照片不可超過 5 MiB
    # 來源：BR-09

    Example: 剛好 5 MiB 的照片可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 剛好5MB照  |                |
      Then 系統中的物品如下：
        | name | item_photo |
        | 鮮奶 | 剛好5MB照  |

    Example: 超過 5 MiB 的物品照片無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 超過5MB照  |                |
      Then 操作失敗

    Example: 超過 5 MiB 的位置照片無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     | 超過5MB照      |
      Then 操作失敗

  Rule: 放入日不可晚於今天
    # 來源：BR-10

    Example: 放入日為今天可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | placed_on  |
        | 鮮奶 | 2026-11-07 |

    Example: 放入日為明天無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-08 | 鮮奶照     |                |
      Then 操作失敗

  Rule: 放入日不可早於今天往前 7 天
    # 來源：BR-10

    Example: 放入日為 7 天前可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-10-31 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | placed_on  |
        | 鮮奶 | 2026-10-31 |

    Example: 放入日為 8 天前無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-10-30 | 鮮奶照     |                |
      Then 操作失敗

  Rule: 包裝食品必須有到期日
    # 來源：BR-11、4.5 節

    Example: 沒有到期日時無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 |            | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

  Rule: 到期日不可早於放入日
    # 來源：BR-11

    Example: 到期日等於放入日可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-07 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | placed_on  | expires_on |
        | 鮮奶 | 2026-11-07 | 2026-11-07 |

    Example: 到期日早於放入日無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-06 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

  Rule: 日期必須為 YYYY-MM-DD 格式，且為存在的日曆日期
    # 來源：BR-10、4.7 節；v0.5

    Example: 存在的日期可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2027-02-28 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | expires_on |
        | 鮮奶 | 2027-02-28 |

    Example: 不存在的日期無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2027-02-30 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

    Example: 以斜線分隔的日期無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2027/02/28 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

    Example: 月與日未補零的日期無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2027-2-8   | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

    Example: 放入日格式錯誤無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026/11/07 | 鮮奶照     |                |
      Then 操作失敗

    Example: 包裝標示到期日格式錯誤無法新增
      # 2.6.2：label_expires_on 與其他日期欄位相同，格式錯誤回 INVALID_DATE_FORMAT
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | label_expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026/11/14       | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_DATE_FORMAT"

  Rule: 包裝食品的到期日不可晚於今天加 3 年（以日曆日期計算）
    # 來源：BR-11；v0.5；「今天」以 Asia/Taipei 計算；只適用於包裝食品
    # 2 月 29 日加 3 年遇到非閏年時取 2 月 28 日

    Example: 到期日剛好是今天加 3 年可以新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 醬料 | 2029-11-07 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | expires_on |
        | 醬料 | 2029-11-07 |

    Example: 到期日晚於今天加 3 年一天無法新增
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 醬料 | 2029-11-08 | 2026-11-07 | 鮮奶照     |                |
      Then 操作失敗

    Example: 今天是 2 月 29 日時，最晚可設定到 3 年後的 2 月 28 日
      # 本 Example 的「今天是」覆蓋 Background 的日期
      Given 今天是 "2028-02-29"
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 醬料 | 2031-02-28 | 2028-02-29 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | expires_on |
        | 醬料 | 2031-02-28 |

    Example: 今天是 2 月 29 日時，3 年後的 3 月 1 日無法設定
      # 本 Example 的「今天是」覆蓋 Background 的日期
      Given 今天是 "2028-02-29"
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 醬料 | 2031-03-01 | 2028-02-29 | 鮮奶照     |                |
      Then 操作失敗

  Rule: 到期日早於今天仍可新增，新增後新鮮度為 expired
    # 釐清：FoodItem_新增時到期日已早於今天是否允許新增

    Example: 補登包裝日期已過的鮮奶
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-05 | 2026-11-01 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | expires_on | status    |
        | 鮮奶 | 2026-11-05 | in_fridge |
      And 物品 "鮮奶" 的新鮮度為 "expired"

  Rule: 新增後物品屬於新增的住戶、食品類型為 packaged、狀態為 in_fridge
    # 來源：FR-03、4.4 節

    Example: 小林新增鮮奶
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     | 門邊位置照     |
      Then 系統中的物品如下：
        | name | owner    | food_type | status    | item_photo | location_photo |
        | 鮮奶 | 305-小林 | packaged  | in_fridge | 鮮奶照     | 門邊位置照     |

  Rule: 未提供放入日時，放入日為今天
    # 來源：4.3 節

    Example: 不填放入日
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 |           | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | placed_on  |
        | 鮮奶 | 2026-11-07 |

  Rule: 到期日為使用者送出的日期
    # 來源：4.5 節

    Example: 送出到期日 2026-11-14
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | expires_on |
        | 鮮奶 | 2026-11-14 |

  Rule: 送出的包裝標示到期日與到期日相同時，到期日來源為 label
    # 來源：4.5 節、BR-35、情境一；釐清：新增包裝食品_系統如何判定送出的到期日沿用辨識草稿且未修改
    # label_expires_on 為辨識草稿上的包裝標示到期日，新增時由前端一併送出供系統比對
    # 已知限制：照片與 label_expires_on 都由前端重新提交，系統無法驗證它們來自同一次辨識；
    # expiry_source 只用於顯示，不影響提醒、新鮮度與清理的判斷

    Example: 直接送出草稿上的到期日
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | label_expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-14       | 2026-11-07 | 鮮奶照     | 門邊位置照     |
      Then 系統中的物品如下：
        | name | expires_on | expiry_source |
        | 鮮奶 | 2026-11-14 | label         |

  Rule: 送出的包裝標示到期日與到期日不同時，到期日以使用者送出的為準，到期日來源為 manual
    # 來源：4.5 節、情境一；釐清：新增包裝食品_系統如何判定送出的到期日沿用辨識草稿且未修改

    Example: 修改草稿上的到期日後送出
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | label_expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-15 | 2026-11-14       | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | expires_on | expiry_source |
        | 鮮奶 | 2026-11-15 | manual        |

  Rule: 未送出包裝標示到期日時，到期日來源為 manual
    # 來源：4.5 節、BR-07、情境一；釐清：新增包裝食品_系統如何判定送出的到期日沿用辨識草稿且未修改

    Example: 辨識讀不到日期或未經辨識，使用者自己輸入到期日
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | label_expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 |                  | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | expires_on | expiry_source |
        | 鮮奶 | 2026-11-14 | manual        |

  Rule: 辨識次數已達上限時，仍可不經辨識直接手動新增包裝食品
    # 來源：BR-33、BR-38；手動輸入是獨立的新增流程，不再呼叫辨識 API

    Example: 小林今天辨識次數用完後，手動輸入名稱與到期日新增鮮奶
      Given 住戶 "305-小林" 在 "2026-11-07" 已進行 30 次辨識
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | expires_on | expiry_source | item_photo |
        | 鮮奶 | 2026-11-14 | manual        | 鮮奶照     |
      And 辨識服務被呼叫的次數為 0

  Rule: 管理清理期限為放入日加最長存放天數
    # 釐清：FoodItem_是否限制物品的最長存放天數

    Example: 最長存放天數為預設的 30 天
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 醬料 | 2027-05-01 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | placed_on  | management_expired_on |
        | 醬料 | 2026-11-07 | 2026-12-07            |

    Example: 管理員已將最長存放天數改為 14 天
      Given 最長存放天數為 14 天
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 醬料 | 2027-05-01 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | placed_on  | management_expired_on |
        | 醬料 | 2026-11-07 | 2026-11-21            |

  Rule: 開始提醒日為到期日減 3 天與放入日兩者中較晚的日期
    # 來源：4.2 節、4.5 節、FR-05、情境一

    Example: 到期日減 3 天晚於放入日
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-14 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | remind_from |
        | 鮮奶 | 2026-11-11  |

    Example: 放入時已進入提醒期間，開始提醒日為放入日
      When 住戶 "305-小林" 新增包裝食品：
        | name | expires_on | placed_on  | item_photo | location_photo |
        | 鮮奶 | 2026-11-09 | 2026-11-07 | 鮮奶照     |                |
      Then 系統中的物品如下：
        | name | remind_from |
        | 鮮奶 | 2026-11-07  |
