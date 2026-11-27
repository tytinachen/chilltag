# 來源：FR-07、BR-23、BR-31、BR-36、NFR-03、spec.md 2.6.4、2.6.5
# 照片表格的 size_mb 以 MiB 計（1 MiB = 1,048,576 bytes），5 即 5,242,880 bytes；照片處理流程見 spec.md 4.13 節
# API：GET /items/{itemId}/photos/{kind}，kind 只允許 item（物品照片）與 location（位置照片）
# 表格中 item_photo、location_photo 以照片名稱表示；空白表示沒有上傳
# 失敗原因與 HTTP 狀態碼的對應見 spec.md 2.4、2.5 節
Feature: 讀取物品照片
  看板只回傳照片 API 路徑；前端以照片 API 讀取照片的二進位資料。
  冰箱中物品的物品照片任何人都能讀取；位置照片，以及已取走、已清理物品的照片，只有主人與管理員能讀取。

  Background:
    Given 系統中已有以下住戶：
      | label    |
      | 305-小林 |
      | 512-小美 |
    And 住戶準備了以下照片：
      | photo      | format | size_mb |
      | 鮮奶照     | JPEG   | 2       |
      | 門邊位置照 | JPEG   | 2       |
      | 優格照     | PNG    | 2       |
    And 系統中已有以下物品：
      | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status    | item_photo | location_photo |
      | 鮮奶 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | in_fridge | 鮮奶照     | 門邊位置照     |
      | 優格 | 305-小林 | packaged  | 2026-11-07 | 2026-11-13 | label         | 2026-11-10  | taken     | 優格照     |                |

  Rule: 任何人都可以讀取冰箱中物品的物品照片
    # 來源：BR-23、2.6.5

    Example: 訪客讀取鮮奶的物品照片
      Given 今天是 "2026-11-10"
      When 訪客讀取物品 "鮮奶" 的 "item" 照片
      Then 回傳照片 "鮮奶照"
      And 回應的 Content-Type 為 "image/jpeg"

    Example: 其他住戶讀取鮮奶的物品照片
      Given 今天是 "2026-11-10"
      When 住戶 "512-小美" 讀取物品 "鮮奶" 的 "item" 照片
      Then 回傳照片 "鮮奶照"

  Rule: 位置照片只有主人與管理員可以讀取
    # 來源：BR-23、2.6.5

    Example: 主人讀取自己的位置照片
      Given 今天是 "2026-11-10"
      When 住戶 "305-小林" 讀取物品 "鮮奶" 的 "location" 照片
      Then 回傳照片 "門邊位置照"

    Example: 管理員讀取位置照片
      Given 今天是 "2026-11-10"
      When 管理員讀取物品 "鮮奶" 的 "location" 照片
      Then 回傳照片 "門邊位置照"

    Example: 訪客無法讀取位置照片
      Given 今天是 "2026-11-10"
      When 訪客讀取物品 "鮮奶" 的 "location" 照片
      Then 操作因權限不足而失敗
      And 失敗原因代碼為 "PHOTO_FORBIDDEN"

    Example: 其他住戶無法讀取位置照片
      Given 今天是 "2026-11-10"
      When 住戶 "512-小美" 讀取物品 "鮮奶" 的 "location" 照片
      Then 操作因權限不足而失敗
      And 失敗原因代碼為 "PHOTO_FORBIDDEN"

  Rule: 已取走或已清理物品的物品照片只有主人與管理員可以讀取
    # 來源：BR-16、BR-23、2.6.5

    Example: 主人讀取已取走優格的物品照片
      Given 今天是 "2026-11-12"
      When 住戶 "305-小林" 讀取物品 "優格" 的 "item" 照片
      Then 回傳照片 "優格照"
      And 回應的 Content-Type 為 "image/png"

    Example: 訪客無法讀取已取走優格的物品照片
      Given 今天是 "2026-11-12"
      When 訪客讀取物品 "優格" 的 "item" 照片
      Then 操作因權限不足而失敗
      And 失敗原因代碼為 "PHOTO_FORBIDDEN"

  Rule: 沒有權限時一律回應權限不足，不透露照片是否存在
    # 來源：2.6.5；權限只依身分、照片種類與物品狀態判斷

    Example: 訪客讀取沒有上傳的位置照片，仍回應權限不足
      Given 今天是 "2026-11-12"
      When 訪客讀取物品 "優格" 的 "location" 照片
      Then 操作因權限不足而失敗
      And 失敗原因代碼為 "PHOTO_FORBIDDEN"

  Rule: 有權限但照片不存在、沒有上傳或已被刪除時，回應找不到照片
    # 來源：BR-36、2.6.5；照片清理作業刪除照片後，取圖 API 立即回應找不到照片

    Example: 主人讀取沒有上傳的位置照片
      Given 今天是 "2026-11-12"
      When 住戶 "305-小林" 讀取物品 "優格" 的 "location" 照片
      Then 操作失敗
      And 失敗原因代碼為 "PHOTO_NOT_FOUND"

    Example: 取走滿 30 天、照片已刪除後，主人讀取物品照片
      Given 現在時間是 "2026-12-12T20:00:00+08:00"
      And 系統中已有以下物品：
        | name | owner    | food_type | placed_on  | expires_on | expiry_source | remind_from | status | taken_at                  | item_photo |
        | 布丁 | 305-小林 | packaged  | 2026-11-07 | 2026-11-14 | label         | 2026-11-11  | taken  | 2026-11-12T20:00:00+08:00 | 鮮奶照     |
      And 照片清理作業已執行
      When 住戶 "305-小林" 讀取物品 "布丁" 的 "item" 照片
      Then 操作失敗
      And 失敗原因代碼為 "PHOTO_NOT_FOUND"

  Rule: 物品不存在時回應找不到物品
    # 來源：2.6.5

    Example: 讀取不存在物品的照片
      Given 今天是 "2026-11-10"
      When 訪客讀取物品 "不存在品" 的 "item" 照片
      Then 操作失敗
      And 失敗原因代碼為 "ITEM_NOT_FOUND"

  Rule: kind 只允許 item 或 location
    # 來源：2.6.5

    Example: kind 為 receipt
      Given 今天是 "2026-11-10"
      When 訪客讀取物品 "鮮奶" 的 "receipt" 照片
      Then 操作失敗
      And 失敗原因代碼為 "INVALID_PARAMETER"

  Rule: 照片回應不允許快取
    # 來源：2.6.5；避免照片被刪除或可見範圍改變後仍被瀏覽器或代理快取使用

    Example: 讀取照片的回應帶有不快取的標頭
      Given 今天是 "2026-11-10"
      When 住戶 "305-小林" 讀取物品 "鮮奶" 的 "location" 照片
      Then 回應的 Cache-Control 為 "no-store"

  Rule: 帶無效的金鑰讀取照片時操作因金鑰無效而失敗
    # 來源：BR-31、2.4 節；即使是公開的物品照片也不降級為訪客

    Example: 擁有者金鑰無效時讀取物品照片
      Given 今天是 "2026-11-10"
      When 擁有者金鑰無效的使用者讀取物品 "鮮奶" 的 "item" 照片
      Then 操作因金鑰無效而失敗
