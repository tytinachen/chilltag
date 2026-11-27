# 02 API Design｜ChillTag API 設計

> 狀態：**Design Only**。
> 依據：[`spec.md`](../spec.md) v0.8 第 2.4～2.6 節與第 8 節、功能模型 [`spec/features/`](../spec/features/)。本文件與規格不一致時，以規格為準。
> 需求（FR、BR、AC）見 [`01-requirements.md`](01-requirements.md)；完整的機器可讀定義見 [`03-openapi.yaml`](03-openapi.yaml)；分層架構與資料表見 [`04-architecture-data-model.md`](04-architecture-data-model.md)。

---

## 1. 設計原則

| 原則 | 說明 |
|---|---|
| 以資源命名 | Path 使用名詞複數（`/items`、`/residents`），動作由 HTTP Method 表達 |
| 動作也是資源 | 「取走」「清理」「辨識」是會改變狀態或產生結果的處理請求，以 `POST /takeouts`、`POST /clearances`、`POST /recognitions` 表示，不使用 `/items/{id}/take` 這類動詞路徑（見第 1.1 節） |
| 修改用 `PATCH` | 修正物品、修改設定都只送出要變更的欄位，沒帶的欄位不變更 |
| 版本前綴 | 所有 API 都在 `/api/v1` 之下；本文件的 Path 一律省略前綴，例如 `/items` 即 `/api/v1/items` |
| 不做登入 | 以 Header 傳送金鑰辨識身分（第 3.2 節），沒有 Session、Cookie 或 Token 交換 API |
| 錯誤可程式判斷 | 錯誤回應一律附穩定的 `code`，前端依 `code` 決定處理方式，`message` 只給使用者看 |

**規模說明**：作業建議 2～4 條 API，本設計共 11 條。核心流程只用到 #2、#3、#4、#7、#6（第 5 節）；其餘來自「不登入但仍要區分使用者」（#1）、規格釐清中新增的批次清理（#8）與最長存放天數設定（#9）、保護位置照片可見範圍的照片 API（#10），以及管理員查看設定與在新裝置驗證管理金鑰的 #11。取捨過程見 [`05-ai-collaboration.md`](05-ai-collaboration.md)。

### 1.1 資源（Resources）

每個 Path 都是名詞，但不一定對應一張資料表。依「這個名詞代表什麼、有沒有被儲存」分為五種：

| 種類 | 判斷方式 | 資源 | Path | Method | 對應的 Entity（docs/04） |
|---|---|---|---|---|---|
| 主要資源 | 有自己的資料表，可以建立、查詢 | Resident | `/residents` | POST | Resident |
| | | Item | `/items`（Collection）、`/items/{itemId}`（Item） | POST、GET；PATCH | FoodItem |
| 子資源 | 屬於某個主要資源，以路徑表達從屬關係 | Photo | `/items/{itemId}/photos/{kind}` | GET | FoodItem 的 `item_photo`、`location_photo` |
| 單一資源 | 全系統只有一個，Path 沒有 ID | Setting | `/settings` | GET、PATCH | FridgeSetting（固定一筆） |
| 衍生資源 | 不儲存，每次查詢依規則從其他資料計算 | Reminder | `/reminders` | GET | 由 FoodItem 依提醒條件篩選 |
| 處理請求資源 | 以 POST 送出一筆「請求」，結果記錄在其他資源上或不保存，因此回 200 而不是 201 | Recognition | `/recognitions` | POST | 不保存結果；只寫入計數用的 RecognitionRequest |
| | | Takeout | `/takeouts` | POST | 結果記錄在 FoodItem 的 `taken_at` |
| | | Clearance | `/clearances` | POST | 結果記錄在 FoodItem 的 `cleared_at`、`cleared_by` |

**處理請求資源的設計理由**：

1. **Path 仍是名詞**：`/takeouts` 是「取走請求」的集合，不是 `/items/{id}/take` 這種把動作寫進 Path 的寫法。v0.4 曾用 `/items/{itemId}/take`，v0.7 改為 `/takeouts`，原因就是不把動作放進 Path。
2. **不用 `PATCH /items/{itemId}` 修改 `status`**：取走、清理與修正的權限不同（修正與取走限主人、清理限管理員），前置條件不同（清理須為可清理的物品），並行衝突的處理不同（後到的取走回 409、後到的清理列入略過清單），清理還需要一次處理多個物品。分成獨立的資源，每條 API 只負責一種操作，權限與 Schema 都比較清楚。
3. **回 200 而不是 201**：這三條沒有建立新的、可以查詢的資源，所以不回 201，也不附 `Location`。

**沒有提供的操作**：Item 沒有 `GET /items/{itemId}` 與 `DELETE`、Resident 沒有 `GET`，理由見第 2 節「沒有設計的 API」。

## 2. API 總覽

| # | Resource | Method | Path | 用途 | 身分 | 成功 | 對應 FR |
|:-:|---|---|---|---|---|:-:|---|
| 1 | Resident | POST | `/residents` | 登記標籤，取得擁有者金鑰 | 訪客 | 201 | FR-01 |
| 2 | Recognition | POST | `/recognitions` | 上傳包裝照片，取得辨識草稿（**亮點**） | 住戶 | 200 | FR-02 |
| 3 | Item | POST | `/items` | 新增物品（包裝或無標示，以 `food_type` 區分） | 住戶 | 201 | FR-03、FR-04、FR-05 |
| 4 | Item | GET | `/items` | 冰箱看板（篩選、排序；欄位依身分而不同） | 所有人 | 200 | FR-07 |
| 5 | Item | PATCH | `/items/{itemId}` | 修正名稱、備註、包裝食品的到期日 | 住戶（限本人） | 200 | FR-09 |
| 6 | Takeout | POST | `/takeouts` | 標記已取走 | 住戶（限本人） | 200 | FR-09 |
| 7 | Reminder | GET | `/reminders` | 我的提醒清單 | 住戶 | 200 | FR-06 |
| 8 | Clearance | POST | `/clearances` | 清理物品（單筆或批次 1～50 個） | 管理員 | 200 | FR-08 |
| 9 | Setting | PATCH | `/settings` | 修改最長存放天數 | 管理員 | 200 | FR-10 |
| 10 | Photo | GET | `/items/{itemId}/photos/{kind}` | 讀取物品照片或位置照片（二進位） | 依可見範圍 | 200 | FR-07 |
| 11 | Setting | GET | `/settings` | 查看冰箱設定與最後修改紀錄；新裝置驗證管理金鑰 | 管理員 | 200 | FR-10 |

**各 API 可能的錯誤狀態碼**（代碼明細見第 4 節各 API 與第 3.7 節）：

| # | API | 400 | 401 | 403 | 404 | 409 | 413 | 422 | 429 |
|:-:|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| 1 | `POST /residents` | ✓ | ✓ | ✓ | | ✓ | | ✓ | |
| 2 | `POST /recognitions` | ✓ | ✓ | ✓ | | | ✓ | ✓ | ✓ |
| 3 | `POST /items` | ✓ | ✓ | ✓ | | | ✓ | ✓ | |
| 4 | `GET /items` | ✓ | ✓ | ✓ | | | | | |
| 5 | `PATCH /items/{itemId}` | ✓ | ✓ | ✓ | ✓ | ✓ | | ✓ | |
| 6 | `POST /takeouts` | ✓ | ✓ | ✓ | ✓ | ✓ | | | |
| 7 | `GET /reminders` | ✓ | ✓ | ✓ | | | | | |
| 8 | `POST /clearances` | ✓ | ✓ | ✓ | | | | ✓ | |
| 9 | `PATCH /settings` | ✓ | ✓ | ✓ | | | | ✓ | |
| 10 | `GET /items/{itemId}/photos/{kind}` | ✓ | ✓ | ✓ | ✓ | | | | |
| 11 | `GET /settings` | ✓ | ✓ | ✓ | | | | | |

所有 API 都可能回 500 `INTERNAL_SERVER_ERROR`，表中不另外列出。路由層級的錯誤也不列在表中：未定義的路徑回 404 `RESOURCE_NOT_FOUND`，路徑存在但不支援該 Method 回 405 `METHOD_NOT_ALLOWED`（第 3.8 節）。

**沒有設計的 API**：

| 沒有的 API | 原因 |
|---|---|
| `GET /items/{itemId}` | 看板一次回傳全部物品，新增、修正、取走的回應也直接附上 `Item`，前端不需要單筆查詢；因此 `POST /items` 不附 `Location` 標頭 |
| `GET /residents/me` | 其他裝置輸入既有金鑰時，以 `GET /reminders` 驗證（401 即無效），MVP 不另設 |
| `DELETE /items/{itemId}` | 物品不刪除；離開冰箱只透過取走或清理改變狀態，紀錄保留 |
| 食品類型查詢 | 只有三種固定類型，寫在系統規則中，不是資料 |

## 3. 共通約定

### 3.1 Base URL

```
https://<host>/api/v1
```

OpenAPI 以 `servers: - url: /api/v1` 表示，各 Path 不重複寫前綴。前端 API Base URL、後端 Router Prefix 與測試案例都依此設定。

### 3.2 金鑰與身分判定

| Header | 用途 |
|---|---|
| `X-Owner-Key` | 擁有者金鑰（住戶）；登記時取得，43 個 Base64URL 字元 |
| `X-Admin-Key` | 管理金鑰（管理員）；由部署者以 CSPRNG 產生至少 32 bytes（256 bits），以 Base64URL 編碼、不含 `=`（至少 43 字元）；部署設定只保存 SHA-256 雜湊值（64 個小寫十六進位字元），不存入資料庫；以 `hmac.compare_digest()` 比較雜湊值；原文不得存入資料庫或日誌；啟動時雜湊值缺漏或格式錯誤則不啟動服務；更新透過部署設定，不提供 API |

- 金鑰只能放在上述 Header，不得放在 URL、Query Parameter 或請求 Body；只透過 HTTPS 傳輸。
- Header 的值為空字串或只有空白時，視為**沒有提供**。兩個 Header 都有非空白值才算同時附兩種金鑰。
- 同一種金鑰 Header 重複提供（例如兩個 `X-Owner-Key`，值相同或不同皆是）也回 400 `CONFLICTING_CREDENTIALS`。Header 可能在反向代理或 ASGI 層被合併成以逗號分隔的值，因此後端檢查原始 Header 清單，含逗號的金鑰值也視為重複；部署時須確認代理不會把重複的金鑰 Header 合併成無法辨識的形式。
- 錯誤回應與伺服器日誌都不得記錄金鑰明文。

每個請求依下表判定身分：

| 請求帶的金鑰 | 結果 |
|---|---|
| 沒有附任何金鑰 | 視為訪客 |
| 有效的擁有者金鑰 | 視為該住戶 |
| 有效的管理金鑰 | 視為管理員 |
| 無效的金鑰 | 401 `INVALID_KEY`；**不降級為訪客**，避免使用者誤以為自己的物品消失；各種無效原因使用相同回應 |
| 同時附兩種金鑰，或同一種金鑰 Header 重複 | 400 `CONFLICTING_CREDENTIALS` |

**各 API 允許的身分**：

| API | 訪客 | 住戶 | 管理員 |
|---|:-:|:-:|:-:|
| `POST /residents` | ✓ | 403 `ALREADY_REGISTERED` | 403 `RESIDENT_ONLY` |
| `POST /recognitions`、`POST /items`、`PATCH /items/{itemId}`、`POST /takeouts`、`GET /reminders` | 403 `KEY_REQUIRED` | ✓ | 403 `RESIDENT_ONLY` |
| `POST /clearances`、`PATCH /settings`、`GET /settings` | 403 `KEY_REQUIRED` | 403 `ADMIN_ONLY` | ✓ |
| `GET /items` | ✓（`status` 為 `taken`、`cleared` 時 403 `HISTORY_FORBIDDEN`） | ✓ | ✓ |
| `GET /items/{itemId}/photos/{kind}` | 依第 4.10 節 | 依第 4.10 節 | ✓ |

同一台裝置同時保存兩種金鑰時（管理員本人也是住戶），前端以「目前身分」切換，每個請求只附一種金鑰。

### 3.3 請求格式

| API | Content-Type | 原因 |
|---|---|---|
| `POST /recognitions`、`POST /items` | `multipart/form-data` | 需要上傳照片 |
| `POST /residents`、`PATCH /items/{itemId}`、`POST /takeouts`、`POST /clearances`、`PATCH /settings` | `application/json` | 沒有檔案 |
| `GET /items` | — | 篩選條件放在 Query Parameter |

**欄位沒帶、空字串與 `null` 的處理**：

| 情況 | 處理 |
|---|---|
| 欄位沒帶 | 必填欄位回 400 `MISSING_REQUIRED_FIELD`（例外：包裝食品的 `expires_on` 回 422 `EXPIRY_DATE_REQUIRED`，`food_type` 回 422 `INVALID_FOOD_TYPE`，讓前端在對應欄位提示）；選填欄位不處理；`PATCH` 中沒帶的欄位不變更 |
| 空字串或只有空白 | 必填文字回 422 `INVALID_TEXT`（`reason: EMPTY`）；`remark` 為空字串表示沒有備註，`PATCH` 時代表清除備註 |
| `null`（JSON） | 400 `INVALID_PARAMETER`（物品 ID 欄位為 400 `INVALID_ITEM_ID`）；MVP 所有可寫入的欄位都不接受 `null`，清除備註請送空字串 |

**請求結構錯誤（400）與業務驗證錯誤（422）的分界**：

| 情況 | HTTP | 代碼 |
|---|:-:|---|
| 要求 JSON 的 API 完全沒有 Body、JSON 無法解析，或 JSON 不是物件；multipart 不合法 | 400 | `INVALID_REQUEST` |
| 缺少必要欄位 | 400 | `MISSING_REQUIRED_FIELD`（例外同上表） |
| 欄位基本型別不符（例如文字欄位送數字、數字欄位送字串）、不允許的 `null`（物品 ID 欄位除外）；未定義的欄位、重複的參數 | 400 | `INVALID_PARAMETER` |
| 日期無法解析或不是存在的日曆日期 | 400 | `INVALID_DATE_FORMAT` |
| 物品 ID 欄位存在但無效：`itemId` 不符合 `^[1-9][0-9]*$` 或超出範圍；`item_id` 為 `null`、不是 JSON 整數、不在 1～9223372036854775807；`item_ids` 為 `null`、不是陣列或含無效的 ID | 400 | `INVALID_ITEM_ID`（物品 ID 欄位專屬，不是 `INVALID_PARAMETER`；完全缺少時為 `MISSING_REQUIRED_FIELD`） |
| 結構正確，但值違反業務規則 | 422 | 對應的業務錯誤代碼 |

- 文字欄位的型別驗證與文字規則分開：沒帶回 400 `MISSING_REQUIRED_FIELD`；送數字（例如 `"updated_by": 123`）回 400 `INVALID_PARAMETER`；送 `""` 或 `"   "` 回 422 `INVALID_TEXT`（`reason: EMPTY`）。
- 物品 ID 格式有效但系統中沒有該物品時，`PATCH /items/{itemId}`、`POST /takeouts`、照片 API 回 404，`POST /clearances` 列入略過清單。
- **Content-Type**：JSON API 必須是 `application/json`（可帶 `charset`，只接受 `utf-8`）；`POST /recognitions`、`POST /items` 必須是 `multipart/form-data` 且帶 `boundary`。缺少或不符時回 400 `INVALID_REQUEST`（不使用 415）。`GET` 類 API 不使用 Body，帶了 Body 或 Content-Type 時忽略。
- **multipart 文字欄位的編碼**（`POST /recognitions`、`POST /items`）：
  1. 文字欄位不得以檔案形式傳送（帶 `filename`），檔案欄位不得以文字值傳送；違反時回 400 `INVALID_PARAMETER`。
  2. 文字欄位一律使用 UTF-8；未提供 `charset` 時預設 UTF-8，提供時只接受 `utf-8`（不分大小寫），`utf8`、`utf-16` 等其他值回 400 `INVALID_REQUEST`。
  3. 文字欄位以嚴格 UTF-8 解碼；解碼失敗或含未配對的 surrogate 時，在欄位驗證之前回 400 `INVALID_REQUEST`，不會因欄位不同而變成 `INVALID_TEXT`、`INVALID_DATE_FORMAT` 等其他代碼。欄位名稱也必須是合法的 UTF-8。
  4. 欄位種類依 API 的定義判斷（`item_photo`、`location_photo`、`photo` 是檔案欄位）：檔案欄位不論是否帶 `filename` 都不解碼，也不驗證檔名的編碼；其他 part 不帶 `filename` 時才嚴格解碼（含未定義的欄位）。
- **JSON Body 的合法性**（所有接受 JSON Body 的 API，含巢狀物件；權限檢查仍在解析 Body 之前），依序：
  1. 開頭有 UTF-8 BOM → 400 `INVALID_REQUEST`
  2. 不是合法的 UTF-8（含 UTF-16、UTF-32）→ 400 `INVALID_REQUEST`
  3. JSON 語法錯誤，或含 `NaN`、`Infinity`、`-Infinity` → 400 `INVALID_REQUEST`
  4. 整數超過 4,300 位十進位數字（ChillTag 自行定義的上限），或浮點數不是有限值（例如 `1e999`）→ 400 `INVALID_REQUEST`
  5. 鍵或字串值含未配對的 surrogate（例如 `"\ud800"`）→ 400 `INVALID_REQUEST`
  6. 重複的鍵（含巢狀物件）→ 400 `INVALID_PARAMETER`
  7. 欄位與業務驗證

  所有 `INVALID_REQUEST` 都優先於 `INVALID_PARAMETER`，例如 `{"x": {"a": 1, "a": 2}, "b": NaN}` 回 `INVALID_REQUEST`。`1e308`、`1.5`、`9007199254740993`、4,300 位的整數、`"\ud83d\ude00"` 都正常解析，是否符合欄位限制由各欄位的驗證處理。
- `{}` 是合法的 JSON 物件，依各 API 的規則處理；與完全沒有 Body 不同，後者回 400 `INVALID_REQUEST`。
- `max_storage_days` 在結構上只要求是 JSON 數字；是否為整數、是否在 1～365 屬於業務規則，因此 `1.5` 回 422 `INVALID_MAX_STORAGE_DAYS`，`"abc"` 回 400 `INVALID_PARAMETER`；`30.0` 等同 `30`。
- 請求中的 `food_type` 結構上只要求是字串；不是 `packaged`、`cooked`、`raw` 之一時回 422 `INVALID_FOOD_TYPE`（`reason: UNSUPPORTED`）。

**未定義的欄位與重複的參數**：

| 情況 | 處理 |
|---|---|
| 明確規定忽略的欄位：伺服器計算的欄位（見下方）；`PATCH /items/{itemId}` 的 `placed_on`、`item_photo`、`location_photo`、`status`；無標示食品帶的 `label_expires_on` | 忽略 |
| 其他未定義的欄位（Body、multipart、Query） | 400 `INVALID_PARAMETER`，避免拼錯欄位名稱時請求看似成功、實際卻沒有更新 |
| 重複的 Query 參數（例如住戶送 `?status=taken&status=cleared`）、JSON 重複的鍵（巢狀物件也要檢查）、multipart 重複的文字欄位 | 400 `INVALID_PARAMETER`；訪客重複傳送歷史狀態的例外見第 4.4 節 |
| 合法但查無資料的篩選值 | 200，回傳空清單 |
| Query 字串百分比解碼後不是合法的 UTF-8（例如 `owner_label=%FF305`） | 400 `INVALID_REQUEST`；不以替換字元處理後繼續查詢 |
| multipart 重複的照片欄位 | 422 `TOO_MANY_IMAGES` |
| multipart 的檔案欄位以文字值送出，或文字欄位以檔案形式送出 | 400 `INVALID_PARAMETER` |
| multipart 的檔案為 0 byte | 422 `INVALID_IMAGE` |

**400 的內部順序**（只回報第一項）：請求無法解析（`INVALID_REQUEST`）→ 重複的參數（`INVALID_PARAMETER`）→ 未定義的欄位（`INVALID_PARAMETER`）→ 缺少必填欄位（`MISSING_REQUIRED_FIELD`）→ 各欄位的型別與格式，依 spec 2.6.2 節列出的欄位順序，Path 參數由左到右（`INVALID_PARAMETER`、`INVALID_ITEM_ID`、`INVALID_DATE_FORMAT`）→ 批次清理的清單規則（`EMPTY_ITEM_LIST` → `TOO_MANY_ITEMS` → `DUPLICATE_ITEM_ID`）。這與解析器實際的處理順序一致；未定義的欄位排在缺少必填之前，是因為拼錯欄位名稱時（例如 `itme_id`），回報未定義的欄位比回報缺少 `item_id` 更能指出問題。格式檢查不看食品類型，例如熟食類帶了格式錯誤的 `expires_on`，回 400 `INVALID_DATE_FORMAT`。

**伺服器計算的欄位不得由前端決定**：`expiry_source`、`remind_from`、`management_expired_on`、`freshness`、`management_status`、`days_left`、`status`、`owner_label`、`taken_at`、`cleared_at`、`cleared_by` 若出現在 `POST /items` 或 `PATCH /items/{itemId}` 的請求中一律忽略。物品主人由 `X-Owner-Key` 判定，不由請求欄位指定。

**文字欄位**一律由後端驗證：NFC 正規化（不執行 NFKC）→ 去除前後的 Unicode 空白字元（含 Tab、換行、全形空白）→ 只有標籤再把連續的半形空格合併為一個 → 以 Unicode 字元數檢查長度 → 字元白名單。

| 欄位 | 允許的字元 | 長度 |
|---|---|:-:|
| `label` | 中文字、半形英文字母、半形數字、空格、`-` | 2～20 |
| `name` | 中文字、半形英文字母、半形數字、空格、`- _ . ( ) % & ' 、，` | 1～30 |
| `remark` | 同 `name` | 0～30 |
| `cleared_by`、`updated_by` | 同 `name` | 1～20 |

不接受 emoji、顏文字、控制字元與全形英數；中間的 Tab、全形空白也不接受。「中文字」指 NFC 後 Unicode Script 為 Han 的字元（含擴充區），注音與日文假名不接受（spec 4.9 節）。

**日期**一律為 `YYYY-MM-DD` 且必須是存在的日曆日期，否則 400 `INVALID_DATE_FORMAT`；「今天」以 Asia/Taipei 計算。時間戳記使用 ISO 8601；回應中的所有時間欄位（`taken_at`、`cleared_at`、`updated_at`、`retry_at`）一律含 `+08:00`，例如 `2026-11-28T10:00:00+08:00`，不輸出 `Z`。

### 3.4 成功回應

| API | HTTP | 回應 Body |
|---|:-:|---|
| `POST /residents` | 201 | `{ id, label, owner_key }` |
| `POST /recognitions` | 200 | 辨識草稿 `RecognitionDraft` |
| `POST /items` | 201 | `Item`（不附 `Location` 標頭） |
| `GET /items` | 200 | `{ max_storage_days, items: [Item] }` |
| `PATCH /items/{itemId}` | 200 | `Item` |
| `POST /takeouts` | 200 | `Item`（`status: taken`） |
| `GET /reminders` | 200 | `{ items: [Item] }` |
| `POST /clearances` | 200 | `{ succeeded: [id], skipped: [SkippedItem] }` |
| `PATCH /settings` | 200 | `FridgeSetting` |
| `GET /settings` | 200 | `FridgeSetting` |
| `GET /items/{itemId}/photos/{kind}` | 200 | 圖片二進位（`image/jpeg` 或 `image/png`） |

`POST /takeouts` 與 `POST /clearances` 是處理請求：結果記錄在物品本身（`taken_at`、`cleared_at`、`cleared_by`），沒有另外建立可查詢的取走或清理資源，因此回 200 而不是 201。

**不分頁**：一套系統只管一台冰箱，冰箱中的物品數量受實體容量限制；已取走、已清理的物品只有主人與管理員能以狀態篩選查詢。日後支援多台冰箱或歷史紀錄變多時再加入分頁。

### 3.5 物品物件（`Item`）

看板、提醒清單、新增、修正、取走的回應都使用**同一個** `Item` 結構，避免欄位名稱或型別在不同 API 之間不一致。

| 欄位 | 型別 | 類別 | 說明 |
|---|---|---|---|
| `id` | integer | 一定回傳 | 物品 ID |
| `name` | string | 一定回傳 | 名稱 |
| `food_type` | enum | 一定回傳 | `packaged` 包裝食品、`cooked` 熟食類、`raw` 生鮮類 |
| `owner_label` | string | 一定回傳 | 主人的標籤，例如 `305-小林` |
| `placed_on` | date | 一定回傳 | 放入日 |
| `expires_on` | date | 一定回傳 | 到期日 |
| `expiry_source` | enum | 一定回傳 | `label` 包裝標示、`manual` 手動填寫、`type_default` 類型預設 |
| `management_expired_on` | date | 一定回傳 | 管理清理期限；新增時以放入日加上**當時**的最長存放天數算好並儲存，之後不變。前端不可用目前的 `max_storage_days` 自行重算 |
| `status` | enum | 一定回傳 | `in_fridge` 冰箱中、`taken` 已取走、`cleared` 已清理 |
| `freshness` | enum \| null | 一定出現，可為 `null` | `fresh`、`expiring`、`expired`；不在冰箱中為 `null` |
| `management_status` | enum \| null | 一定出現，可為 `null` | `approaching`（期限前 3 天起）、`reached`（期限當天起）；未接近期限或不在冰箱中為 `null` |
| `days_left` | integer \| null | 一定出現，可為 `null` | 到期日 − 今天；到期日當天為 0、已過期為負數；不在冰箱中為 `null` |
| `item_photo` | string | 可省略 | 物品照片的 API 路徑 |
| `location_photo` | string | 可省略 | 位置照片的 API 路徑 |
| `remark` | string | 可省略 | 備註 |
| `taken_at` | datetime | 可省略 | 取走時間 |
| `cleared_at` | datetime | 可省略 | 清理時間 |
| `cleared_by` | string | 可省略 | 清理者名稱 |

**省略與 `null` 的分工**：沒有這項資料、或查看者沒有權限時**省略**欄位；欄位存在但不適用時給 **`null`**。例如 `freshness: null` 代表物品已不在冰箱中，而不是沒有權限查看。

**不回傳的內部欄位**：`owner_id`（以 `owner_label` 表示）、`remind_from`（只用於計算新鮮度與提醒）、`created_at`、`updated_at`（只用於排序與紀錄）、照片的儲存位置（以照片 API 路徑表示）。

**依查看者決定受限欄位**：位置照片、備註、取走與清理紀錄只給物品主人與管理員。後端以同一個序列化函式、依查看者產生 `Item`，不能只在前端隱藏：

| API | 查看者 | 受限欄位 |
|---|---|---|
| `GET /items` | 訪客 | 全部省略 |
| `GET /items` | 住戶 | 只有自己的物品回傳 |
| `GET /items` | 管理員 | 全部回傳 |
| `GET /reminders` | 主人 | 回傳（清單只含自己的物品） |
| `POST /items`、`PATCH /items/{itemId}`、`POST /takeouts` | 主人 | 回傳（這些操作只能由主人執行） |

**照片欄位**是含 `/api/v1` 前綴的照片 API 完整路徑，前端可直接用來讀取，不是二進位資料，也不是公開的儲存網址：

```json
{
  "id": 123,
  "item_photo": "/api/v1/items/123/photos/item",
  "location_photo": "/api/v1/items/123/photos/location"
}
```

照片欄位只在「照片存在，而且查看者有權限讀取」時出現；沒有權限、沒有上傳或已被刪除（取走或清理滿 30 天）時省略。

**範例：主人查看冰箱中的鮮奶**（今天 2026-11-11）

```json
{
  "id": 123,
  "name": "鮮奶",
  "food_type": "packaged",
  "owner_label": "305-小林",
  "placed_on": "2026-11-07",
  "expires_on": "2026-11-14",
  "expiry_source": "label",
  "management_expired_on": "2026-12-07",
  "status": "in_fridge",
  "freshness": "expiring",
  "management_status": null,
  "days_left": 3,
  "item_photo": "/api/v1/items/123/photos/item",
  "location_photo": "/api/v1/items/123/photos/location",
  "remark": "左邊那瓶"
}
```

同一筆物品由訪客查看時，沒有 `location_photo` 與 `remark`。

**範例：已取走的物品**（主人查看）

```json
{
  "id": 123,
  "name": "鮮奶",
  "food_type": "packaged",
  "owner_label": "305-小林",
  "placed_on": "2026-11-07",
  "expires_on": "2026-11-14",
  "expiry_source": "label",
  "management_expired_on": "2026-12-07",
  "status": "taken",
  "freshness": null,
  "management_status": null,
  "days_left": null,
  "item_photo": "/api/v1/items/123/photos/item",
  "remark": "左邊那瓶",
  "taken_at": "2026-11-13T08:30:00+08:00"
}
```

### 3.6 錯誤回應格式

一般錯誤：

```json
{
  "error": {
    "code": "LABEL_TAKEN",
    "message": "此標籤已被使用。如果是你的標籤，請改用「輸入既有金鑰」；否則請更換標籤。"
  }
}
```

422 一律附 `details` 陣列，前端只需要一套處理邏輯。只有一項錯誤時，頂層的 `code`、`field`、`reason` 與 `details` 唯一的一筆相同；有多項錯誤時，頂層 `code` 為 `VALIDATION_FAILED`：

```json
{
  "error": {
    "code": "VALIDATION_FAILED",
    "message": "部分欄位資料不符合規定。",
    "details": [
      { "field": "name", "code": "INVALID_TEXT", "reason": "INVALID_CHARACTERS", "message": "名稱不可包含表情符號。" },
      { "field": "expires_on", "code": "EXPIRY_DATE_REQUIRED", "message": "包裝食品必須填寫到期日。" }
    ]
  }
}
```

429 另附 `retry_at`（可再次辨識的時間）：

```json
{
  "error": {
    "code": "USER_DAILY_LIMIT",
    "message": "已達個人每日辨識次數上限。",
    "retry_at": "2026-11-27T00:00:00+08:00"
  }
}
```

| 欄位 | 說明 |
|---|---|
| `code` | 前端判斷依據，不可隨意變更 |
| `message` | 給使用者看的文字，可以調整 |
| `field` | 錯誤欄位（422） |
| `reason` | 同一代碼的細分原因，可省略 |
| `details` | 欄位錯誤明細（422 一律附） |
| `retry_at` | 可再次辨識的時間（429） |

413 由反向代理或框架回應，上限為 `POST /recognitions` 6,291,456 bytes（6 MiB）、`POST /items` 11,534,336 bytes（11 MiB），含等於上限，計算包含 multipart boundary、各欄位標頭與文字欄位；Body 可能不是 JSON，前端無法解析時依 HTTP 狀態碼顯示通用訊息。

### 3.7 錯誤代碼表

| HTTP | 代碼 | 觸發條件 |
|:-:|---|---|
| 400 | `INVALID_REQUEST` | 沒有 Body、不是合法的 JSON 或 multipart、JSON 不是物件；Content-Type 缺少或不符；Query 字串不是合法的 UTF-8；multipart 文字欄位或欄位名稱不是 UTF-8、宣告 `utf-8` 以外的 `charset`；JSON 有 UTF-8 BOM 或不是 UTF-8、含 `NaN`／`Infinity` 等非標準常數、整數超過 4,300 位、非有限數值（如 `1e999`）、未配對的 surrogate |
| 400 | `MISSING_REQUIRED_FIELD` | 缺少必要欄位（例外見第 3.3 節） |
| 400 | `INVALID_PARAMETER` | 參數不正確：看板篩選值為空或不合法、照片 `kind` 不合法、欄位基本型別不符或為 `null`（物品 ID 欄位除外）、未定義的欄位、重複的參數 |
| 400 | `INVALID_DATE_FORMAT` | 日期不是 `YYYY-MM-DD`，或不是存在的日曆日期 |
| 400 | `INVALID_ITEM_ID` | 物品 ID 欄位專屬：`itemId`、`item_id`、`item_ids` 存在但無效，含 `null`（見第 3.3 節） |
| 400 | `EMPTY_ITEM_LIST` | 批次清理沒有物品 |
| 400 | `TOO_MANY_ITEMS` | 批次清理超過 50 個物品 |
| 400 | `DUPLICATE_ITEM_ID` | 批次清理包含重複的物品 |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附擁有者金鑰與管理金鑰，或同一種金鑰 Header 重複 |
| 401 | `INVALID_KEY` | 金鑰無效 |
| 403 | `KEY_REQUIRED` | 未附金鑰，呼叫需要住戶或管理員身分的操作 |
| 403 | `ALREADY_REGISTERED` | 帶有效擁有者金鑰登記標籤 |
| 403 | `RESIDENT_ONLY` | 帶管理金鑰呼叫住戶專用操作（含登記標籤） |
| 403 | `ADMIN_ONLY` | 帶擁有者金鑰呼叫管理員專用操作 |
| 403 | `NOT_ITEM_OWNER` | 住戶操作其他住戶的物品 |
| 403 | `HISTORY_FORBIDDEN` | 訪客以狀態 `taken`、`cleared` 篩選看板（`status` 重複時任一個值符合即是） |
| 403 | `PHOTO_FORBIDDEN` | 沒有讀取該照片的權限（不透露照片是否存在） |
| 404 | `ITEM_NOT_FOUND` | 指定的物品不存在 |
| 404 | `PHOTO_NOT_FOUND` | 照片沒有上傳或已被刪除 |
| 404 | `RESOURCE_NOT_FOUND` | 未定義的 API 路徑（路由層級；含結尾多了 `/` 的路徑） |
| 405 | `METHOD_NOT_ALLOWED` | 路徑存在但不支援該 Method（含 `HEAD`、`OPTIONS`）；附 `Allow` 標頭 |
| 409 | `LABEL_TAKEN` | 標籤經正規化比對後與既有標籤重複 |
| 409 | `ITEM_NOT_IN_FRIDGE` | 修正或標記取走狀態不是 `in_fridge` 的物品 |
| 413 | `REQUEST_TOO_LARGE` | 整體請求超過該 API 的容量上限 |
| 422 | `VALIDATION_FAILED` | 多項欄位驗證失敗（頂層代碼） |
| 422 | `INVALID_TEXT` | 文字欄位不合規定；`reason`：`EMPTY`、`TOO_SHORT`、`TOO_LONG`、`INVALID_CHARACTERS` |
| 422 | `INVALID_PLACED_ON` | `reason`：`IN_FUTURE`（晚於今天）、`TOO_EARLY`（早於今天往前 7 天） |
| 422 | `INVALID_FOOD_TYPE` | `reason`：`MISSING`（新增時未提供）、`UNSUPPORTED`（不是 `packaged`、`cooked`、`raw` 之一；新增與修正都適用） |
| 422 | `FOOD_TYPE_NOT_MODIFIABLE` | 修正時帶入與目前不同、但合法的食品類型 |
| 422 | `EXPIRY_DATE_REQUIRED` | 包裝食品未填到期日 |
| 422 | `EXPIRY_DATE_NOT_ALLOWED` | 無標示食品帶入或修正到期日 |
| 422 | `EXPIRY_BEFORE_PLACED_DATE` | 到期日早於放入日 |
| 422 | `EXPIRED_ITEM_EXTENSION_NOT_ALLOWED` | 已過期的包裝食品把到期日延後 |
| 422 | `INVALID_EXPIRY_DATE` | 包裝食品到期日晚於今天加 3 年 |
| 422 | `INVALID_MAX_STORAGE_DAYS` | 最長存放天數不是 1～365 的整數 |
| 422 | `INVALID_IMAGE` | 照片不是 JPEG 或 PNG（依實際內容判斷）、0 byte、無法解碼，或尺寸超過長邊 16,384 px、總像素 50,000,000 |
| 422 | `IMAGE_TOO_LARGE` | 上傳的單張照片超過 5,242,880 bytes（5 MiB） |
| 422 | `TOO_MANY_IMAGES` | 同一種照片超過一張 |
| 429 | `USER_DAILY_LIMIT` | 個人每日辨識上限（30 次） |
| 429 | `GLOBAL_DAILY_LIMIT` | 全系統每日辨識上限（預設 500 次） |
| 429 | `USER_MINUTE_LIMIT` | 個人任意 60 秒內辨識上限（5 次） |
| 500 | `INTERNAL_SERVER_ERROR` | 未預期的伺服器錯誤；不回傳資料庫錯誤或堆疊資訊 |

同一文字欄位違反多項規則時，依 `EMPTY` → `TOO_SHORT` → `TOO_LONG` → `INVALID_CHARACTERS` 的順序只回報第一項。

**辨識服務失敗不是錯誤**：`POST /recognitions` 呼叫辨識服務失敗或逾時（15 秒）時仍回 200，以 `recognition_failed: true` 表示，不回 502 或 504。

### 3.8 判斷順序

多種錯誤同時發生時，依下列順序檢查，回報第一個不通過的步驟（第 8 步可一次回報多項）：

| 順序 | 檢查 | HTTP | 代碼 |
|:-:|---|:-:|---|
| 1 | 是否同時附兩種金鑰，或同一種金鑰 Header 重複 | 400 | `CONFLICTING_CREDENTIALS` |
| 2 | 已附的金鑰是否有效 | 401 | `INVALID_KEY` |
| 3 | 身分與操作權限 | 403 | `KEY_REQUIRED`、`ALREADY_REGISTERED`、`RESIDENT_ONLY`、`ADMIN_ONLY`、`HISTORY_FORBIDDEN` |
| 4 | 請求結構、必要欄位、日期解析、ID 格式 | 400 | 發現錯誤即停止 |
| 5 | 指定物品是否存在 | 404 | `ITEM_NOT_FOUND` |
| 6 | 是否為物品主人 | 403 | `NOT_ITEM_OWNER` |
| 7 | 物品是否在冰箱中 | 409 | `ITEM_NOT_IN_FRIDGE` |
| 8 | 業務規則與欄位驗證 | 422 | 可一次回報多項 |
| 9 | 唯一性 | 409 | `LABEL_TAKEN` |
| 10 | 辨識次數限制 | 429 | 個人每日 → 全系統每日 → 個人每分鐘 |

- 第 3 步不依賴物品或資料是否存在：管理金鑰呼叫住戶專用 API 直接回 `RESIDENT_ONLY`，不查物品。
- 第 5～7 步只適用於 `PATCH /items/{itemId}` 與 `POST /takeouts`。例如修正已取走的物品時，即使名稱也不合法，仍先回 409。
- 第 9 步目前只有 `POST /residents`：標籤含不允許的字元先回 422 `INVALID_TEXT`，格式合法但已被使用才回 409 `LABEL_TAKEN`。
- `POST /clearances` 不檢查物品主人；個別物品的問題列入略過清單，不中斷請求（第 4.8 節）。
- `GET /items/{itemId}/photos/{kind}` 有自己的判斷順序（第 4.10 節）。
- 路由層級的錯誤（404 `RESOURCE_NOT_FOUND`、405 `METHOD_NOT_ALLOWED`）在第 1 步之前判斷；路徑結尾多了 `/` 不自動轉址，回 404。路徑符合但參數不合法（例如 `/items/abc`）依第 4 步回 400。MVP 前端與 API 同源部署，不支援跨來源存取及 CORS；應用程式路由不提供 `HEAD`、`OPTIONS`（回 405），反向代理或部署平台自行處理的請求不在規格範圍內。

---

## 4. 各 API 說明

### 4.1 登記標籤 `POST /residents`

訪客登記一個標籤，取得擁有者金鑰。（FR-01；BR-01、BR-02、BR-18、BR-19、BR-31、BR-39；[`登記標籤.feature`](../spec/features/登記標籤.feature)）

**請求**

```json
{ "label": "305-小林" }
```

**回應 201**

```json
{
  "id": 7,
  "label": "305-小林",
  "owner_key": "Jq3x8Kd0vR2mT9wY4bN6cF1hL5pS7uA0eG2iK4oM6qU"
}
```

- `owner_key` 由伺服器以密碼學安全亂數產生 32 bytes，Base64URL 編碼、不含 `=`，共 43 字元；**只在這個回應出現一次**，資料庫只保存 SHA-256 雜湊值。
- `label` 保留使用者輸入的英文大小寫；唯一性比對則以 NFC 正規化、去除前後空白、英文轉小寫後的值進行，資料庫也對該值設唯一性約束。兩個同時登記相同標籤的請求只有一個成功，另一個回 409。

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `INVALID_REQUEST`、`MISSING_REQUIRED_FIELD`、`INVALID_PARAMETER` | Body 不是 JSON 物件、沒有 `label`、`label` 不是字串或為 `null`、有未定義的欄位 |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 401 | `INVALID_KEY` | 附了無效的金鑰 |
| 403 | `ALREADY_REGISTERED` | 附了有效的擁有者金鑰 |
| 403 | `RESIDENT_ONLY` | 附了管理金鑰 |
| 409 | `LABEL_TAKEN` | 標籤已被使用（例如已有 `305-Amy` 時登記 `305-amy`） |
| 422 | `INVALID_TEXT` | 長度不是 2～20 字，或含不允許的字元 |

**前端處理**：收到 401 時清除本機的舊金鑰，自動以不帶金鑰的請求重試一次；收到 409 `LABEL_TAKEN` 時保留輸入，提示「這個標籤已被登記，如果是你的，請改用『輸入既有金鑰』」並提供入口。

### 4.2 辨識包裝照片 `POST /recognitions`（亮點）

住戶上傳一張包裝照片，系統以多模態 LLM 讀取名稱與到期日，回傳草稿。**不建立物品、不保存照片**。（FR-02；BR-06、BR-07、BR-09、BR-21、BR-33、BR-34、BR-38；[`辨識包裝照片.feature`](../spec/features/辨識包裝照片.feature)）不建立物品、不保存照片的設計理由與演變（v0.3 的照片參照在 v0.4 取消），見 [`05-ai-collaboration.md`](05-ai-collaboration.md) 第 4 節。

**請求**：`multipart/form-data`

| 欄位 | 必填 | 說明 |
|---|:-:|---|
| `photo` | ✓ | JPEG 或 PNG，不超過 5 MiB，限一張；尺寸上限與處理方式見下方「照片處理」 |

**回應 200**：辨識草稿 `RecognitionDraft`

```json
{
  "suggested_name": "鮮奶",
  "label_expires_on": "2026-11-14",
  "date_detected": true,
  "recognition_failed": false
}
```

| 欄位 | 型別 | 說明 |
|---|---|---|
| `suggested_name` | string \| null | 建議名稱；讀不到時為 `null` |
| `label_expires_on` | date \| null | 包裝標示到期日；只在照片上讀得到日期時才有值 |
| `date_detected` | boolean | 是否讀到日期；`false` 時前端提示使用者自己輸入 |
| `recognition_failed` | boolean | 辨識服務失敗或逾時（15 秒）為 `true`，此時 `suggested_name` 與 `label_expires_on` 為 `null` |

辨識失敗的回應：

```json
{
  "suggested_name": null,
  "label_expires_on": null,
  "date_detected": false,
  "recognition_failed": true
}
```

**處理流程**

1. 檢查金鑰與身分（第 3.8 節第 1～3 步）。
2. 檢查必要欄位與請求格式。
3. 驗證照片數量、格式（依實際內容與 MIME Type，不只看副檔名）、大小與尺寸，依方向轉正後移除中繼資料並重新編碼；不符合回 422，**不計次**。
4. 以**原子操作**檢查個人每日、全系統每日、個人每分鐘上限，都未達上限才將計數加一；任一項已達上限回 429，不計次。
5. 呼叫辨識服務；之後辨識失敗或逾時**仍算一次**，避免以重複失敗的請求繞過額度。

| 上限 | 次數 | 重置 | 429 代碼 | `retry_at` |
|---|:-:|---|---|---|
| 個人每日 | 30 | 每天台灣時間 00:00 | `USER_DAILY_LIMIT` | 隔日 00:00（+08:00） |
| 全系統每日 | 500（部署設定，可用環境變數調整） | 每天台灣時間 00:00 | `GLOBAL_DAILY_LIMIT` | 隔日 00:00（+08:00） |
| 個人每分鐘 | 5 | 滑動視窗（現在 − 60 秒, 現在］ | `USER_MINUTE_LIMIT` | 視窗內最早一筆的時間 ＋ 60 秒；另附 `Retry-After` 標頭（秒） |

同時達到多種上限時，依「個人每日 → 全系統每日 → 個人每分鐘」回報第一個，先回報較晚才能再試的原因。

**辨識結果的驗證**：辨識服務的回傳值不直接放進回應。`suggested_name` 依名稱欄位規則正規化與驗證，不合規（含 emoji、超過 30 字）設為 `null`，不截斷；`label_expires_on` 必須是有效的日曆日期，否則設為 `null` 且 `date_detected` 為 `false`；早於今天的日期照常回傳。`date_detected` 為 `true` 若且唯若 `label_expires_on` 有值。

**照片處理**（物品照片、位置照片、辨識用照片相同；spec 4.13 節）：

1. 數量：每種限一張（`TOO_MANY_IMAGES`）。
2. 格式與內容：不可為 0 byte，實際內容必須是 JPEG 或 PNG（`INVALID_IMAGE`）。
3. 原始大小：不超過 5,242,880 bytes（`IMAGE_TOO_LARGE`）。
4. 尺寸：先讀標頭，長邊不超過 16,384 px、總像素不超過 50,000,000，才完整解碼，解碼後再以實際像素確認；超過任一項或無法解碼回 `INVALID_IMAGE`。後端自行解碼判斷，不信任外部提供的尺寸；方向資訊只會交換寬高，不影響結果。
5. 依 EXIF 方向轉正，再以原格式重新編碼，移除所有中繼資料（GPS、拍攝時間、裝置資訊、內嵌縮圖等）；多影格影像（APNG、MPO）只保留第一個影格。
6. 重新驗證輸出；若超過 5 MiB，由伺服器降低品質或縮小尺寸直到符合，不回 422。

前端上傳前把長邊縮到約 2,048 px 並轉為 JPEG 是減少傳輸量的**建議行為，不是 API 的驗證條件**；其他客戶端直接呼叫 API 時，伺服器同樣執行上述步驟。

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `INVALID_REQUEST`、`MISSING_REQUIRED_FIELD` | 不是 multipart、文字欄位不是合法的 UTF-8；沒有 `photo` |
| 400 | `INVALID_PARAMETER` | 有未定義的欄位、`photo` 以文字值送出 |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 401 | `INVALID_KEY` | 金鑰無效 |
| 403 | `KEY_REQUIRED`、`RESIDENT_ONLY` | 沒有金鑰、使用管理金鑰 |
| 413 | `REQUEST_TOO_LARGE` | 整體請求超過 6,291,456 bytes（6 MiB） |
| 422 | `TOO_MANY_IMAGES`、`INVALID_IMAGE`、`IMAGE_TOO_LARGE` | 照片數量、格式與內容（含尺寸、無法解碼、0 byte）、大小不符 |
| 429 | `USER_DAILY_LIMIT`、`GLOBAL_DAILY_LIMIT`、`USER_MINUTE_LIMIT` | 超過辨識次數上限 |

**前端處理**：收到 429 時顯示原因 → 保留已選的照片 → 切換到手動輸入名稱與到期日 → 顯示 `retry_at`。手動輸入直接呼叫 `POST /items`，不再呼叫辨識 API。要沿用這張照片當物品照片時，前端在新增物品時重新上傳同一份檔案，並附上草稿的 `label_expires_on`。

### 4.3 新增物品 `POST /items`

住戶新增包裝食品或無標示食品，系統決定到期日、到期日來源、開始提醒日與管理清理期限。（FR-03、FR-04、FR-05；BR-08～BR-12、BR-19、BR-22、BR-35；[`新增包裝食品.feature`](../spec/features/新增包裝食品.feature)、[`新增無標示食品.feature`](../spec/features/新增無標示食品.feature)）

**請求**：`multipart/form-data`

| 欄位 | `packaged` | `cooked`、`raw` | 說明 |
|---|:-:|:-:|---|
| `name` | 必填 | 必填 | 1～30 字 |
| `food_type` | 必填 | 必填 | 字串，合法值為 `packaged`、`cooked`、`raw`；新增後不能修改 |
| `placed_on` | 選填 | 選填 | 沒帶時為今天；不可晚於今天，也不可早於今天往前 7 天 |
| `expires_on` | 必填 | **不可帶** | 包裝上的到期日；可早於今天，但不可早於放入日，也不可晚於今天加 3 年 |
| `label_expires_on` | 選填 | 忽略 | 辨識草稿上的包裝標示到期日，只用於判斷到期日來源；無標示食品帶了也忽略（格式仍需正確） |
| `remark` | 選填 | 選填 | 0～30 字 |
| `item_photo` | 必填 | 必填 | 物品照片，JPEG 或 PNG，不超過 5 MiB；尺寸上限與處理方式見第 4.2 節「照片處理」 |
| `location_photo` | 選填 | 選填 | 位置照片，限制同上 |

```
name=鮮奶
food_type=packaged
placed_on=2026-11-07
expires_on=2026-11-14
label_expires_on=2026-11-14
remark=左邊那瓶
item_photo=<binary>
location_photo=<binary>
```

**系統決定的值**

| 值 | `packaged` | `cooked` | `raw` |
|---|---|---|---|
| `expires_on` | 使用者送出的日期 | 放入日 ＋ 3 天 | 放入日 ＋ 2 天 |
| `expiry_source` | `label_expires_on` 與 `expires_on` 相同 → `label`；不同或沒帶 → `manual` | `type_default` | `type_default` |
| 開始提醒日（內部） | max（到期日 − 3 天, 放入日） | max（到期日 − 1 天, 放入日） | max（到期日 − 1 天, 放入日） |
| `management_expired_on` | 放入日 ＋ 目前的最長存放天數 | 同左 | 同左 |

天數是**模擬資料**，只是設計示範，不是食品安全建議。

**422 的判斷順序**：所有項目都檢查並一次回報，同一欄位只回報第一個錯誤。

1. `name`、`remark` → `INVALID_TEXT`
2. `placed_on` → `INVALID_PLACED_ON`
3. 照片 → `TOO_MANY_IMAGES` → `INVALID_IMAGE` → `IMAGE_TOO_LARGE`（與辨識 API 相同：數量 → 格式與內容 → 大小）
4. `food_type` → 沒帶為 `INVALID_FOOD_TYPE`（`MISSING`），不合法為 `INVALID_FOOD_TYPE`（`UNSUPPORTED`）；**食品類型不合法時不檢查第 5 步**，因為無法判斷適用哪一套到期日規則
5. 到期日：
   - `packaged`：沒帶 → `EXPIRY_DATE_REQUIRED`；早於放入日 → `EXPIRY_BEFORE_PLACED_DATE`（放入日本身不合法時不比較）；晚於今天加 3 年 → `INVALID_EXPIRY_DATE`
   - `cooked`、`raw`：帶了 `expires_on` → `EXPIRY_DATE_NOT_ALLOWED`

**回應 201**：新建立的 `Item`（主人視角，見第 3.5 節範例），`status` 為 `in_fridge`。

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `INVALID_REQUEST`、`MISSING_REQUIRED_FIELD` | 不是 multipart、文字欄位或欄位名稱不是合法的 UTF-8（例如 `name` 含 `0xFF`，不會變成 `INVALID_TEXT`）；沒有 `name` 或 `item_photo` |
| 400 | `INVALID_PARAMETER` | 有未定義的欄位（伺服器計算的欄位除外）、重複的文字欄位、照片欄位以文字值送出、文字欄位以檔案形式送出 |
| 400 | `INVALID_DATE_FORMAT` | `placed_on`、`expires_on`、`label_expires_on` 格式錯誤或不是存在的日期 |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 401 | `INVALID_KEY` | 金鑰無效 |
| 403 | `KEY_REQUIRED`、`RESIDENT_ONLY` | 沒有金鑰、使用管理金鑰 |
| 413 | `REQUEST_TOO_LARGE` | 整體請求超過 11,534,336 bytes（11 MiB；兩張照片各 5 MiB，另含 multipart 額外內容） |
| 422 | `INVALID_TEXT` | `name`、`remark` 不合規定 |
| 422 | `INVALID_FOOD_TYPE` | 沒帶（`MISSING`）或不是 `packaged`、`cooked`、`raw` 之一（`UNSUPPORTED`） |
| 422 | `INVALID_PLACED_ON` | 晚於今天（`IN_FUTURE`）或早於 7 天前（`TOO_EARLY`） |
| 422 | `EXPIRY_DATE_REQUIRED` | 包裝食品沒帶 `expires_on` |
| 422 | `EXPIRY_DATE_NOT_ALLOWED` | 無標示食品帶了 `expires_on` |
| 422 | `EXPIRY_BEFORE_PLACED_DATE` | 到期日早於放入日 |
| 422 | `INVALID_EXPIRY_DATE` | 到期日晚於今天加 3 年（以日曆計算，例如 2028-02-29 加 3 年為 2031-02-28） |
| 422 | `TOO_MANY_IMAGES`、`INVALID_IMAGE`、`IMAGE_TOO_LARGE` | 照片數量、格式與內容（含尺寸、無法解碼、0 byte）、大小不符 |
| 422 | `VALIDATION_FAILED` | 同時有多項 422 錯誤，明細見 `details` |

**已知限制**：照片與 `label_expires_on` 都由前端重新提交，系統無法驗證照片與辨識用的相同，也無法驗證日期確實來自辨識結果。`expiry_source` 只用於顯示，不影響提醒、新鮮度與清理，MVP 接受此限制。

### 4.4 冰箱看板 `GET /items`

任何人都可以查詢冰箱中的物品；回傳欄位與可查詢的狀態依身分而不同。（FR-07；BR-16、BR-23～BR-27；[`查詢冰箱看板.feature`](../spec/features/查詢冰箱看板.feature)）

**Query Parameter**（都可選，同時使用時取交集）

| 參數 | 合法值 | 說明 |
|---|---|---|
| `freshness` | `fresh`、`expiring`、`expired` | 依新鮮度篩選 |
| `owner_label` | 字串 | 主人標籤**開頭相符**、不分英文大小寫；依標籤規則正規化（NFC、去除前後空白、合併連續的半形空格）。例如 `305` 找出該房所有人的物品；開頭比對也會找到 `3050-…`，只要找 305 房時輸入 `305-` |
| `status` | `in_fridge`、`taken`、`cleared` | 沒帶時只回傳 `in_fridge`；`taken`、`cleared` 只限住戶（自動限定為自己的物品）與管理員 |
| `clearable` | `true`、`false` | `true`：已過期或已達管理清理期限；`false`：冰箱中不可清理的物品；與 `status=taken` 或 `cleared` 同時使用時回傳空清單 |

- **沒帶**的參數不限制結果；帶了**空值**或不合法的值回 400 `INVALID_PARAMETER`，兩者要明確區分。
- `freshness`、`status` 只接受列出的小寫值；`clearable` 只接受 `true`、`false`，不接受 `True`、`yes`、`1`。
- `owner_label` 經正規化後為空才回 400；其他字串照常比對，查不到時回空清單，不套用標籤的字元白名單。
- `freshness`、`clearable` 只適用於冰箱中的物品，與 `status=taken` 或 `cleared` 同時使用時回空清單。
- 未定義的 Query 參數或重複的參數回 400 `INVALID_PARAMETER`；這條規則只適用於 Query，不適用於 Path 參數與 HTTP Header。
- 訪客以 `status=taken` 或 `cleared` 篩選時回 403 `HISTORY_FORBIDDEN`，**不回傳空清單**，避免誤以為沒有紀錄；權限檢查先於篩選，同時帶其他條件也一樣。
- 權限檢查也先於重複參數檢查：訪客只要任一個 `status` 值為 `taken` 或 `cleared`，就先回 403；通過權限檢查後才檢查重複與其他格式。

| 身分 | Query | 結果 |
|---|---|---|
| 訪客 | `status=taken`、`status=cleared` | 403 `HISTORY_FORBIDDEN` |
| 訪客 | `status=taken&status=cleared`、`status=in_fridge&status=taken` | 403 `HISTORY_FORBIDDEN` |
| 訪客 | `status=in_fridge&status=in_fridge` | 400 `INVALID_PARAMETER` |
| 住戶、管理員 | `status=taken&status=cleared`、`status=in_fridge&status=in_fridge` | 400 `INVALID_PARAMETER` |

Query 字串本身無法解析（例如編碼無法辨識）時取不到有效的 `status` 值，仍回 400 `INVALID_REQUEST`。

**排序**

| 結果 | 排序 |
|---|---|
| 冰箱中的物品 | 剩餘天數由少到多 → 放入日由早到晚 → 建立時間由早到晚 |
| 已取走的物品 | 取走時間由新到舊 |
| 已清理的物品 | 清理時間由新到舊 |

**請求範例**：舍監在 2026-11-28 找出可清理的物品

```
GET /api/v1/items?clearable=true
X-Admin-Key: <管理金鑰>
```

**回應 200**

```json
{
  "max_storage_days": 30,
  "items": [
    {
      "id": 101,
      "name": "蛋糕",
      "food_type": "packaged",
      "owner_label": "208-阿哲",
      "placed_on": "2026-11-20",
      "expires_on": "2026-11-25",
      "expiry_source": "label",
      "management_expired_on": "2026-12-20",
      "status": "in_fridge",
      "freshness": "expired",
      "management_status": null,
      "days_left": -3,
      "item_photo": "/api/v1/items/101/photos/item"
    }
  ]
}
```

`max_storage_days` 是目前的最長存放天數，回傳給所有人；它只影響之後新增的物品，既有物品以各自的 `management_expired_on` 為準。

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `INVALID_PARAMETER` | 篩選值為空或不是合法值、未定義的參數、重複的參數 |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 401 | `INVALID_KEY` | 金鑰無效（不降級為訪客） |
| 403 | `HISTORY_FORBIDDEN` | 訪客以 `status=taken` 或 `cleared` 篩選（重複傳送時任一個值符合即是） |

### 4.5 修正物品 `PATCH /items/{itemId}`

住戶修正自己冰箱中物品的名稱、備註、包裝食品的到期日。（FR-09；BR-04、BR-11、BR-13、BR-14、BR-19、BR-30；[`修正物品.feature`](../spec/features/修正物品.feature)）

**請求**：`application/json`，只送要修改的欄位；所有欄位皆為選填，未提供的欄位維持原值

```json
{ "expires_on": "2026-11-20", "remark": "" }
```

Body 為空物件 `{}` 時不修改任何資料（最後修改時間也不更新），回 200 與該物品目前的完整資料；完全沒有 Body 則回 400 `INVALID_REQUEST`。金鑰、身分、物品存在、物品主人與物品狀態仍照常檢查，例如對已取走的物品送 `{}` 仍回 409 `ITEM_NOT_IN_FRIDGE`。

| 欄位 | 說明 |
|---|---|
| `name` | 1～30 字 |
| `remark` | 0～30 字；空字串或只有空白表示清除備註 |
| `expires_on` | 只有包裝食品可以修正；規則同新增，另外**已過期**的物品只能提前、不能延後 |

| 其他欄位 | 處理 |
|---|---|
| `food_type` | 沒帶 → 不修改；與目前相同 → 忽略；其他合法值 → 422 `FOOD_TYPE_NOT_MODIFIABLE`；不合法的值（例如 `"frozen"`）→ 422 `INVALID_FOOD_TYPE`（`UNSUPPORTED`）。選錯類型時，先標記取走再重新新增 |
| `placed_on`、`item_photo`、`location_photo`、`status` | 忽略；狀態只能透過取走或清理改變 |
| 伺服器計算的欄位 | 忽略（第 3.3 節） |
| 其他未定義的欄位 | 400 `INVALID_PARAMETER` |

- 到期日依物品**目前的**食品類型判斷，不依請求帶入的 `food_type`。
- 包裝食品：修正 `expires_on` 為不同的日期時，依序檢查早於放入日、已過期卻延後、晚於今天加 3 年；通過則 `expiry_source` 改為 `manual`，並重新計算開始提醒日。送出與原到期日相同的日期視為未修正。
- 無標示食品：送出與目前相同的 `expires_on` 視為未修正並忽略，不同時回 422 `EXPIRY_DATE_NOT_ALLOWED`；讓前端可以重新送出整份表單。

| 食品類型 | 傳入的 `expires_on` | 結果 |
|---|---|---|
| 任何類型 | 沒有提供 | 不修改 |
| `packaged` | 與目前相同 | 不修改 |
| `packaged` | 合法的不同日期 | 依既有規則驗證並更新 |
| `cooked`、`raw` | 與目前相同 | 忽略，不修改 |
| `cooked`、`raw` | 不同的日期 | 422 `EXPIRY_DATE_NOT_ALLOWED` |
| 任何類型 | 格式錯誤或不是存在的日期 | 400 `INVALID_DATE_FORMAT` |
| 任何類型 | `null` | 400 `INVALID_PARAMETER` |

格式與 `null` 的檢查（400）在業務驗證（422）之前，不會因為物品是無標示食品而略過。
- 物品的最後修改時間只在值有實際變動時更新。
- **條件式更新**：狀態條件（`status = 'in_fridge'`）與要更新的欄位寫在同一條 UPDATE 中，依更新筆數判斷結果；更新 0 筆時回 409 `ITEM_NOT_IN_FRIDGE`。不能先查詢狀態、再另外執行 UPDATE，否則修正可能與同時送出的取走或清理競爭，改到已不在冰箱中的物品（BR-29）。
- 修正物品不包含照片，因此使用 JSON；照片只在新增時上傳。

**回應 200**：更新後的 `Item`（主人視角）。

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `INVALID_REQUEST`、`INVALID_PARAMETER` | 沒有 Body 或不是 JSON 物件；欄位型別不符或為 `null` |
| 400 | `INVALID_ITEM_ID` | `itemId` 不符合 `^[1-9][0-9]*$` 或超出範圍 |
| 400 | `INVALID_DATE_FORMAT` | `expires_on` 格式錯誤 |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 401 | `INVALID_KEY` | 金鑰無效 |
| 403 | `KEY_REQUIRED`、`RESIDENT_ONLY` | 沒有金鑰、使用管理金鑰 |
| 403 | `NOT_ITEM_OWNER` | 不是自己的物品 |
| 404 | `ITEM_NOT_FOUND` | 物品不存在 |
| 409 | `ITEM_NOT_IN_FRIDGE` | 物品已取走或已清理 |
| 422 | `INVALID_TEXT` | `name`、`remark` 不合規定 |
| 422 | `FOOD_TYPE_NOT_MODIFIABLE` | 帶入其他合法的食品類型 |
| 422 | `INVALID_FOOD_TYPE` | 帶入不合法的食品類型（`UNSUPPORTED`） |
| 422 | `EXPIRY_DATE_NOT_ALLOWED` | 把無標示食品的到期日改為不同的日期 |
| 422 | `EXPIRY_BEFORE_PLACED_DATE`、`INVALID_EXPIRY_DATE` | 到期日早於放入日、晚於今天加 3 年 |
| 422 | `EXPIRED_ITEM_EXTENSION_NOT_ALLOWED` | 已過期的物品把到期日延後 |
| 422 | `VALIDATION_FAILED` | 同時有多項 422 錯誤 |

### 4.6 標記已取走 `POST /takeouts`

住戶把自己的物品標記為已取走；不論吃掉或丟掉都算取走。（FR-09；BR-04、BR-14、BR-29、BR-30；[`標記已取走.feature`](../spec/features/標記已取走.feature)）

**請求**

```json
{ "item_id": 123 }
```

**回應 200**：更新後的 `Item`，`status` 為 `taken`，附 `taken_at`；`freshness`、`management_status`、`days_left` 為 `null`（第 3.5 節範例）。

- 已過期或已達管理清理期限的物品仍是 `in_fridge`，主人可以取走。
- 以資料庫條件式更新執行（狀態仍為 `in_fridge` 才更新）。與管理員清理同時送出時先完成者成功，後到的取走回 409。
- 取走是獨立的 API，不是 `PATCH /items/{itemId}` 修改 `status`：狀態變更有自己的權限、衝突處理與紀錄（`taken_at`），與修正資料分開比較清楚。

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `INVALID_REQUEST`、`MISSING_REQUIRED_FIELD`、`INVALID_PARAMETER` | Body 不是 JSON 物件、沒有 `item_id`、有未定義的欄位 |
| 400 | `INVALID_ITEM_ID` | `item_id` 為 `null`、不是 JSON 整數，或不在 1～9223372036854775807 |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 401 | `INVALID_KEY` | 金鑰無效 |
| 403 | `KEY_REQUIRED`、`RESIDENT_ONLY` | 沒有金鑰、使用管理金鑰 |
| 403 | `NOT_ITEM_OWNER` | 不是自己的物品 |
| 404 | `ITEM_NOT_FOUND` | 物品不存在 |
| 409 | `ITEM_NOT_IN_FRIDGE` | 物品已取走或已清理 |

### 4.7 我的提醒清單 `GET /reminders`

住戶查看需要處理的自己的物品。（FR-06；BR-17、BR-26、BR-27；[`查詢提醒清單.feature`](../spec/features/查詢提醒清單.feature)）

**列入條件**（同一物品只出現一列）

| 物品 | 條件 | 持續多久 |
|---|---|---|
| 冰箱中 | `freshness` 為 `expiring` 或 `expired` | 已過期的每天持續列入，直到取走或清理 |
| 冰箱中 | `management_status` 為 `approaching` 或 `reached`（即使 `freshness` 為 `fresh`） | 已達期限的每天持續列入，直到取走或清理 |
| 已清理 | 清理時間 ≤ 現在 ＜ 清理時間 ＋ 168 小時 | 168 小時；附 `cleared_at`、`cleared_by` |

已取走的物品不列入。

**排序**：冰箱中的物品在前、被清理的物品在後；冰箱中的物品裡 `management_status` 為 `reached` 的排最前面，各組內依剩餘天數由少到多；被清理的物品依清理時間由新到舊。

**回應 200**（今天 2026-11-28，醬料未過期，但距管理清理期限 2026-12-01 只剩 3 天）

```json
{
  "items": [
    {
      "id": 130,
      "name": "醬料",
      "food_type": "packaged",
      "owner_label": "305-小林",
      "placed_on": "2026-11-01",
      "expires_on": "2027-05-01",
      "expiry_source": "label",
      "management_expired_on": "2026-12-01",
      "status": "in_fridge",
      "freshness": "fresh",
      "management_status": "approaching",
      "days_left": 154,
      "item_photo": "/api/v1/items/130/photos/item"
    }
  ]
}
```

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 400 | `INVALID_PARAMETER` | 帶了未定義或重複的 Query 參數 |
| 401 | `INVALID_KEY` | 金鑰無效 |
| 403 | `KEY_REQUIRED`、`RESIDENT_ONLY` | 沒有金鑰、使用管理金鑰 |

**兼作金鑰驗證**：其他裝置「輸入既有金鑰」時，前端以該金鑰呼叫此 API；回 200 才保存金鑰，回 401 則提示金鑰無效。

### 4.8 清理物品 `POST /clearances`

管理員清理已過期或已達管理清理期限的物品；單筆清理就是只含一個物品的批次。（FR-08；BR-05、BR-15、BR-28、BR-29；[`清理物品.feature`](../spec/features/清理物品.feature)）

**請求**

```json
{ "item_ids": [101, 102, 103, 104, 105], "cleared_by": "舍監王小姐" }
```

| 欄位 | 說明 |
|---|---|
| `item_ids` | 1～50 個物品 ID，不可重複 |
| `cleared_by` | 清理者名稱，1～20 字 |

**回應 200**：採部分成功設計，請求本身合法時一律回 200，即使所有物品都被略過。

```json
{
  "succeeded": [101, 102],
  "skipped": [
    { "item_id": 103, "code": "ITEM_NOT_FOUND", "message": "找不到指定的物品。" },
    { "item_id": 104, "code": "ITEM_NOT_IN_FRIDGE", "message": "此物品目前不在冰箱中，無法清理。" },
    { "item_id": 105, "code": "ITEM_NOT_CLEARABLE", "message": "此物品尚未達到清理條件。" }
  ]
}
```

| 略過代碼 | 意義 |
|---|---|
| `ITEM_NOT_FOUND` | 物品不存在 |
| `ITEM_NOT_IN_FRIDGE` | 物品已被取走或已清理（含同時送出時被主人先取走） |
| `ITEM_NOT_CLEARABLE` | 物品未過期，且尚未達管理清理期限 |

- **可清理**＝已過期（到期日隔天起），或今天大於等於管理清理期限（期限當天即可清理）。
- 成功清理的物品狀態改為 `cleared`，記錄清理時間與清理者名稱；以條件式更新執行（仍為 `in_fridge` 且仍符合清理條件才更新）。
- 清理不檢查物品主人；被清理的物品會在主人的提醒清單出現 168 小時。
- **鎖定**：先把 `item_ids` 排序，依遞增順序取得物品列鎖（避免死結）；鎖定後才判斷存在、狀態與是否可清理。
- **交易**：整批在同一個交易中處理。預期的略過結果（含條件式更新 0 筆）不是錯誤、不回滾；只有資料庫故障或未預期的例外才整批回滾並回 500，此時沒有任何物品被清理。
- **順序**：`succeeded` 與 `skipped` 是分開的陣列，各自依 `item_ids` 的原始相對順序排列，不合併排序。例如輸入 `[12, 13, 14, 15]`，可能得到 `succeeded: [12, 15]`、`skipped` 依序為 13、14。

**錯誤**：整個請求不合法時，沒有任何物品被清理。

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `INVALID_REQUEST`、`MISSING_REQUIRED_FIELD`、`INVALID_PARAMETER` | Body 不是 JSON 物件、缺少欄位、`cleared_by` 型別不符或為 `null`、有未定義的欄位 |
| 400 | `EMPTY_ITEM_LIST`、`TOO_MANY_ITEMS`、`DUPLICATE_ITEM_ID` | 沒有物品、超過 50 個、有重複的物品 |
| 400 | `INVALID_ITEM_ID` | `item_ids` 為 `null`、不是陣列，或含無效的物品 ID（例如 `"101"`、`1.5`、`0`、`null`） |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 401 | `INVALID_KEY` | 金鑰無效 |
| 403 | `KEY_REQUIRED`、`ADMIN_ONLY` | 沒有金鑰、使用擁有者金鑰 |
| 422 | `INVALID_TEXT` | `cleared_by` 不合規定 |

### 4.9 修改最長存放天數 `PATCH /settings`

管理員修改最長存放天數；新的天數只適用於之後新增的物品。（FR-10；BR-05、BR-22；[`修改最長存放天數.feature`](../spec/features/修改最長存放天數.feature)）

**請求**

```json
{ "max_storage_days": 14, "updated_by": "舍監王小姐" }
```

| 欄位 | 必填 | 說明 |
|---|:-:|---|
| `max_storage_days` | ✓ | 1～365 的整數，預設 30；不是數字回 400 `INVALID_PARAMETER`，是數字但不是 1～365 的整數（例如 `1.5`）回 422 |
| `updated_by` | ✓ | 操作者名稱，1～20 字 |

缺少任一欄位回 400 `MISSING_REQUIRED_FIELD`；欄位存在但值不符合規則時，回對應的 422（見下方錯誤表）。

**回應 200**：更新後的冰箱設定 `FridgeSetting`

```json
{
  "max_storage_days": 14,
  "updated_at": "2026-11-26T09:00:00+08:00",
  "updated_by": "舍監王小姐"
}
```

| 欄位 | 型別 | 說明 |
|---|---|---|
| `max_storage_days` | integer | 目前的最長存放天數 |
| `updated_at` | datetime \| null | 最後一次改為**不同**值的時間；從未修改時為 `null` |
| `updated_by` | string \| null | 最後一次修改的操作者；從未修改時為 `null` |

- 改為與目前相同的值時回 200，但不更新 `updated_at` 與 `updated_by`。
- 要查看目前的設定與修改紀錄而不修改，使用 `GET /settings`（第 4.11 節）；看板只回傳 `max_storage_days`，不回傳修改紀錄。
- 既有物品（不論狀態）的 `management_expired_on` 與最後修改時間都不變；前端修改畫面明確顯示「僅對新放入物品生效」。

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `INVALID_REQUEST`、`INVALID_PARAMETER` | 沒有 Body 或不是 JSON 物件；欄位型別不符（例如 `max_storage_days` 送字串）或為 `null` |
| 400 | `MISSING_REQUIRED_FIELD` | 缺少 `max_storage_days` 或 `updated_by` |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 401 | `INVALID_KEY` | 金鑰無效 |
| 403 | `KEY_REQUIRED`、`ADMIN_ONLY` | 沒有金鑰、使用擁有者金鑰 |
| 422 | `INVALID_MAX_STORAGE_DAYS` | 不是 1～365 的整數（例如 0、366、1.5） |
| 422 | `INVALID_TEXT` | `updated_by` 不合規定 |

### 4.10 讀取照片 `GET /items/{itemId}/photos/{kind}`

讀取物品照片或位置照片的二進位資料。（FR-07；BR-23、BR-31、BR-36；[`讀取物品照片.feature`](../spec/features/讀取物品照片.feature)）

**Path Parameter**

| 參數 | 說明 |
|---|---|
| `itemId` | 物品 ID |
| `kind` | `item`（物品照片）或 `location`（位置照片） |

**可讀取的身分**

| 照片 | 物品狀態 | 訪客 | 主人 | 其他住戶 | 管理員 |
|---|---|:-:|:-:|:-:|:-:|
| 物品照片 | `in_fridge` | ✓ | ✓ | ✓ | ✓ |
| 物品照片 | `taken`、`cleared` | | ✓ | | ✓ |
| 位置照片 | 任何狀態 | | ✓ | | ✓ |

**判斷順序**

1. 金鑰檢查：同時附兩種金鑰或同一種金鑰 Header 重複 400 `CONFLICTING_CREDENTIALS`；金鑰無效 401 `INVALID_KEY`（即使是公開的物品照片也不降級為訪客）。
2. 依路徑由左到右：`itemId` 不符合 `^[1-9][0-9]*$` 或超出範圍 400 `INVALID_ITEM_ID`；`kind` 不合法 400 `INVALID_PARAMETER`。兩者都不合法時先回報 `INVALID_ITEM_ID`。
3. 物品不存在 404 `ITEM_NOT_FOUND`。
4. 沒有讀取權限 403 `PHOTO_FORBIDDEN`。權限只依身分、照片種類與物品狀態判斷，**不看照片是否存在**，因此不會透過錯誤透露照片是否存在。
5. 照片沒有上傳或已被刪除 404 `PHOTO_NOT_FOUND`。

**回應 200**

```
HTTP/1.1 200 OK
Content-Type: image/jpeg
Cache-Control: no-store

<binary>
```

- `Content-Type` 依實際格式為 `image/jpeg` 或 `image/png`。
- 所有照片回應都使用 `Cache-Control: no-store`，避免瀏覽器或代理快取造成照片外洩，也避免照片被刪除或可見範圍改變後仍被快取使用；CDN、反向代理也必須遵守。
- 已取走或已清理的物品滿 30 天後，背景作業在同一交易中清空照片欄位並加入待刪除照片紀錄，之後回 404 `PHOTO_NOT_FOUND`；實際檔案稍後刪除，失敗會重試（spec 4.12 節）。

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 400 | `INVALID_PARAMETER` | `kind` 不是 `item` 或 `location`；未定義或重複的 Query 參數 |
| 400 | `INVALID_ITEM_ID` | `itemId` 不符合 `^[1-9][0-9]*$` 或超出範圍 |
| 401 | `INVALID_KEY` | 附了無效的金鑰；即使是公開的物品照片也不降級為訪客 |
| 403 | `PHOTO_FORBIDDEN` | 查看者沒有讀取這張照片的權限，依上方「可讀取的身分」判斷：訪客或其他住戶讀取位置照片；訪客或其他住戶讀取已取走、已清理物品的物品照片。只依身分、照片種類與物品狀態判斷，不透露照片是否存在 |
| 404 | `ITEM_NOT_FOUND` | 物品不存在 |
| 404 | `PHOTO_NOT_FOUND` | 有權限，但照片沒有上傳或已被刪除（含滿 30 天的照片清理） |

這條 API 沒有 `KEY_REQUIRED`：訪客可以呼叫，沒有權限的照片一律回 `PHOTO_FORBIDDEN`，不會因為沒附金鑰而回其他代碼。管理員可以讀取所有照片，因此只會遇到 400、401、404。物品 ID 是否存在可以由 404 與 403 的差異推測；看板本來就公開冰箱中的物品，MVP 接受。

**前端讀取方式**：所有照片一律以 `fetch`（設定 `cache: "no-store"`）讀取，轉成 Blob 後以 `URL.createObjectURL` 顯示，不直接用 `<img src>` 指向照片 API。

- 前端保存了金鑰時，即使讀取公開的物品照片也附上 Header，身分判斷與其他 API 一致；訪客不附 Header。
- 只有一套讀取與錯誤處理（例如 404 時顯示預設圖），前端也不必自行判斷照片是否公開。
- 看板縮圖多時延遲載入，只讀取畫面上可見的照片，並限制同時進行的請求數量。
- 圖片不再使用或元件卸載時呼叫 `URL.revokeObjectURL` 釋放記憶體；Blob URL 不得存入資料庫。

### 4.11 查看冰箱設定 `GET /settings`

管理員查看目前的最長存放天數與最後修改紀錄；管理員在新裝置輸入管理金鑰時，前端也以此驗證金鑰。（FR-10；BR-05、BR-22、BR-31；[`查詢冰箱設定.feature`](../spec/features/查詢冰箱設定.feature)）

**請求**：沒有 Body，也沒有 Query 參數（帶了未定義的參數回 400 `INVALID_PARAMETER`）。

**回應 200**：`FridgeSetting`

```json
{
  "max_storage_days": 14,
  "updated_at": "2026-11-26T09:00:00+08:00",
  "updated_by": "舍監王小姐"
}
```

從未修改時 `updated_at`、`updated_by` 為 `null`。

**錯誤**

| HTTP | 代碼 | 情況 |
|:-:|---|---|
| 400 | `CONFLICTING_CREDENTIALS` | 同時附兩種金鑰，或同一種金鑰 Header 重複 |
| 400 | `INVALID_PARAMETER` | 帶了未定義或重複的 Query 參數 |
| 401 | `INVALID_KEY` | 管理金鑰無效（或附了無效的擁有者金鑰） |
| 403 | `KEY_REQUIRED` | 沒有附任何金鑰 |
| 403 | `ADMIN_ONLY` | 附了有效的擁有者金鑰 |

**新裝置驗證管理金鑰**：前端帶 `X-Admin-Key` 呼叫此 API，200 才保存金鑰，401 `INVALID_KEY` 提示金鑰無效。已附管理金鑰時不會出現 `KEY_REQUIRED`。

設定的修改紀錄屬於設定管理資訊，不是物品看板需要的資料，因此看板只回傳 `max_storage_days`，不擴大看板的回應內容。

---

## 5. 核心流程

情境一（小林冰入鮮奶）對應的 API 呼叫：

| 步驟 | 使用者動作 | API | 結果 |
|:-:|---|---|---|
| 0 | 第一次使用，登記 `305-小林` | `POST /residents` | 取得 `owner_key`，保存在瀏覽器 |
| 1 | 拍下鮮奶包裝 | `POST /recognitions` | 草稿：鮮奶、2026-11-14 |
| 2 | 確認草稿，補拍位置照片後送出 | `POST /items` | 物品 123；到期日來源 `label`，管理清理期限 2026-12-07 |
| 3 | 11-11 打開 ChillTag | `GET /reminders` | 鮮奶，`expiring`，剩 3 天 |
| 4 | 在看板上看到自己的鮮奶 | `GET /items`、`GET /items/123/photos/item` | 看板與縮圖 |
| 5 | 喝完後標記取走 | `POST /takeouts` | `status: taken`，不再出現在提醒清單 |

```mermaid
sequenceDiagram
    actor R as 住戶（小林）
    participant FE as 前端
    participant API as ChillTag API
    participant LLM as 辨識服務

    R->>FE: 拍下包裝照片
    FE->>API: POST /recognitions（photo, X-Owner-Key）
    API->>API: 驗證照片、原子檢查並占用辨識額度
    API->>LLM: 辨識名稱與到期日（逾時 15 秒）
    LLM-->>API: 鮮奶、2026-11-14
    API-->>FE: 200 辨識草稿
    R->>FE: 確認草稿、補拍位置照片
    FE->>API: POST /items（重新上傳照片, label_expires_on）
    API-->>FE: 201 Item（expiry_source: label）
    Note over R,API: 2026-11-11
    FE->>API: GET /reminders
    API-->>FE: 200 鮮奶 expiring、days_left 3
    R->>FE: 喝完了
    FE->>API: POST /takeouts { item_id: 123 }
    API-->>FE: 200 Item（status: taken）
```

**辨識失敗或額度用完時**：步驟 1 回 `recognition_failed: true` 或 429，前端保留照片並切換到手動輸入，直接進入步驟 2（`label_expires_on` 不帶，到期日來源為 `manual`）。

**管理員月底清理**（情境三）：`GET /items?clearable=true`（帶管理金鑰）→ 勾選物品 → `POST /clearances` → 主人以 `GET /reminders` 看到清理時間與清理者。

## 6. 前端錯誤處理摘要

| 回應 | 前端處理 |
|---|---|
| 401 `INVALID_KEY` | **只有 401 且代碼為 `INVALID_KEY` 才清除本機金鑰**，提示重新登記或重新輸入管理金鑰。自動重試一次：`POST /residents` 不帶金鑰重試；看板與照片以訪客身分重試，私人照片重試後的 403 `PHOTO_FORBIDDEN` 依權限不足顯示，不視為成功；其他 API 不自動重試 |
| 403 | 顯示白話的權限提示，例如「你已經登記過標籤」；不清除金鑰 |
| 409 `LABEL_TAKEN` | 保留輸入，提示更換標籤並提供「輸入既有金鑰」入口 |
| 409 `ITEM_NOT_IN_FRIDGE` | 提示物品已不在冰箱中，重新載入看板 |
| 422 | 依 `details` 在對應欄位顯示訊息，保留已輸入的資料 |
| 429 | 保留照片、切換到手動輸入，顯示 `retry_at` |
| 413、502、503、網路中斷、無法解析的 401 | 回應可能不是 JSON；依 HTTP 狀態碼顯示通用訊息，不清除金鑰 |

## 7. 需求追蹤

| FR | API | 主要 Schema | feature |
|---|---|---|---|
| FR-01 | `POST /residents` | `ResidentCreated` | 登記標籤 |
| FR-02 | `POST /recognitions` | `RecognitionDraft` | 辨識包裝照片 |
| FR-03 | `POST /items` | `Item` | 新增包裝食品 |
| FR-04 | `POST /items` | `Item` | 新增無標示食品 |
| FR-05 | `POST /items` | `Item`（`expiry_source`、`management_expired_on`） | 新增包裝食品、新增無標示食品 |
| FR-06 | `GET /reminders` | `Item` | 查詢提醒清單 |
| FR-07 | `GET /items`、`GET /items/{itemId}/photos/{kind}` | `Board`、`Item` | 查詢冰箱看板、讀取物品照片 |
| FR-08 | `POST /clearances` | `ClearanceResult` | 清理物品 |
| FR-09 | `PATCH /items/{itemId}`、`POST /takeouts` | `Item` | 修正物品、標記已取走 |
| FR-10 | `PATCH /settings`、`GET /settings` | `SettingUpdateRequest`、`FridgeSetting` | 修改最長存放天數、查詢冰箱設定 |

Schema 名稱與 [`03-openapi.yaml`](03-openapi.yaml) 的 `components.schemas` 一致；所有錯誤回應共用 `ErrorResponse`。
