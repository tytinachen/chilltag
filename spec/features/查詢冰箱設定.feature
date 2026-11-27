# 來源：FR-10、BR-05、BR-22、BR-31、spec.md 2.1 節（管理員在新裝置驗證管理金鑰）
# API：GET /settings，只供管理員使用；看板不回傳設定的修改紀錄（只回傳 max_storage_days）
# 失敗原因與 HTTP 狀態碼的對應見 spec.md 2.4、2.5 節
Feature: 查詢冰箱設定
  管理員查看目前的最長存放天數與最後修改紀錄；管理員在新裝置輸入管理金鑰時，也以此驗證金鑰是否有效。

  Background:
    Given 系統中已有以下住戶：
      | label    |
      | 305-小林 |

  Rule: 管理員可以查看冰箱設定與最後修改紀錄
    # 來源：FR-10、BR-22

    Example: 修改過的設定
      Given 冰箱設定如下：
        | max_storage_days | updated_at                | updated_by |
        | 14               | 2026-11-10T09:00:00+08:00 | 舍監王小姐 |
      When 管理員查詢冰箱設定
      Then 回傳的冰箱設定如下：
        | max_storage_days | updated_at                | updated_by |
        | 14               | 2026-11-10T09:00:00+08:00 | 舍監王小姐 |

    Example: 從未修改過的設定，修改紀錄為空
      Given 最長存放天數為 30 天
      When 管理員查詢冰箱設定
      Then 回傳的冰箱設定如下：
        | max_storage_days | updated_at | updated_by |
        | 30               |            |            |

  Rule: 只有管理員可以查看冰箱設定
    # 來源：BR-05、BR-31

    Example: 住戶無法查看
      When 住戶 "305-小林" 查詢冰箱設定
      Then 操作因權限不足而失敗
      And 失敗原因代碼為 "ADMIN_ONLY"

    Example: 訪客無法查看
      When 訪客查詢冰箱設定
      Then 操作因權限不足而失敗
      And 失敗原因代碼為 "KEY_REQUIRED"

  Rule: 管理金鑰無效時操作因金鑰無效而失敗，前端可據此判斷新裝置輸入的管理金鑰是否有效
    # 來源：BR-31、spec.md 2.1 節

    Example: 新裝置輸入錯誤的管理金鑰
      When 管理金鑰無效的使用者查詢冰箱設定
      Then 操作因金鑰無效而失敗
