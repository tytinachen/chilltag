# ChillTag MVP 規格

> 用途：本文件只描述 **MVP 範圍**，作為後續撰寫 `docs/01`～`docs/04` 設計文件的輸入。
> 第 9 節「MVP 範圍外」的項目**不建模**；原第 10 節的待確認事項已於 v0.3 全部確認，v0.4～v0.8 的設計調整見第 10 節。
> 規格模型：資料模型 `spec/erm.dbml`、功能模型 `spec/features/*.feature`；各項決策的釐清紀錄見 `.clarify/resolved/`（被 v0.4 取代的紀錄已加註）。本文件與規格模型不一致時，以規格模型為準。
> 版本：v0.8（2026-11-27）——新增 2.6.6 節請求驗證的細節與優先順序、`GET /settings`（API 增為 11 條）、照片重新編碼與中繼資料移除（4.13 節）、照片清理改用待刪除照片紀錄（4.12 節）、精確的大小上限（MiB）、文字正規化與中文字的定義、路由層級錯誤（404／405）。v0.7（2026-11-26）：新增 2.6 節 API 介面約定（金鑰 Header、請求格式、成功回應、照片 API）、取走改為 `POST /takeouts`。v0.6：新增 2.5 節錯誤回應規格（狀態碼分類、錯誤代碼表、判斷順序、批次清理回應）。v0.5：過期與達管理清理期限的提醒持續到取走或清理、辨識額度的原子檢查與全系統計數、429 失敗原因代碼與前端改走手動新增、已取走／已清理物品照片保留 30 天、多裝置共用金鑰與金鑰保存安全、日期格式與包裝食品到期日 3 年上限、管理金鑰不能執行住戶操作（變更見第 11 節）。
> 狀態：Design Only

**名稱由來**：Chill（冷藏）＋ Tag（標籤）。宿舍規定冰入共用冰箱的東西要貼上可辨識的標籤；ChillTag 就是共用冰箱的數位標籤。*chill* 也有「放輕鬆」的意思：東西有登記、有提醒，就不用擔心被遺忘或被當成無主物清掉。

---

## 1. 問題與目標

學校宿舍、公司員工宿舍或辦公室的共用冰箱（同寢、整層或整棟共用），常有物品沒有標示主人或到期日。管理員通常在月底把標示不清的物品直接丟掉，造成兩種問題：

- **浪費**：物品主人忘了自己冰過什麼，等到想起來時早已過期。
- **爭議**：主人回來找不到東西，不知道是被清掉、被別人拿走，還是被移到別處。

手寫標籤又麻煩，還常常沒寫到期日，因為自己分裝的食物本來就沒有到期日可抄。

ChillTag 讓使用者冰入物品時拍一張照片：

- **有標示的包裝食品**：系統用多模態 LLM 讀出名稱和包裝上的到期日，使用者確認即可；送出時前端把同一張照片重新上傳當物品照片，使用者不用再拍一次。
- **自己分裝、沒有標示的食品**：使用者只要選「熟食類」或「生鮮類」，系統依固定天數推算到期日。

系統依到期日算出開始提醒的日期，讓主人在過期前就在系統內看到提醒。另外，宿舍常規定物品最長只能放 N 天，系統依放入日算出「管理清理期限」，期限前 3 天也會提醒主人。管理員只能清理已過期或已達管理清理期限的物品，清理結果主人看得到。

**MVP 目標**：住戶用最少的輸入登記放入共用冰箱的物品，系統自動決定到期日、開始提醒日與管理清理期限，並在系統內提醒主人；管理員只能清理已過期或已達管理清理期限的物品，並留下清理紀錄。

**亮點**（可觀察的改善）：

1. **拍照確認取代手填**：有標示的包裝食品只要確認 LLM 讀出的名稱和到期日即可送出，辨識用的照片直接沿用為物品照片，不用自己抄日期、也不用再拍一次（FR-02、FR-03）。
2. **無標示食品兩個選項搞定**：分裝食品只要選熟食類或生鮮類，系統自動推算到期日，使用者不用自己估（FR-04）。
3. **到期前主動列入提醒**：系統算出「開始提醒日」與「管理清理期限」，物品快過期或快被清理時，就出現在主人的提醒清單（FR-06）。
4. **清理有依據、有紀錄**：任何人都能用「可清理」篩選看到哪些物品已經可以清；管理員只能清理已過期或已達管理清理期限的物品，清理後主人在提醒清單裡就看得到「已被清理」，不用再到處找（FR-07、FR-08、FR-06）。

---

## 2. 使用者與角色

| 角色 | 由誰擔任 | 說明 |
|---|---|---|
| 住戶 | 使用共用冰箱的學生或員工 | 登記並管理自己放入的物品，查看自己的提醒與自己的取走／清理紀錄 |
| 管理員 | 宿舍舍監、樓長、總務或辦公室管理人 | 清理已過期或已達管理清理期限的物品，設定最長存放天數，查看所有人的取走／清理紀錄 |
| 訪客 | 任何打開系統的人（不附金鑰） | 查看冰箱中物品的公開資訊、登記標籤 |

管理員本人若也是冰箱使用者，就以住戶身分登記自己的物品。

### 2.1 身分辨識方式（不做登入）

本系統**不建立帳號、不使用密碼**，改用下面兩種金鑰辨識身分：

- **擁有者金鑰（owner key）**：住戶第一次使用時登記一個**標籤**（房號＋稱呼，例如 `305-小林`），和宿舍要求手寫的標籤一致。系統發給一組隨機的擁有者金鑰，只顯示這一次，由瀏覽器保存。之後辨識照片、新增物品、修正或取走自己的物品、查看提醒，都要附上這把金鑰。已持有效擁有者金鑰的人不能再登記新標籤。
- **管理金鑰（admin key）**：由系統部署者以密碼學安全亂數產生器產生至少 32 bytes（256 bits）的隨機資料，以 Base64URL 編碼、不含 `=` 填充（至少 43 字元；只由 Base64URL 字元組成，因此不含逗號，2.6.1 的重複判斷同樣適用），交給管理員。管理金鑰的保存與驗證：
  1. 管理金鑰由部署設定提供，其 SHA-256 雜湊值（64 個小寫十六進位字元）保存於部署設定（例如環境變數），不存入資料庫。
  2. 驗證時，對請求提供的管理金鑰計算 SHA-256，再以 `hmac.compare_digest()` 與部署設定中的雜湊值比較，不直接比較原始金鑰字串。
  3. 管理金鑰原文不得存入資料庫、日誌或其他持久化儲存。
  4. 應用程式啟動時必須檢查管理金鑰雜湊值是否存在且格式正確（64 個小寫十六進位字元）；設定缺漏或格式錯誤時，不得啟動服務。
  5. 管理金鑰更新透過部署設定進行，不提供修改管理金鑰的 API；更新後，使用舊金鑰的請求回 401 `INVALID_KEY`。

  清理物品、修改最長存放天數時要附上管理金鑰，並填寫操作者名稱；查看冰箱設定（`GET /settings`）也需要管理金鑰。

金鑰**沒有到期機制**。「金鑰無效」只有兩種情況：擁有者金鑰在系統中查不到對應的雜湊值（例如打錯、資料重建），或管理金鑰與目前部署設定的不同（例如部署者更換了管理金鑰）。遺失後**不提供重發**，管理員也不能讀取或還原原金鑰；原標籤仍被占用，該住戶的物品依到期日與管理清理期限處理。

**多裝置使用**（BR-37）：同一把擁有者金鑰可以在多個裝置使用，所有裝置共用同一個住戶身分與物品資料。

1. 還沒有保存金鑰的裝置打開系統時，先分流：「第一次使用」進入登記標籤，「我已經有金鑰」進入輸入既有金鑰；登記頁面也明顯提供「已經有金鑰？」入口。
2. 首次登記成功時，顯示金鑰並提供「複製金鑰」，同時提醒使用者不要分享給他人。
3. 其他裝置以「輸入既有金鑰」加入，前端以該金鑰呼叫 `GET /reminders` 驗證（MVP 不另設 `GET /residents/me`）；成功才在該裝置保存，收到 401 則提示金鑰無效。管理員在新裝置輸入管理金鑰時，前端以該金鑰呼叫 `GET /settings` 驗證：200 才保存，401 `INVALID_KEY` 提示金鑰無效。
4. 登記時若標籤已被使用，回應失敗原因代碼 `LABEL_TAKEN`（BR-39），前端提示「這個標籤已被登記，如果是你的，請改用『輸入既有金鑰』」並提供入口。
5. 金鑰是住戶的身分憑證，任何取得金鑰的人都能操作該住戶的物品，因此：一般畫面不長期明文顯示金鑰，只在使用者明確點選「檢視金鑰」時顯示；只透過 HTTPS 傳輸；不寫入前端日誌或分析追蹤資料；金鑰保存在 localStorage，以 CSP 等措施降低 XSS 風險（NFR-08）。
6. 同一台裝置同時保存擁有者金鑰與管理金鑰時（管理員本人也是住戶），前端提供「目前身分」切換，每個請求只附目前身分的一種金鑰，避免 400 `CONFLICTING_CREDENTIALS`；切換身分時清除畫面上依前一個身分取得的資料（例如位置照片、備註、提醒清單）。

**隱私取捨**：冰箱看板公開顯示冰箱中物品的名稱、物品照片、食品類型、主人標籤、放入日、到期日、新鮮度、剩餘天數、管理清理期限與管理清理期限狀態，這些本來就是實體冰箱裡看得到的內容；管理清理期限則是宿舍公告的存放規定套在公開放入日上的結果，屬於管理規則，不是個人資訊。下面這些資訊只有**物品主人與管理員**看得到，由後端依身分授權決定是否回傳，不能只在前端隱藏：

- 位置照片、備註
- 取走時間、清理時間與清理者名稱
- 已取走、已清理的物品本身：訪客不能查詢，住戶只能查到自己的（東西離開冰箱後實體上已看不到，公開會變成點名）

系統另外保護的是：

- 只有主人能修改或取走自己的物品，旁人不能代為標記。
- 提醒清單只有主人看得到。
- 標籤不要求真實姓名，房號加綽號即可。

### 2.2 實體物品與系統紀錄的對應

使用者**不需要在物品上寫任何系統產生的編號**。實體物品照宿舍原本的規定，貼上寫有自己標籤的貼紙，例如 `305-小林`；不少宿舍的規定本來就要求寫房號。

管理員或主人要把實體物品對應回系統紀錄時，靠下面四項資訊：

1. **標籤**：看板可以依主人標籤篩選（開頭相符，例如輸入房號 `305` 找出該房所有人的物品）。
2. **物品照片**：必填。看板顯示縮圖，對照外觀即可辨認。
3. **位置照片**：選填。顯示物品放在冰箱哪一格（只有主人與管理員看得到）。
4. **備註**：選填，最多 30 字，例如「左邊那盒」，用來區分同一位主人外觀相同的物品（只有主人與管理員看得到）。

### 2.3 權限

| 操作 | 訪客 | 住戶（擁有者金鑰） | 管理員（管理金鑰） |
|---|:-:|:-:|:-:|
| 查看冰箱看板中冰箱中物品的公開資訊（含管理清理期限） | ✓ | ✓ | ✓ |
| 依新鮮度、主人標籤、可清理篩選看板 | ✓ | ✓ | ✓ |
| 依狀態 `taken`、`cleared` 篩選看板 | | ✓（限自己） | ✓ |
| 查看位置照片、備註、取走與清理紀錄 | | ✓（限自己） | ✓ |
| 讀取冰箱中物品的物品照片 | ✓ | ✓ | ✓ |
| 讀取位置照片、已取走或已清理物品的物品照片 | | ✓（限自己） | ✓ |
| 登記標籤並取得擁有者金鑰 | ✓ | | |
| 上傳照片取得辨識草稿、新增物品 | | ✓ | |
| 修正自己物品的資料、標記自己的物品已取走 | | ✓（限自己） | |
| 查看自己的提醒清單 | | ✓ | |
| 清理物品（單筆或批次） | | | ✓ |
| 修改最長存放天數 | | | ✓ |
| 查看冰箱設定（含最後修改時間與操作者） | | | ✓ |

### 2.4 身分判定與失敗回應

**身分判定**（每個請求都依此判定，BR-31）：

| 請求帶的金鑰 | 處理方式 |
|---|---|
| 沒有附任何金鑰 | 視為訪客 |
| 附有效的擁有者金鑰 | 視為該住戶 |
| 附有效的管理金鑰 | 視為管理員 |
| 附無效的金鑰（擁有者金鑰在系統中查不到對應的雜湊值，或管理金鑰與目前部署設定不同） | 操作因金鑰無效而失敗；**不降級為訪客**，避免使用者誤以為自己的物品消失。各種無效原因使用相同的回應，不透露驗證細節 |
| 同時附擁有者金鑰與管理金鑰，或同一種金鑰 Header 重複提供 | 操作失敗，避免身分不明確（2.6.1） |

**失敗原因與 HTTP 狀態碼**：`spec/features/` 用下列句型描述失敗，對應的狀態碼如下；其餘「操作失敗」（輸入驗證、物品不存在、同時附兩種金鑰等）的狀態碼與錯誤代碼見 2.5 節。

| feature 句型 | HTTP | 情況 |
|---|---|---|
| 操作因金鑰無效而失敗 | 401 | 附了無效的擁有者金鑰或管理金鑰（定義見上表） |
| 操作因權限不足而失敗 | 403 | 未附金鑰呼叫需要住戶或管理員身分的操作；住戶呼叫管理員專用操作；管理員呼叫住戶專用操作（新增物品、辨識照片、修正、取走、查看提醒）；帶有效擁有者金鑰或管理金鑰登記標籤；住戶操作他人的物品；訪客以狀態 `taken`、`cleared` 篩選看板（不論是否同時帶其他篩選條件，權限檢查先於篩選） |
| 操作因狀態衝突而失敗 | 409 | 修正或標記取走狀態不是 `in_fridge` 的物品（`ITEM_NOT_IN_FRIDGE`）；登記的標籤已被使用（`LABEL_TAKEN`，feature 以「操作失敗」加失敗原因代碼描述） |
| 操作因辨識次數已達上限而失敗 | 429 | 超過每位住戶或全系統的辨識次數限制；回應附失敗原因代碼（見下表） |

**429 的失敗原因代碼**（BR-38）：

| 代碼 | 說明 | 可再次辨識的時間（回應的 `retry_at`） |
|---|---|---|
| `USER_DAILY_LIMIT` | 個人每日上限 | 隔日台灣時間 00:00 |
| `USER_MINUTE_LIMIT` | 個人每分鐘上限 | 60 秒視窗內最早一筆紀錄的時間 ＋ 60 秒；另附 `Retry-After` 標頭（秒） |
| `GLOBAL_DAILY_LIMIT` | 全系統每日上限 | 隔日台灣時間 00:00 |

同時達到多種上限時，依「個人每日 → 全系統每日 → 個人每分鐘」的順序回報第一個達到的代碼，先回報較晚才能再試的原因。

**前端處理**（BR-32）：

1. 收到 **401**，且回應是 JSON、`error.code` 為 `INVALID_KEY` 時，立即清除本機保存的這種金鑰，後續請求不再附帶舊金鑰，並提示或導向重新登記（管理員則提示重新輸入管理金鑰）。
2. `POST /residents` 收到 401 `INVALID_KEY` 時，清除舊金鑰後**自動以不帶金鑰的請求重試一次**，使用者不必手動重新操作；登記本身不需要有效的舊金鑰。
3. 下列讀取在清除金鑰後**自動以訪客身分重試一次**：
   - 看板（`GET /items`）：以訪客身分重新查詢。
   - 照片（`GET /items/{itemId}/photos/{kind}`）：冰箱中物品的物品照片可以訪客身分取得；位置照片或已取走、已清理物品的照片，重試後會得到 403 `PHOTO_FORBIDDEN`，依權限不足正常顯示，不能把訪客重試當成成功的替代方式。
   - 其他需要身分的 API 不自動重試，提示重新登記或重新輸入金鑰。
4. **只有 401 `INVALID_KEY` 才清除金鑰並觸發上述重試**；網路錯誤、逾時、無法解析的回應、其他格式或代碼的 401、403、409、429、5xx 等都不清除。
5. 收到 **403** 時顯示白話的權限提示，例如「取走與清理紀錄只有物品主人與管理員可以查看」「你已經登記過標籤」。
6. 辨識收到 **429** 時依序：顯示超額原因 → 保留使用者已選擇的照片 → 切換至手動輸入名稱及到期日 → 依回應資訊顯示預計可再次辨識的時間。不清除照片或已輸入的資料；手動輸入是獨立的新增流程（直接呼叫 `POST /items`），不再呼叫辨識 API。

### 2.5 錯誤回應規格

本節是 `docs/02-api-design.md` 與 `docs/03-openapi.yaml` 的依據。`spec/features/` 只描述使用者可觀察的行為，錯誤代碼集中定義在這裡；前端流程依賴的代碼（`LABEL_TAKEN`、`ALREADY_REGISTERED`、429 的三種代碼）在 feature 中也有對應。

#### 2.5.1 HTTP 狀態碼的分類

| HTTP | 使用時機 | 判斷原則 |
|---|---|---|
| 400 Bad Request | 請求結構或資料無法解析 | 修正請求格式即可重送；日期無法解析或不是存在的日曆日期也屬此類 |
| 401 Unauthorized | 金鑰無效 | 定義見 2.4 節 |
| 403 Forbidden | 身分有效（或為訪客），但沒有操作權限 | 不代表金鑰錯誤 |
| 404 Not Found | 指定的物品或照片不存在；或請求的路徑不存在 | 資源層級（`ITEM_NOT_FOUND`、`PHOTO_NOT_FOUND`）只用於操作特定物品的 API；路由層級（`RESOURCE_NOT_FOUND`）用於未定義的路徑 |
| 405 Method Not Allowed | 路徑存在，但不支援該 HTTP Method | 路由層級（`METHOD_NOT_ALLOWED`），回應附 `Allow` 標頭 |
| 409 Conflict | 與目前資源狀態或唯一性衝突 | 必須先處理衝突才能繼續 |
| 413 Content Too Large | 整體 HTTP 請求超過容量限制 | 由反向代理或框架回應，可能不是 JSON；上限依 API 設定：`POST /recognitions` 為 6,291,456 bytes（6 MiB）；`POST /items` 可同時上傳物品照片與位置照片，為 11,534,336 bytes（11 MiB）；含等於上限，超過才算超限。整體請求大小包含 multipart boundary、各欄位的標頭與文字欄位，不只是照片本身。其他 API 不接受檔案，可設更小的上限 |
| 422 Unprocessable Content | 資料可解析，但不符合 ChillTag 的業務規則 | 可一次回報多項 |
| 429 Too Many Requests | 超過辨識次數限制 | 附 `retry_at`，必要時附 `Retry-After` |
| 500 Internal Server Error | 未預期的伺服器錯誤 | 不回傳資料庫錯誤或堆疊資訊 |

**欄位沒帶與帶了空值**：欄位完全沒帶時回 400 `MISSING_REQUIRED_FIELD`；帶了空字串或只有空白時回 422 `INVALID_TEXT`（`reason` 為 `EMPTY`）。例外：包裝食品的到期日與食品類型屬於依情境才必填或需要使用者選擇的欄位，沒帶時分別回 422 `EXPIRY_DATE_REQUIRED`、422 `INVALID_FOOD_TYPE`（`reason` 為 `MISSING`），讓前端能在對應欄位顯示提示。

辨識服務本身失敗或逾時**不是錯誤**：`POST /recognitions` 仍回 200，`recognition_failed` 為 `true`（BR-07），不回 502 或 504。

#### 2.5.2 回應格式

一般錯誤：

```json
{
  "error": {
    "code": "LABEL_TAKEN",
    "message": "此標籤已被使用，請更換標籤。"
  }
}
```

422 一律附 `details` 陣列，前端只需要一套處理邏輯。只有一項錯誤時，頂層的 `code`、`field`、`reason` 與 `details` 的唯一一筆相同；有多項錯誤時，頂層 `code` 為 `VALIDATION_FAILED`：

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

429：

```json
{
  "error": {
    "code": "USER_DAILY_LIMIT",
    "message": "已達個人每日辨識次數上限。",
    "retry_at": "2026-11-27T00:00:00+08:00"
  }
}
```

- `code` 是前端判斷依據，不可隨意變更；`message` 是給使用者看的文字，可以調整。
- `field` 指出錯誤欄位；`reason` 細分同一代碼的原因（可省略）。
- 欄位名稱沿用 `spec/` 的命名，例如辨識草稿為 `suggested_name`、`label_expires_on`、`date_detected`、`recognition_failed`（4.6 節）。

#### 2.5.3 錯誤代碼表

| HTTP | 代碼 | 觸發條件 | 預設訊息 |
|---|---|---|---|
| 400 | `INVALID_REQUEST` | 請求結構錯誤：沒有 Body、不是合法的 JSON 或 multipart、JSON 不是物件、有 UTF-8 BOM 或不是 UTF-8、含 `NaN`、`Infinity` 等非標準常數、整數超過 4,300 位、解析後為非有限數值、含未配對的 surrogate；multipart 文字欄位或欄位名稱不是合法的 UTF-8、宣告其他 `charset`；Content-Type 不符；Query 字串不是合法的 UTF-8（2.6.2、2.6.6） | 請求資料格式錯誤。 |
| 400 | `MISSING_REQUIRED_FIELD` | 缺少必要欄位（例外見 2.5.1） | 缺少必要欄位。 |
| 400 | `INVALID_PARAMETER` | 參數不正確，例如看板篩選值為空或不是合法值（BR-25）、照片的 `kind` 不是 `item` 或 `location`、欄位基本型別不符或為不允許的 `null`（物品 ID 欄位除外）、未定義的欄位、重複的參數（2.6.2、2.6.6） | 請求參數不正確。 |
| 400 | `INVALID_DATE_FORMAT` | 日期不是 `YYYY-MM-DD`，或不是存在的日曆日期（4.7 節） | 日期格式不正確。 |
| 400 | `INVALID_ITEM_ID` | 物品 ID 欄位專屬：`itemId`、`item_id` 不是有效的物品 ID（含 `null`），`item_ids` 為 `null`、不是陣列或含無效的物品 ID（2.6.2）；完全缺少時回 `MISSING_REQUIRED_FIELD` | 物品 ID 不正確。 |
| 400 | `DUPLICATE_ITEM_ID` | 批次清理包含重複的物品 | 批次資料包含重複的物品。 |
| 400 | `EMPTY_ITEM_LIST` | 批次清理沒有物品 | 請至少選擇一項物品。 |
| 400 | `TOO_MANY_ITEMS` | 批次清理超過 50 個物品 | 單次最多只能處理 50 項物品。 |
| 400 | `CONFLICTING_CREDENTIALS` | 同時附擁有者金鑰與管理金鑰，或同一種金鑰 Header 重複提供（2.6.1） | 不可同時提供住戶金鑰與管理員金鑰。 |
| 401 | `INVALID_KEY` | 金鑰無效 | 金鑰無效，請重新輸入。 |
| 403 | `KEY_REQUIRED` | 未附任何金鑰，呼叫需要住戶或管理員身分的操作 | 請先輸入有效金鑰。 |
| 403 | `ALREADY_REGISTERED` | 帶有效擁有者金鑰登記標籤（前端不清除金鑰） | 你已經登記過標籤。 |
| 403 | `RESIDENT_ONLY` | 帶管理金鑰呼叫住戶專用操作，或帶管理金鑰登記標籤 | 此操作僅限住戶使用。 |
| 403 | `ADMIN_ONLY` | 帶擁有者金鑰呼叫管理員專用操作 | 此操作僅限管理員使用。 |
| 403 | `NOT_ITEM_OWNER` | 住戶操作其他住戶的物品 | 您無權操作此物品。 |
| 403 | `HISTORY_FORBIDDEN` | 訪客以狀態 `taken`、`cleared` 篩選看板；`status` 重複提供時，只要任一個值是 `taken` 或 `cleared` 即是（2.6.6） | 取走與清理紀錄只有物品主人與管理員可以查看。 |
| 403 | `PHOTO_FORBIDDEN` | 查看者沒有讀取該照片的權限（2.6.5，不透露照片是否存在） | 您沒有權限查看此照片。 |
| 404 | `ITEM_NOT_FOUND` | 指定的物品不存在 | 找不到指定的物品。 |
| 404 | `PHOTO_NOT_FOUND` | 照片不存在、沒有上傳或已被刪除（2.6.5） | 找不到指定的照片。 |
| 404 | `RESOURCE_NOT_FOUND` | 請求的 API 路徑不存在（路由層級；不取代資源層級的 `ITEM_NOT_FOUND`、`PHOTO_NOT_FOUND`） | 找不到指定的 API。 |
| 405 | `METHOD_NOT_ALLOWED` | 路徑存在，但不支援該 HTTP Method；附 `Allow` 標頭 | 不支援此請求方法。 |
| 409 | `LABEL_TAKEN` | 標籤經正規化比對與既有標籤重複（BR-39） | 此標籤已被使用。如果是你的標籤，請改用「輸入既有金鑰」；否則請更換標籤。 |
| 409 | `ITEM_NOT_IN_FRIDGE` | 修正或標記取走狀態不是 `in_fridge` 的物品 | 此物品目前不在冰箱中，無法執行此操作。 |
| 413 | `REQUEST_TOO_LARGE` | 整體請求超過該 API 的容量限制（2.5.1 節） | 上傳的資料過大。 |
| 422 | `VALIDATION_FAILED` | 多項欄位驗證失敗（頂層代碼，明細見 `details`） | 部分欄位資料不符合規定。 |
| 422 | `INVALID_TEXT` | 文字欄位不符合 4.9 節規則；`reason`：`EMPTY`、`TOO_SHORT`、`TOO_LONG`、`INVALID_CHARACTERS` | 依 `reason` 與欄位產生 |
| 422 | `INVALID_PLACED_ON` | `reason`：`IN_FUTURE`（晚於今天）、`TOO_EARLY`（早於今天往前 7 天） | 放入日不可晚於今天。／放入日不可早於 7 天前。 |
| 422 | `INVALID_FOOD_TYPE` | `reason`：`MISSING`（新增時未提供）、`UNSUPPORTED`（不是 `packaged`、`cooked`、`raw` 之一；新增與修正都適用，2.6.6） | 食品類型必須是 packaged、cooked 或 raw。 |
| 422 | `FOOD_TYPE_NOT_MODIFIABLE` | 修正時帶入與目前不同、但合法的食品類型；值相同視為未修改並忽略；不合法的值回 `INVALID_FOOD_TYPE`（BR-13、2.6.6） | 食品類型不允許修改。 |
| 422 | `EXPIRY_DATE_REQUIRED` | 包裝食品未填到期日 | 包裝食品必須填寫到期日。 |
| 422 | `EXPIRY_DATE_NOT_ALLOWED` | 新增無標示食品時帶入到期日，或把無標示食品的到期日修正為不同的日期（相同視為未修正；BR-12、2.6.6） | 無標示食品不可自行設定到期日。 |
| 422 | `EXPIRY_BEFORE_PLACED_DATE` | 到期日早於放入日 | 到期日不可早於放入日。 |
| 422 | `EXPIRED_ITEM_EXTENSION_NOT_ALLOWED` | 已過期的包裝食品修正為晚於原到期日的日期（BR-11） | 已過期的物品不可延後到期日。 |
| 422 | `INVALID_EXPIRY_DATE` | 包裝食品到期日晚於今天加 3 年（基準為今天，不是放入日；BR-11） | 到期日不得晚於今天起三年後。 |
| 422 | `INVALID_MAX_STORAGE_DAYS` | 最長存放天數不是 1～365 的整數 | 最長存放天數必須是 1 至 365 的整數。 |
| 422 | `INVALID_IMAGE` | 照片格式或實際檔案內容不是 JPEG 或 PNG、檔案為 0 byte、無法解碼，或尺寸超過上限（4.13 節） | 圖片格式或內容不符合規定。 |
| 422 | `IMAGE_TOO_LARGE` | 單張上傳的照片超過 5,242,880 bytes（5 MiB） | 圖片大小不可超過 5 MiB。 |
| 422 | `TOO_MANY_IMAGES` | 同一種照片超過一張 | 每種照片只能上傳一張。 |
| 429 | `USER_DAILY_LIMIT` | 個人每日辨識上限 | 已達個人每日辨識次數上限。 |
| 429 | `GLOBAL_DAILY_LIMIT` | 全系統每日辨識上限 | 系統今日辨識次數已達上限，請明天再試。 |
| 429 | `USER_MINUTE_LIMIT` | 個人每分鐘辨識上限 | 短時間內辨識次數過多，請稍後再試。 |
| 500 | `INTERNAL_SERVER_ERROR` | 未預期的伺服器錯誤 | 系統發生錯誤，請稍後再試。 |

`INVALID_TEXT` 依 4.9 節的處理順序判斷，同一欄位違反多項時只回報第一項：NFC 正規化與去除前後空白 → `EMPTY` → `TOO_SHORT` → `TOO_LONG` → `INVALID_CHARACTERS`。備註是選填欄位，空字串或只有空白表示沒有備註（修正時為清除備註），不回 `EMPTY`。

#### 2.5.4 判斷順序

多種錯誤同時發生時，依下列順序檢查，回報第一個不通過的步驟（第 8 步可一次回報多項）：

| 順序 | 檢查 | HTTP | 代碼 |
|:-:|---|:-:|---|
| 1 | 是否同時附兩種金鑰，或同一種金鑰 Header 重複 | 400 | `CONFLICTING_CREDENTIALS` |
| 2 | 已附的金鑰是否有效 | 401 | `INVALID_KEY` |
| 3 | 身分與操作權限 | 403 | `KEY_REQUIRED`、`ALREADY_REGISTERED`、`RESIDENT_ONLY`、`ADMIN_ONLY`、`HISTORY_FORBIDDEN` |
| 4 | 請求結構、必要欄位、日期解析、ID 格式 | 400 | 發現錯誤即停止；內部順序見 2.6.6 |
| 5 | 指定物品是否存在 | 404 | `ITEM_NOT_FOUND` |
| 6 | 是否為物品主人 | 403 | `NOT_ITEM_OWNER` |
| 7 | 物品是否在冰箱中 | 409 | `ITEM_NOT_IN_FRIDGE` |
| 8 | 業務規則與欄位驗證 | 422 | 可一次回報多項 |
| 9 | 唯一性 | 409 | `LABEL_TAKEN` |
| 10 | 辨識次數限制 | 429 | 個人每日 → 全系統每日 → 個人每分鐘 |

- 路由層級的錯誤（404 `RESOURCE_NOT_FOUND`、405 `METHOD_NOT_ALLOWED`）在第 1 步之前判斷，因為尚未對應到任何 API。路徑結尾多了 `/`（例如 `/items/`）視為未定義的路徑，回 404，不自動轉址；路徑符合但參數不合法（例如 `/items/abc`）屬於該 API 的格式錯誤，依第 4 步回 400。MVP 前端與 API 同源部署，不需要 CORS；應用程式路由不提供 `HEAD`、`OPTIONS`，回 405。這是應用程式路由的行為，不代表所有基礎設施都必須拒絕 `OPTIONS`，反向代理或部署平台可能自行處理部分請求，不在本規格範圍內。
- 第 3 步的權限判斷不依賴物品或資料是否存在。例如訪客以 `status=taken` 篩選直接回 `HISTORY_FORBIDDEN`，訪客送出 `status=taken&status=cleared` 也先回 `HISTORY_FORBIDDEN`，而不是第 4 步的重複參數錯誤（2.6.6）；管理金鑰呼叫住戶專用 API 直接回 `RESIDENT_ONLY`，不查物品。
- 第 5～7 步只適用於操作特定物品的 API（`PATCH /items/{itemId}`、`POST /takeouts`；`POST /takeouts` 的物品由 body 的 `item_id` 指定）。讀取照片 API 有自己的判斷順序（2.6.5）。新增物品沒有既有狀態，直接進入第 8 步。批次清理 `POST /clearances` 不檢查物品主人；個別物品不存在、不在冰箱中或不可清理時列入略過清單（2.5.5），不中斷整個請求。
- 修正已取走的物品時，即使名稱也不合法，仍先回 409 `ITEM_NOT_IN_FRIDGE`，不再驗證名稱。
- 第 9 步只適用於有唯一性限制的操作，目前只有登記標籤（`POST /residents`），其他 API 不執行。唯一性在文字驗證（第 8 步）通過後才檢查：標籤含表情符號等不允許的字元回 422 `INVALID_TEXT`；格式合法但已被使用才回 409 `LABEL_TAKEN`。
- 資料庫仍須對正規化後的標籤（NFC、去除前後空白、英文字母轉小寫）設唯一性約束；兩個同時登記相同標籤的請求，即使都通過第 9 步的檢查，也只有一個能寫入成功，另一個回 409 `LABEL_TAKEN`（NFR-07）。

**辨識 API（`POST /recognitions`）的流程**：

1. 檢查金鑰與身分（第 1～3 步）。
2. 檢查必要欄位與請求格式。
3. 驗證照片數量、格式、實際內容與大小，並移除中繼資料、重新編碼（422；4.13 節）。
4. 檢查個人每日上限。
5. 檢查全系統每日上限。
6. 檢查個人每分鐘上限。
7. 以原子操作確認額度並將計數加一（4.11 節）；第 4～7 步不可拆成先檢查、稍後才增加。
8. 呼叫辨識服務。

照片驗證失敗不計次；通過驗證並取得額度後，辨識服務失敗或逾時仍計入一次（BR-34）。

#### 2.5.5 批次清理的回應

批次清理採部分成功設計。請求本身合法時一律回 200，即使所有物品都被略過：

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
| `ITEM_NOT_FOUND` | 查無指定的物品 |
| `ITEM_NOT_IN_FRIDGE` | 物品已被取走或已清理（含同時送出時被住戶先取走，BR-29） |
| `ITEM_NOT_CLEARABLE` | 物品未過期，且尚未達管理清理期限 |

**交易與順序**：整個批次在同一個資料庫交易中處理，鎖定與清理的順序如下：

1. 先把 `item_ids` 排序，依遞增順序取得物品列鎖，讓同時處理重疊物品的批次以相同順序鎖定，避免死結。
2. 所有物品的鎖定與清理都在同一個交易中。
3. 鎖定後才判斷物品是否存在、狀態與是否可清理，並執行條件式清理。
4. 輸出依原始 `item_ids` 的順序，不依鎖定順序。

預期的略過結果（`ITEM_NOT_FOUND`、`ITEM_NOT_IN_FRIDGE`、`ITEM_NOT_CLEARABLE`，含條件式更新 0 筆）不是錯誤，不回滾；只有資料庫故障或未預期的例外才整批回滾，回 500 `INTERNAL_SERVER_ERROR`，此時沒有任何物品被清理。`succeeded` 與 `skipped` 是分開的陣列，各自依 `item_ids` 的原始相對順序排列，不合併排序。例如輸入 `[12, 13, 14, 15]`：

```json
{
  "succeeded": [12, 15],
  "skipped": [
    { "item_id": 13, "code": "ITEM_NOT_IN_FRIDGE", "message": "此物品目前不在冰箱中，無法清理。" },
    { "item_id": 14, "code": "ITEM_NOT_CLEARABLE", "message": "此物品尚未達到清理條件。" }
  ]
}
```

物品 ID 使用資料模型的整數（`long`）。整個請求不合法時不進入批次處理，回應一般錯誤：金鑰或身分錯誤（401／403）、物品清單為空、重複或超過 50 個、`item_ids` 不是陣列或含無效的物品 ID（400 `INVALID_ITEM_ID`，2.6.2）、清理者名稱不合法（422 `INVALID_TEXT`）。

#### 2.5.6 前端的錯誤處理補充

- 413、502、503 或網路中斷時，回應可能不是 JSON。前端無法解析錯誤內容時，依 HTTP 狀態碼顯示通用訊息，並依 BR-32 不清除金鑰。
- 422 依 `details` 在對應欄位顯示訊息，保留使用者已輸入的資料。
- 409 `LABEL_TAKEN` 時保留其他已輸入的資料，提示更換標籤，並提供「輸入既有金鑰」入口（2.1 節）。
- 429 依 2.4 節前端處理第 6 點，以 `retry_at` 顯示可再次辨識的時間；`USER_MINUTE_LIMIT` 另附 `Retry-After` 標頭（秒）。

### 2.6 API 介面約定

本節與 2.5 節共同作為 `docs/02-api-design.md` 與 `docs/03-openapi.yaml` 的依據。

**API 前綴**：所有 API 都放在 `/api/v1` 之下。OpenAPI 以 `servers: - url: /api/v1` 表示，各 Path 不重複寫前綴；本文件、`spec/features/` 與第 8 節的 API 路徑也一律省略前綴（例如 `/items` 即 `/api/v1/items`）。日後實作時，前端 API Base URL、FastAPI Router Prefix 與測試案例都依此設定。

#### 2.6.1 金鑰的傳送方式

| Header | 用途 |
|---|---|
| `X-Owner-Key` | 擁有者金鑰（住戶） |
| `X-Admin-Key` | 管理金鑰（管理員） |

- Header 名稱依 HTTP 規定不分大小寫，文件一律使用上表的寫法。
- 金鑰只能放在上述 Header；不得放在 URL、Query Parameter 或一般請求 Body。只透過 HTTPS 傳輸（NFR-03）。
- Header 的值為空字串或只有空白時，視為**未提供**。因此兩個 Header 同時存在、但其中一個是空白時，不構成 `CONFLICTING_CREDENTIALS`；兩個都有非空白值才構成衝突。

| Header 狀況 | 結果 |
|---|---|
| 沒有金鑰 Header | 依訪客或 API 的身分要求處理 |
| 一個 `X-Owner-Key` | 正常驗證 |
| 一個 `X-Admin-Key` | 正常驗證 |
| 同時提供兩種金鑰 | 400 `CONFLICTING_CREDENTIALS` |
| 同一種金鑰 Header 重複提供（例如兩個 `X-Owner-Key`，值相同或不同皆是） | 400 `CONFLICTING_CREDENTIALS` |
| 金鑰 Header 的值為空白 | 視為未提供；只有非空白的值才計入上面兩列的判斷 |

HTTP Header 可能在反向代理或 ASGI 層被合併（例如合併成以逗號分隔的單一值），因此後端必須檢查原始的 Header 清單，不能只用一般的單值讀取；部署時也要確認代理伺服器不會在到達應用程式前，把重複的金鑰 Header 合併成無法辨識的形式。擁有者金鑰與管理金鑰都只由 Base64URL 字元組成、不含逗號，因此含逗號的值也視為重複提供。
- 錯誤回應與伺服器日誌都不得記錄金鑰明文。

#### 2.6.2 請求格式

| API | Content-Type | 說明 |
|---|---|---|
| `POST /recognitions` | `multipart/form-data` | 檔案欄位 `photo` |
| `POST /items` | `multipart/form-data` | 檔案欄位 `item_photo`（必填）、`location_photo`（選填）；其他欄位為文字值：`name`、`food_type`、`placed_on`、`expires_on`、`label_expires_on`、`remark` |
| `PATCH /items/{itemId}` | `application/json` | 不包含照片更新，因此使用 JSON；欄位 `name`、`remark`、`expires_on`（另見 BR-13 的忽略與拒絕規則） |
| `POST /takeouts` | `application/json` | `{ "item_id": 123 }` |
| `POST /clearances` | `application/json` | `{ "item_ids": [101, 102], "cleared_by": "舍監王小姐" }` |
| `PATCH /settings` | `application/json` | `{ "max_storage_days": 14, "updated_by": "舍監王小姐" }` |
| `POST /residents` | `application/json` | `{ "label": "305-小林" }` |
| `GET` 類 API | — | 看板的篩選條件為 Query Parameter：`freshness`、`owner_label`、`status`、`clearable` |

`POST /items` 的 multipart 範例：

```
name=鮮奶
food_type=packaged
placed_on=2026-11-26
expires_on=2026-12-31
label_expires_on=2026-12-31
remark=左邊那瓶
item_photo=<binary>
location_photo=<binary>
```

**欄位沒帶、空字串與 null**：

| 情況 | 處理 |
|---|---|
| 欄位沒帶 | 依該欄位是否必填決定：必填回 400 `MISSING_REQUIRED_FIELD`（例外見 2.5.1）；選填則不處理；`PATCH` 中沒帶的欄位不變更 |
| 欄位為空字串 | 依該欄位的空字串規則處理：必填文字回 422 `INVALID_TEXT`（`reason` 為 `EMPTY`）；`PATCH` 的 `remark` 為空字串代表清除既有備註 |
| 欄位為 `null`（JSON） | 若該欄位不允許 `null`，回 400 `INVALID_PARAMETER`。MVP 中所有可寫入的欄位都不接受 `null`；清除備註請送空字串 |

**請求結構錯誤（400）與業務驗證錯誤（422）的分界**：

| 情況 | HTTP | 代碼 |
|---|:-:|---|
| 要求 JSON 的 API 完全沒有 Body、JSON 無法解析，或 JSON 不是物件（例如陣列）；要求 multipart 的 API 不是合法的 multipart | 400 | `INVALID_REQUEST` |
| 缺少必要欄位 | 400 | `MISSING_REQUIRED_FIELD`（例外見 2.5.1） |
| 欄位基本型別不符（例如文字欄位送數字、數字欄位送字串）、不允許的 `null`（物品 ID 欄位除外）；未定義的欄位、重複的參數（2.6.6） | 400 | `INVALID_PARAMETER` |
| 日期無法解析或不是存在的日曆日期 | 400 | `INVALID_DATE_FORMAT` |
| 物品 ID 型別或格式錯誤（見下方「有效的物品 ID」） | 400 | `INVALID_ITEM_ID` |
| 結構正確，但值違反業務規則 | 422 | 對應的業務錯誤代碼 |

**有效的物品 ID**：1 至 9223372036854775807（資料庫 `BIGINT` 的正整數範圍）之間的整數。`INVALID_ITEM_ID` 是物品 ID 欄位（`itemId`、`item_id`、`item_ids`）專屬的錯誤代碼，涵蓋「缺少」以外的型別、格式與值域錯誤，不用於其他欄位。下列情況一律回 400 `INVALID_ITEM_ID`，不是 `INVALID_PARAMETER`：

- Path 的 `itemId` 不符合 `^[1-9][0-9]*$`（例如 `abc`、`-1`、`0`、有前導零的 `007`），或超出範圍。
- `item_id` 為 `null`、不是 JSON 整數（例如 `"123"`、`1.5`、`1.0`），或為 0、負數、超出範圍。
- `item_ids` 為 `null`、不是陣列，或任一元素不符合上述條件。

必填的 ID 欄位**完全缺少**時，與其他必填欄位相同回 400 `MISSING_REQUIRED_FIELD`；欄位存在但為 `null` 時回 400 `INVALID_ITEM_ID`。

格式有效但系統中沒有該物品時，依各 API 處理：`PATCH /items/{itemId}`、`POST /takeouts`、照片 API 回 404 `ITEM_NOT_FOUND`；`POST /clearances` 列入略過清單。

**文字欄位的型別驗證與文字規則分開**（以 `updated_by` 為例，其他文字欄位相同）：

| 輸入 | HTTP | 代碼 |
|---|:-:|---|
| 欄位不存在 | 400 | `MISSING_REQUIRED_FIELD` |
| `"updated_by": 123` | 400 | `INVALID_PARAMETER` |
| `"updated_by": ""` | 422 | `INVALID_TEXT`（`reason: EMPTY`） |
| `"updated_by": "   "` | 422 | `INVALID_TEXT`（`reason: EMPTY`） |

- Body 為空物件 `{}` 是合法的 JSON 物件，依各 API 的規則處理（例如 `PATCH /items/{itemId}` 不修改任何資料）；與完全沒有 Body 不同。
- `max_storage_days` 在結構上只要求是 JSON 數字；是否為整數、是否在 1～365 屬於業務規則，因此 `1.5`、`0`、`366` 回 422 `INVALID_MAX_STORAGE_DAYS`，`"abc"` 回 400 `INVALID_PARAMETER`。數值等於整數時視為整數，例如 `30.0` 等同 `30`。
- `food_type` 在請求中結構上只要求是字串；是否為 `packaged`、`cooked`、`raw` 之一屬於業務規則（422 `INVALID_FOOD_TYPE`，`reason: UNSUPPORTED`），判斷順序見 2.6.6。

**個別 API 的補充**：

- `PATCH /items/{itemId}`：所有欄位皆為選填，未提供的欄位維持原值。Body 為空物件 `{}` 時不修改任何資料（最後修改時間也不更新，BR-30），回 200 與該物品目前的完整 `Item`；金鑰、身分、物品存在、物品主人與物品狀態仍依 2.5.4 節檢查（例如對已取走的物品送 `{}` 仍回 409 `ITEM_NOT_IN_FRIDGE`）。
- `PATCH /settings`：`max_storage_days` 與 `updated_by` 皆為必填（BR-05），缺少任一欄位回 400 `MISSING_REQUIRED_FIELD`；欄位存在但值不符合規則時，分別回 422 `INVALID_MAX_STORAGE_DAYS`、422 `INVALID_TEXT`。
- `POST /items` 的 `label_expires_on`：與其他日期欄位相同，格式錯誤或不是存在的日曆日期回 400 `INVALID_DATE_FORMAT`。

#### 2.6.3 成功回應

| API | HTTP | 回應內容 |
|---|:-:|---|
| `POST /residents` | 201 | `{ "id": 7, "label": "305-小林", "owner_key": "…" }`（`owner_key` 只在這裡出現一次，BR-02） |
| `POST /recognitions` | 200 | 辨識草稿：`suggested_name`、`label_expires_on`、`date_detected`、`recognition_failed`（4.6 節） |
| `POST /items` | 201 | 新建立的物品（`Item`）；不設定 `Location` 標頭，因為沒有單筆物品查詢 API |
| `GET /items` | 200 | `{ "max_storage_days": 30, "items": [Item] }` |
| `PATCH /items/{itemId}` | 200 | 更新後的物品（`Item`） |
| `GET /items/{itemId}/photos/{kind}` | 200 | 照片的二進位資料（2.6.5） |
| `POST /takeouts` | 200 | 更新後的物品（`Item`，狀態 `taken`） |
| `GET /reminders` | 200 | `{ "items": [Item] }` |
| `POST /clearances` | 200 | `{ "succeeded": [ … ], "skipped": [ … ] }`（2.5.5） |
| `PATCH /settings` | 200 | 更新後的冰箱設定（`FridgeSetting`） |
| `GET /settings` | 200 | 目前的冰箱設定（`FridgeSetting`：`max_storage_days`、`updated_at`、`updated_by`） |

`POST /takeouts` 與 `POST /clearances` 是「處理請求」的資源：取走與清理的結果記錄在物品本身（`taken_at`、`cleared_at`、`cleared_by`），不另外保存可查詢的取走或清理紀錄，因此回 200 而不是 201。

**物品物件（`Item`）**：看板、提醒清單、新增、修正、取走的回應都使用同一個 `Item` Schema，不另外定義看板或提醒清單專用的物品格式，避免欄位名稱、型別或新增欄位在不同 API 之間不一致。

| 類別 | 欄位 | 規則 |
|---|---|---|
| 一定回傳 | `id`、`name`、`food_type`、`owner_label`、`placed_on`、`expires_on`、`expiry_source`、`management_expired_on`、`status` | 所有物品都有值。`management_expired_on` 是新增時以放入日加上**當時**的最長存放天數算好並儲存的值，之後不再改變（BR-22），已取走、已清理的物品也有值；前端不可用目前的 `max_storage_days` 自行重算 |
| 一定出現、可為 `null` | `freshness`、`management_status`、`days_left` | 查詢時依 4.4 節計算；`in_fridge` 的物品有值（`management_status` 在未接近期限時為 `null`）；`taken`、`cleared` 的物品三者皆為 `null`（BR-26） |
| 可省略 | `item_photo`、`location_photo`、`remark`、`taken_at`、`cleared_at`、`cleared_by` | 沒有這項資料、或查看者沒有權限時省略（BR-23） |
| 不回傳 | `owner_id`、`remind_from`、`created_at`、`updated_at`、照片的儲存位置 | 只在內部用於計算、排序或存取；分別以 `owner_label` 與照片 API 路徑（2.6.4）表示 |

- **省略與 `null` 的分工**：沒有資料或沒有權限時**省略**欄位；欄位存在但不適用時給 **`null`**。例如 `freshness: null` 代表物品已不在冰箱中，而不是沒有權限查看。
- `food_type`、`status`、`expiry_source`、`freshness`、`management_status` 以 `enum` 列出合法值。OpenAPI 3.1 中可為 `null` 的欄位寫成 `type: [string, "null"]`（或 `[integer, "null"]`），不使用 3.0 的 `nullable: true`。
- 已取走或已清理的物品：

  ```json
  { "id": 123, "status": "taken", "freshness": null, "management_status": null, "days_left": null }
  ```

  `status` 為 `cleared` 時相同。提醒清單只會出現已清理的物品（168 小時內），已取走的物品不列入（BR-17）；看板以狀態篩選時兩者都可能出現。

**同一個 Schema 不代表所有 API 都回傳所有欄位**：Schema 定義的是欄位可能出現的結構，實際回應仍依查看者套用 BR-23。後端以同一個序列化函式、依查看者產生 `Item`：

| API | 查看者 | 受限欄位（位置照片、備註、取走／清理紀錄） |
|---|---|---|
| `GET /items` | 訪客 | 全部省略 |
| `GET /items` | 住戶 | 只有自己的物品回傳 |
| `GET /items` | 管理員 | 全部回傳 |
| `GET /reminders` | 主人 | 回傳（清單只含自己的物品） |
| `POST /items`、`PATCH /items/{itemId}`、`POST /takeouts` | 主人 | 回傳（這些操作只能由主人執行） |

**伺服器計算的欄位不得由前端決定**：`expiry_source`、`remind_from`、`management_expired_on`、`freshness`、`management_status`、`days_left`、`status`、`owner_label`、`taken_at`、`cleared_at`、`cleared_by` 都由伺服器依資料與業務規則產生；主人由 `X-Owner-Key` 判定。這些欄位若出現在 `POST /items` 或 `PATCH /items/{itemId}` 的請求中一律忽略，不影響結果（與 BR-13 忽略不可修改欄位的方式一致）。到期日來源只依 `label_expires_on` 與 `expires_on` 的比對決定（BR-35）；無標示食品帶 `expires_on` 仍依 BR-12 拒絕。

**看板不分頁**：MVP 一套系統只管一台冰箱（第 9 節），在冰箱中的物品數量受冰箱實體容量限制，已取走、已清理的物品則只有主人與管理員能以狀態篩選查詢，一次回傳全部結果即可。日後支援多台冰箱或歷史紀錄變多時，再加入分頁。

#### 2.6.4 照片欄位

看板、提醒清單與物品回應中的 `item_photo`、`location_photo` 是**含 `/api/v1` 前綴的照片 API 完整路徑**，前端可直接用來讀取；不是照片的二進位資料，也不是公開的儲存網址：

```json
{
  "id": 123,
  "item_photo": "/api/v1/items/123/photos/item",
  "location_photo": "/api/v1/items/123/photos/location"
}
```

照片欄位只在「照片存在，而且查看者有權限讀取」時出現；沒有權限、沒有上傳或已被刪除（BR-36）時省略該欄位，不提供已刪除照片的任何可用識別資訊。

#### 2.6.5 讀取照片（`GET /items/{itemId}/photos/{kind}`）

`kind` 只允許 `item`（物品照片）與 `location`（位置照片），其他值回 400 `INVALID_PARAMETER`。

**可讀取的身分**（BR-23）：

| 照片 | 物品狀態 | 訪客 | 主人 | 其他住戶 | 管理員 |
|---|---|:-:|:-:|:-:|:-:|
| 物品照片 | `in_fridge` | ✓ | ✓ | ✓ | ✓ |
| 物品照片 | `taken`、`cleared` | | ✓ | | ✓ |
| 位置照片 | 任何狀態 | | ✓ | | ✓ |

**判斷順序**：

1. 金鑰檢查（2.5.4 第 1～2 步）。
2. 依路徑由左到右檢查：`itemId` 不是有效的物品 ID（2.6.2）：400 `INVALID_ITEM_ID`；`kind` 不合法：400 `INVALID_PARAMETER`。兩者都不合法時（例如 `/items/abc/photos/receipt`）先回報 `INVALID_ITEM_ID`。
3. 物品不存在：404 `ITEM_NOT_FOUND`。
4. 查看者沒有讀取權限：403 `PHOTO_FORBIDDEN`。權限只依身分、照片種類與物品狀態判斷，**不看照片是否存在**，因此不會透過錯誤透露照片是否存在。
5. 照片不存在、沒有上傳或已被刪除：404 `PHOTO_NOT_FOUND`。

物品 ID 是否存在可以由 404 `ITEM_NOT_FOUND` 與 403 的差異推測（`PATCH /items/{itemId}` 的 `NOT_ITEM_OWNER` 亦同）。看板本來就公開冰箱中的物品，物品 ID 不屬於機密，MVP 接受；照片內容與已取走、已清理物品的資料仍受權限保護。照片清理作業刪除照片後，取圖 API 立即回 404。

**成功回應**：直接回傳圖片的二進位資料，不是 JSON；`Content-Type` 依實際格式為 `image/jpeg` 或 `image/png`；所有照片回應都使用 `Cache-Control: no-store`，避免瀏覽器或代理快取造成照片外洩，也避免照片被刪除或可見範圍改變後仍被快取使用。

- `Cache-Control: no-store` 是 HTTP 層級的主要控制；前端 `fetch` 另設 `cache: "no-store"` 作為額外保險，兩者不互相取代。
- CDN、反向代理等中介快取也必須遵守不快取的設定；若前端使用 Service Worker，不得把照片存入 Cache Storage。
- 不快取不代表已經顯示的圖片會自動消失：例如頁面已載入照片後物品被取走，畫面上的圖片不會因伺服器狀態改變而消失。MVP 不做即時推播，使用者重新整理或重新查詢時，前端依新的看板資料重新判斷，並清除不再允許顯示的圖片。

**前端讀取方式**：所有照片一律以 `fetch` 讀取（設定 `cache: "no-store"`），轉成 Blob 後以 `URL.createObjectURL` 產生 Blob URL 顯示；不直接使用 `<img src>` 指向照片 API。前端保存了金鑰時，即使讀取公開的物品照片也附上 `X-Owner-Key` 或 `X-Admin-Key`，使身分判斷與其他 API 一致（金鑰已無效時收到 401，依 BR-32 處理）；訪客則不附 Header。理由：

- 只有一套讀取、錯誤處理（401／403／404 統一處理，例如照片已刪除時顯示預設圖）與快取策略。
- 前端不必自行判斷照片是否公開，避免和 BR-23 的判斷重複，物品被取走後可見範圍改變時也不會出錯。
- 看板縮圖較多時，只讀取畫面上可見的照片（延遲載入），並限制同時進行的請求數量。

- 圖片不再使用、元件卸載或替換照片時，呼叫 `URL.revokeObjectURL` 釋放 Blob URL，避免長時間占用記憶體。
- Blob URL 只在目前的瀏覽器執行環境有效，不得存入資料庫，也不是 API 回傳的正式照片路徑；正式路徑只有 2.6.4 的照片 API 路徑。

#### 2.6.6 請求驗證的細節與優先順序

錯誤代碼不能只由框架的自動驗證決定；後端以統一的錯誤轉換層，依本節與 2.5 節產生錯誤回應。

**400 的內部順序**（2.5.4 第 4 步；發現錯誤即停止，只回報第一項）：

1. 請求無法解析 → `INVALID_REQUEST`：Content-Type 不符（見下方「Content-Type」）；沒有 Body；multipart 不合法、文字欄位或欄位名稱不是合法的 UTF-8、文字欄位宣告 `utf-8` 以外的 `charset` 或含未配對的 surrogate；JSON Body 違反下方「JSON Body 的合法性」第 1～5 步，或不是物件；Query 字串解碼後不是合法的 UTF-8。
2. 重複的參數（JSON 重複的鍵、重複的 Query 參數、multipart 重複的文字欄位）→ `INVALID_PARAMETER`。重複的照片欄位除外，屬於 422 `TOO_MANY_IMAGES`。
3. 未定義的欄位（Body、multipart 或 Query）→ `INVALID_PARAMETER`；明確規定忽略的欄位不算。
4. 缺少無條件必填的欄位 → `MISSING_REQUIRED_FIELD`。
5. 欄位型別與格式，依 2.6.2 節表中列出的欄位順序逐一檢查（Path 參數依路徑由左到右）：基本型別或 `null` → `INVALID_PARAMETER`；檔案欄位以文字值送出、文字欄位以檔案形式送出 → `INVALID_PARAMETER`；物品 ID → `INVALID_ITEM_ID`；日期 → `INVALID_DATE_FORMAT`；看板篩選值 → `INVALID_PARAMETER`。
6. 批次清理的清單規則：`EMPTY_ITEM_LIST` → `TOO_MANY_ITEMS` → `DUPLICATE_ITEM_ID`。

這個順序與解析器實際的處理方式一致：先解析出「欄位名稱 → 值」的對應（重複在這一步發現），再以欄位名稱與 API 的定義比對（多出的欄位與缺少的欄位是同一次比對的結果），最後才逐一檢查欄位的值。重複排在最前，因為欄位重複時無法確定它的值；未定義的欄位排在缺少必填之前，因為最常見的原因是拼錯欄位名稱，例如送 `{"itme_id": 5}` 時回報「`itme_id` 未定義」比回報「缺少 `item_id`」更能指出問題。看板的歷史紀錄權限檢查仍在這些步驟之前（見下方「看板的歷史紀錄權限檢查先於 Query 驗證」）。

**Content-Type**（在 2.5.4 第 1～3 步之後、解析 Body 之前檢查）：

| API | 規則 | 不符時 |
|---|---|---|
| `POST /residents`、`PATCH /items/{itemId}`、`POST /takeouts`、`POST /clearances`、`PATCH /settings` | Content-Type 必須是 `application/json`；可帶 `charset`，只接受 `utf-8`（不分大小寫） | Content-Type 缺少、不是 `application/json`，或 `charset` 不是 `utf-8`：400 `INVALID_REQUEST`（不使用 415） |
| `POST /recognitions`、`POST /items` | Content-Type 必須是 `multipart/form-data`，且帶 `boundary` | 400 `INVALID_REQUEST` |
| `GET` 類 API | 不使用 Body | 請求帶了 Body 或 Content-Type 時忽略，不回錯誤；HTTP 對 GET 的 Body 沒有定義語意，部分客戶端或代理會自行加上 |

媒體類型的比較不分大小寫。框架預設不檢查 Content-Type（實測 Starlette 收到 `text/plain` 或沒有 Content-Type 時仍照常讀取 Body），因此由後端自行檢查。

格式檢查不看食品類型：例如無標示食品帶了格式錯誤的 `expires_on` 或 `label_expires_on`，先回 400 `INVALID_DATE_FORMAT`，不會進入 422 的判斷。

**欄位的處理方式**：

| 情況 | 處理 |
|---|---|
| 明確規定忽略的欄位：`POST /items`、`PATCH /items/{itemId}` 中的伺服器計算欄位（2.6.3）；`PATCH /items/{itemId}` 中的 `placed_on`、`item_photo`、`location_photo`、`status`（BR-13）；`POST /items` 中無標示食品帶的 `label_expires_on` | 忽略，不影響結果 |
| API 未定義、也未規定忽略的欄位（Body、multipart 或 Query） | 400 `INVALID_PARAMETER`；避免拼錯欄位名稱時請求看似成功、實際卻沒有更新 |
| 同一個 Query 參數重複，例如 `?status=taken&status=cleared` | 400 `INVALID_PARAMETER` |
| JSON 中重複的鍵、multipart 中重複的文字欄位（例如兩個 `name` 或 `remark`） | 400 `INVALID_PARAMETER` |
| multipart 中重複的照片欄位（`item_photo`、`location_photo`、`photo`） | 422 `TOO_MANY_IMAGES`（BR-09） |
| multipart 的檔案欄位以文字值送出，或文字欄位以檔案形式送出（帶 `filename`） | 400 `INVALID_PARAMETER` |
| multipart 的檔案為 0 byte | 422 `INVALID_IMAGE` |

框架的一般參數解析在參數重複時通常只取其中一個值，因此重複檢查必須讀取所有值（例如 Query 的 `getlist()`）。

**JSON 重複的鍵**：JSON 物件的欄位名稱必須唯一；允許重複時，常見的解析器（例如 Python 標準的 `json.loads()`）會默默保留最後一個值，造成前後端對實際資料的理解不同。因此解析時必須偵測重複的鍵（例如以 `object_pairs_hook`），回 400 `INVALID_PARAMETER`；巢狀的 JSON 物件也要檢查，不只檢查最外層。

**multipart 文字欄位的編碼**（適用於 `POST /recognitions` 與 `POST /items`）：傳輸或編碼層的錯誤在欄位驗證之前統一拒絕，不讓同一個 UTF-8 問題因欄位不同而產生不同的錯誤代碼。

1. 文字欄位不得以檔案形式傳送。若文字欄位的 `Content-Disposition` 包含 `filename` 參數，回 400 `INVALID_PARAMETER`。
2. 檔案欄位不得以文字值傳送；違反時回 400 `INVALID_PARAMETER`。
3. multipart 文字欄位一律使用 UTF-8 編碼。
4. 文字欄位未提供 `charset` 時，預設使用 UTF-8；若有提供 `charset`，只接受 `utf-8`，不區分大小寫。其他值（包含 `utf8`、`utf-16`）回 400 `INVALID_REQUEST`，讓規則單純且可預測。
5. 文字欄位內容必須以嚴格 UTF-8 解碼，不得使用替換字元、忽略錯誤或改用其他編碼（例如 latin-1）；解碼失敗或包含未配對的 surrogate 時，回 400 `INVALID_REQUEST`。
6. 上述文字編碼規則適用於 `POST /recognitions` 與 `POST /items` 的所有 multipart 文字欄位，不適用於檔案欄位。

補充：

- multipart 的欄位名稱也必須是合法的 UTF-8，否則回 400 `INVALID_REQUEST`。
- 檔案欄位維持原始位元組，不進行 UTF-8 解碼；檔名不被使用（儲存位置由伺服器產生），因此也不驗證檔名的編碼。
- 欄位種類依 API 的定義判斷，不依是否帶 `filename`：`item_photo`、`location_photo`、`photo` 是檔案欄位，其他是文字欄位。各 part 的處理方式：

  | part | UTF-8 解碼 | 結果 |
  |---|---|---|
  | 檔案欄位，帶 `filename` | 不解碼 | 正常，交給照片處理（4.13 節） |
  | 檔案欄位，不帶 `filename`（以文字值送出） | 不解碼 | 400 `INVALID_PARAMETER`（第 2 點） |
  | 文字欄位或未定義的欄位，不帶 `filename` | 嚴格解碼 | 解碼失敗、`charset` 不符或含未配對的 surrogate → 400 `INVALID_REQUEST`；通過後才檢查是否未定義與欄位規則 |
  | 文字欄位，帶 `filename`（以檔案形式送出） | 不解碼 | 400 `INVALID_PARAMETER`（第 1 點） |
  | 未定義的欄位，帶 `filename` | 不解碼 | 400 `INVALID_PARAMETER`（未定義的欄位） |

  編碼錯誤（`INVALID_REQUEST`）屬於 400 內部順序第 1 步，第 1、2 點屬於第 5 步的型別檢查。
- 通過編碼檢查後，才依各欄位既有的格式及業務驗證規則處理。

part 的 `Content-Disposition` 帶 `filename` 參數者為檔案欄位，否則為文字欄位。編碼檢查涵蓋所有文字欄位，包含未定義的欄位，因為 `INVALID_REQUEST` 優先於未定義欄位的 `INVALID_PARAMETER`。

| 情況 | HTTP | 錯誤代碼 |
|---|:-:|---|
| 文字欄位是合法的 UTF-8 | 繼續驗證 | — |
| 文字欄位含非法 UTF-8 位元組（含被編碼成位元組的 surrogate） | 400 | `INVALID_REQUEST` |
| 文字欄位解碼後含未配對的 surrogate | 400 | `INVALID_REQUEST` |
| 文字欄位宣告 `utf-8` 以外的 `charset` | 400 | `INVALID_REQUEST` |
| 欄位名稱不是合法的 UTF-8 | 400 | `INVALID_REQUEST` |
| 合法 UTF-8，但不符合欄位白名單 | 422 | `INVALID_TEXT` |
| 合法 UTF-8，但日期格式錯誤 | 400 | `INVALID_DATE_FORMAT` |
| 合法 UTF-8，但 `food_type` 不支援 | 422 | `INVALID_FOOD_TYPE`（`reason: UNSUPPORTED`） |

嚴格 UTF-8 解碼本身就會拒絕被編碼成位元組的 surrogate，所以第 5 點的 surrogate 檢查是多一層的防護，仍然保留。框架預設的表單解析結果（例如 Starlette 的 `request.form()`）已經是解碼後的字串，實測遇到非法 UTF-8 會改用 latin-1 解碼而不報錯，因此不能只檢查解碼後的字串，必須在 multipart 解析階段保留並檢查文字欄位的原始位元組。

**JSON Body 的合法性**：所有 JSON Body 依下列順序處理，發現錯誤即停止：

| 順序 | 檢查 | 不通過時 |
|:-:|---|---|
| 1 | 開頭是否為 UTF-8 BOM | 400 `INVALID_REQUEST` |
| 2 | 嚴格以 UTF-8 解碼（UTF-16、UTF-32 或非法的 UTF-8 位元組序列都會失敗） | 400 `INVALID_REQUEST` |
| 3 | 標準 JSON 語法；不允許 `NaN`、`Infinity`、`-Infinity` 等非標準常數 | 400 `INVALID_REQUEST` |
| 4 | 數值：整數超過 4,300 位十進位數字，或浮點數解析後不是有限值（例如 `1e999`） | 400 `INVALID_REQUEST` |
| 5 | Unicode 字串：物件的鍵或字串值含未配對的 surrogate（例如 `"\ud800"`） | 400 `INVALID_REQUEST` |
| 6 | 物件的重複鍵（包含巢狀物件） | 400 `INVALID_PARAMETER` |
| 7 | 進入 API 的欄位與業務驗證 | 依既有規則（`INVALID_PARAMETER`、`INVALID_ITEM_ID`、`INVALID_TEXT` 等） |

- 第 1～5 步都是 JSON 的**解析**問題（編碼、語法、數值表示、字元），回 `INVALID_REQUEST`；重複的鍵已經是可解析的 JSON 語法，但違反 ChillTag 自訂的請求規則，所以是 `INVALID_PARAMETER`。未配對的 surrogate 排在重複鍵之前，讓所有 `INVALID_REQUEST` 都優先於 `INVALID_PARAMETER`，與本節「400 的內部順序」一致。
- **整數的解析上限**：整數字面值最多 4,300 位十進位數字（不含正負號），超過回 `INVALID_REQUEST`。這是 ChillTag 自行定義的解析器資源與數值表示限制，不是 JSON 標準規定的數字，也不是欄位的業務驗證；規格與測試都固定這個數字，不依賴 Python 或其他執行環境的預設設定。沒有超過上限的整數一律先正常解析（包含超過 JavaScript 安全整數範圍的數字），再交給欄位驗證。浮點數字面值不受位數限制，只檢查解析結果是否為有限值。
- 第 4、5、6 步都在整份 JSON 解析完成後判斷，不在解析途中一發現就回報，避免巢狀物件中較早出現的問題搶先於應優先回報的錯誤。
- 正確配對的 surrogate（例如 `"\ud83d\ude00"`，即 😀）是合法的字元，正常解析；它是否符合欄位的字元規則，由欄位驗證決定。

| 測試輸入／情況 | 預期結果 |
|---|---|
| UTF-16 JSON Body | 400 `INVALID_REQUEST` |
| UTF-8 BOM | 400 `INVALID_REQUEST` |
| `{"value": NaN}`、`{"value": Infinity}`、`{"value": -Infinity}` | 400 `INVALID_REQUEST` |
| `{"value": 1e999}`、`{"value": -1e999}` | 400 `INVALID_REQUEST` |
| `{"value": 1e308}`、`{"value": 1.5}` | 正常解析 |
| `{"value": 9007199254740993}` | 正常解析為整數 |
| 4,300 位整數 | 正常解析 |
| 4,301 位整數 | 400 `INVALID_REQUEST` |
| `{"value": "\ud800"}` | 400 `INVALID_REQUEST` |
| `{"value": "\ud83d\ude00"}` | 正常解析 |
| 物件的鍵為未配對的 surrogate | 400 `INVALID_REQUEST` |
| `{"value": 1, "value": 2}`、巢狀物件的重複鍵 | 400 `INVALID_PARAMETER` |
| `{"x": {"a": 1, "a": 2}, "b": NaN}` | 400 `INVALID_REQUEST`（解析錯誤優先於重複的鍵） |
| `{"a": 1, "a": 2, "b": "\ud800"}` | 400 `INVALID_REQUEST`（未配對的 surrogate 優先於重複的鍵） |

- 這套解析規則適用於所有接受 JSON Body 的 API（`POST /residents`、`PATCH /items/{itemId}`、`POST /takeouts`、`POST /clearances`、`PATCH /settings`），包含巢狀物件；不在個別 API 分別處理。`POST /recognitions`、`POST /items` 使用 multipart，不適用。
- 錯誤的整體順序不變：金鑰、身分與權限檢查（2.5.4 第 1～3 步）仍在解析 JSON Body 之前。

**Query 參數**：

| 情況 | 結果 |
|---|---|
| 合法的 Query 參數 | 正常處理 |
| 未定義的 Query 參數 | 400 `INVALID_PARAMETER` |
| 同一個 Query 參數重複提供 | 400 `INVALID_PARAMETER`（例外見下方的歷史紀錄權限檢查） |
| Query 字串百分比解碼後不是合法的 UTF-8（例如 `owner_label=%FF305`） | 400 `INVALID_REQUEST`；不得以替換字元（U+FFFD）處理後繼續查詢 |
| 篩選值正規化後為空 | 400 `INVALID_PARAMETER` |
| 合法但查無資料的篩選值 | 200，回傳空清單 |

上述「未定義」與「重複」的規則只適用於 Query 參數與請求 Body；不適用於 Path 參數（另依各 API 的格式規則）與 HTTP Header（未使用的 Header 一律忽略；金鑰 Header 依 2.6.1）。

**看板的歷史紀錄權限檢查先於 Query 驗證**：`GET /items` 中，訪客只要任一個 `status` 值為 `taken` 或 `cleared`，就先判定為查詢歷史紀錄，回 403 `HISTORY_FORBIDDEN`（2.5.4 第 3 步）；權限檢查通過後，才檢查參數是否重複及其他格式（第 4 步）。

| 身分 | Query | 結果 |
|---|---|---|
| 訪客 | `status=taken` | 403 `HISTORY_FORBIDDEN` |
| 訪客 | `status=cleared` | 403 `HISTORY_FORBIDDEN` |
| 訪客 | `status=taken&status=cleared` | 403 `HISTORY_FORBIDDEN` |
| 訪客 | `status=in_fridge&status=taken` | 403 `HISTORY_FORBIDDEN` |
| 訪客 | `status=in_fridge&status=in_fridge` | 400 `INVALID_PARAMETER` |
| 住戶、管理員 | `status=taken&status=cleared` | 400 `INVALID_PARAMETER` |
| 住戶、管理員 | `status=in_fridge&status=in_fridge` | 400 `INVALID_PARAMETER` |

這不代表所有 Query 錯誤都延後到權限檢查之後：請求本身無法解析（例如 Query 字串的編碼無法辨識）時無法取得有效的 `status` 值，仍回 400 `INVALID_REQUEST`。權限檢查只比對完全等於 `taken` 或 `cleared` 的值。

**看板篩選值**：`freshness`、`status` 只接受文件列出的小寫值；`clearable` 只接受 `true`、`false`（不接受 `True`、`yes`、`1`）；`owner_label` 經 NFC 正規化與去除前後空白後為空時回 400 `INVALID_PARAMETER`，其他字串照常以開頭比對，查不到時回空清單（篩選值不套用標籤的字元白名單）。`freshness`、`clearable` 只適用於 `in_fridge` 的物品，與 `status=taken` 或 `cleared` 同時使用時回傳空清單（BR-24）。

**新增物品（`POST /items`）的 422 判斷**：所有項目都檢查並一次回報；同一欄位只回報第一個錯誤。

| 順序 | 欄位 | 規則 |
|:-:|---|---|
| 1 | `name`、`remark` | `INVALID_TEXT` |
| 2 | `placed_on` | `INVALID_PLACED_ON` |
| 3 | `item_photo`、`location_photo` | `TOO_MANY_IMAGES` → `INVALID_IMAGE` → `IMAGE_TOO_LARGE`（與辨識 API 相同：數量 → 格式與內容 → 大小；處理流程見 4.13 節） |
| 4 | `food_type` | 未提供 → `INVALID_FOOD_TYPE`（`MISSING`）；不是合法類型 → `INVALID_FOOD_TYPE`（`UNSUPPORTED`）。食品類型不合法時，**不檢查**第 5 步，因為無法判斷到期日規則 |
| 5a | `expires_on`（`packaged`） | 未提供 → `EXPIRY_DATE_REQUIRED`；早於放入日 → `EXPIRY_BEFORE_PLACED_DATE`（放入日本身不合法時不比較，避免以錯誤的基準日產生第二個錯誤）；晚於今天加 3 年 → `INVALID_EXPIRY_DATE`。`label_expires_on` 只用於決定到期日來源 |
| 5b | `expires_on`（`cooked`、`raw`） | 有提供 → `EXPIRY_DATE_NOT_ALLOWED`；`label_expires_on` 忽略 |

**修正物品（`PATCH /items/{itemId}`）的 422 判斷**：在 404、403、409 之後進行；到期日的規則依物品**目前的**食品類型判斷，不依請求帶入的 `food_type`。

| 欄位 | 請求內容 | 結果 |
|---|---|---|
| `name`、`remark` | 有提供 | 依 4.9 節，`INVALID_TEXT` |
| `food_type` | 沒有提供 | 不修改 |
| `food_type` | 與目前相同的合法值 | 忽略，不修改 |
| `food_type` | 其他合法值 | 422 `FOOD_TYPE_NOT_MODIFIABLE` |
| `food_type` | 不合法的值，例如 `"frozen"` | 422 `INVALID_FOOD_TYPE`（`reason: UNSUPPORTED`） |
| `expires_on`（目前為 `packaged`） | 與目前相同 | 視為未修正 |
| `expires_on`（目前為 `packaged`） | 不同的日期 | 依序檢查 `EXPIRY_BEFORE_PLACED_DATE` → `EXPIRED_ITEM_EXTENSION_NOT_ALLOWED` → `INVALID_EXPIRY_DATE`；通過則更新並改為 `manual` |
| `expires_on`（目前為 `cooked`、`raw`） | 與目前相同 | 忽略，不修改 |
| `expires_on`（目前為 `cooked`、`raw`） | 不同的日期 | 422 `EXPIRY_DATE_NOT_ALLOWED` |

`expires_on` 的判斷順序：

1. 沒有提供 `expires_on`：不修改。
2. 物品目前為 `cooked` 或 `raw`：比較傳入值與目前的 `expires_on`，相同則忽略，不同則回 422 `EXPIRY_DATE_NOT_ALLOWED`。
3. 物品目前為 `packaged`：與目前相同視為未修正；不同時才執行一般的到期日修改驗證。

上述步驟屬於業務驗證（422），在結構驗證之後進行：不論食品類型，`expires_on` 格式錯誤或不是存在的日期仍回 400 `INVALID_DATE_FORMAT`，為 `null` 仍回 400 `INVALID_PARAMETER`；不能因為物品是無標示食品，就連格式錯誤也忽略。

`INVALID_FOOD_TYPE` 表示傳入的值根本不是系統支援的食品類型；`FOOD_TYPE_NOT_MODIFIABLE` 表示傳入的是合法類型，但這個欄位不允許修改。兩者與其他欄位的 422 錯誤一起回報。

---

## 3. 使用情境

### 情境一：冰入有標示的包裝食品（亮點主流程）

小林（標籤 `305-小林`）買了一瓶鮮奶，放進交誼廳的共用冰箱。在 ChillTag 選擇「有標示的包裝食品」，用手機拍下鮮奶包裝。系統辨識出名稱「鮮奶」，並讀到包裝上的有效日期 2026-11-14，產生一份草稿；系統不保留這張照片。

小林確認內容無誤，再補拍一張放在冰箱門邊的位置照片，按下送出。前端把剛才的包裝照片重新上傳當作物品照片，並附上草稿上的日期。系統比對送出的到期日與草稿上的日期相同，記錄放入日 2026-11-07、到期日 2026-11-14（來源：包裝標示），並依包裝食品的提醒天數 3 天，算出開始提醒日為 2026-11-11；依最長存放天數 30 天，算出管理清理期限為 2026-12-07。瓶身上照宿舍規定貼著寫有 `305-小林` 的貼紙。

2026-11-11 起，小林打開 ChillTag 時，提醒清單出現「鮮奶，剩 3 天到期」。小林喝完後把物品標記為「已取走」。

若照片太模糊、系統讀不到日期，草稿的到期日會留空，小林自己看包裝輸入日期即可（來源：手動填寫）。若辨識服務失敗或逾時，草稿會標示辨識失敗，前端提示「照片辨識失敗，請自行輸入食品名稱及到期日。您仍可使用原照片作為物品照片」。若辨識次數已達上限，前端顯示原因與可再次辨識的時間，保留照片並直接切換到手動輸入，不再呼叫辨識。

### 情境二：冰入自己分裝、沒有標示的食物

小美（標籤 `512-小美`）把晚餐剩下的咖哩飯裝進保鮮盒。在 ChillTag 選擇「自行分裝」，點選「熟食類」，輸入名稱「咖哩飯」，拍一張保鮮盒的照片後送出。這個流程不經過 LLM。

系統以放入日 2026-11-07 加上熟食類的保存天數 3 天，算出到期日 2026-11-10（來源：類型預設），並依提醒天數 1 天，算出開始提醒日為 2026-11-09。

### 情境三：管理員月底清理，主人得知結果

月底，舍監打開冰箱看板，以「可清理」篩選，看到一盒到期日 2026-11-25、標籤 `208-阿哲` 的蛋糕，縮圖是白色紙盒，以及其他已過期或已達管理清理期限的物品。舍監在冰箱裡找到貼著 `208-阿哲`、外觀相同的紙盒，丟棄後在系統中把這些物品一次批次清理，填上清理者名稱「舍監王小姐」。系統回報哪些清理成功、哪些被略過以及原因。

阿哲隔天想起蛋糕，打開 ChillTag 的提醒清單，看到「蛋糕：2026-11-28 已由 舍監王小姐 清理」，不用再翻冰箱找。其他住戶與訪客在看板上看不到這筆清理紀錄。

冰箱裡如果有沒在系統登記的實體物品，管理員依宿舍原本的規定處理，系統不追蹤。

### 情境四：長期存放的醬料達到管理清理期限

小林在 2026-10-31 冰入一罐到期日 2027-05-01 的醬料，最長存放天數為 30 天，管理清理期限是 2026-11-30。2026-11-27 起，小林的提醒清單出現這罐醬料，標示「即將達到管理清理期限」；11-30 起標示「已達管理清理期限」，並排在提醒清單最前面。醬料雖然還沒過期，但從 11-30 起管理員已經可以清理它，看板上所有人也都看得到它「可清理」。

---

## 4. 資料

正式的資料模型以 `spec/erm.dbml` 為準，本節摘要。

### 4.1 住戶（Resident）

| 欄位 | 說明 |
|---|---|
| 住戶 ID | 系統產生 |
| 標籤 | 房號＋稱呼，例如 `305-小林`；不檢查房號格式；2～20 字；只能包含中文字、半形英文字母、半形數字、空格與 `-`；系統內不可重複（比對時不分英文大小寫），儲存與顯示保留使用者輸入的大小寫 |
| 擁有者金鑰雜湊值 | 金鑰由伺服器以密碼學安全亂數產生器（CSPRNG）產生 32 bytes（256 bits）隨機資料，以 Base64URL 編碼、不含 `=` 填充，共 43 個字元（`A–Z`、`a–z`、`0–9`、`-`、`_`），不使用 UUID，也不由使用者設定；資料庫**只保存 SHA-256 雜湊值**，驗證時計算雜湊比對；原文只在登記時回傳一次；沒有到期機制 |
| 登記時間 | 系統記錄 |

### 4.2 食品類型（固定規則，不是 Entity）

| 類型代碼 | 名稱 | 到期日怎麼來 | 提醒天數 |
|---|---|---|:-:|
| `packaged` | 有標示的包裝食品 | 包裝上的日期（LLM 讀取或使用者輸入） | 3 |
| `cooked` | 熟食類（無標示） | 放入日 ＋ 3 天 | 1 |
| `raw` | 生鮮類（無標示） | 放入日 ＋ 2 天 | 1 |

天數為**模擬資料**，只是設計示範，不是食品安全建議。

自行分裝、沒有標示的食物一律歸入熟食類或生鮮類。像切好的水果、自己做的甜點，就選比較接近的類型；拿不定時選天數較短的生鮮類比較保守。

> MVP 只有這三種類型，天數固定寫在系統規則中，不需要類別資料表，也不需要查詢類別的 API。

### 4.3 物品（FoodItem）

| 欄位 | 說明 |
|---|---|
| 物品 ID | 系統產生（只在系統內部與 API 使用，使用者不需要抄寫） |
| 主人 | 住戶 ID（看板顯示主人的標籤） |
| 名稱 | 1～30 字，文字規則見 4.9 節 |
| 食品類型 | `packaged`、`cooked`、`raw`；新增後不能修改 |
| 放入日 | 預設為登記當天，可以改成較早的日期（補登用） |
| 到期日 | 依 4.5 節決定；新增時可以早於今天（新增後即為已過期） |
| 到期日來源 | `label` 包裝標示、`manual` 手動填寫、`type_default` 類型預設；只用於顯示（BR-35） |
| 開始提醒日 | 系統計算，見 4.5 節 |
| 管理清理期限 | 放入日 ＋ 新增當時的最長存放天數，新增後不再改變，見 4.5、4.8 節 |
| 物品照片 | 新增時必填，一張；新增物品時上傳（沿用辨識時的照片也是由前端重新上傳）；取走或清理滿 30 天後刪除（BR-36） |
| 位置照片 | 選填，一張；取走或清理滿 30 天後刪除（BR-36） |
| 備註 | 選填，最多 30 字，文字規則見 4.9 節；可修正，修正為空即清除 |
| 物品狀態 | 見 4.4 節 |
| 取走時間 | 狀態變為「已取走」時記錄 |
| 清理時間、清理者名稱 | 狀態變為「已清理」時記錄 |
| 建立時間、最後修改時間 | 系統記錄；最後修改時間只在值有實際變動時更新（見 BR-30） |

### 4.4 物品狀態與衍生值

**物品狀態**（`status`，會儲存）描述物品在不在冰箱裡：

| 狀態 | 說明 |
|---|---|
| `in_fridge` 冰箱中 | 新增後的初始狀態 |
| `taken` 已取走 | 主人標記取走 |
| `cleared` 已清理 | 管理員清理 |

狀態只能由 `in_fridge` 改為 `taken` 或 `cleared`。`taken` 與 `cleared` 都是終止狀態，不能再改回 `in_fridge`。取走與清理同時送出時，先完成者成功，後到者失敗或被略過（BR-29）。

下面三個衍生值都**不儲存**，每次查詢時依「今天」（Asia/Taipei）計算，只適用於 `in_fridge` 的物品；已取走、已清理的物品這三個值都為空。

**新鮮度**（`freshness`）：

| 新鮮度 | 條件 |
|---|---|
| `fresh` 新鮮 | 今天 ＜ 開始提醒日 |
| `expiring` 即將到期 | 開始提醒日 ≤ 今天 ≤ 到期日 |
| `expired` 已過期 | 今天 ＞ 到期日 |

到期日當天仍算「即將到期」，隔天起才算「已過期」。

**管理清理期限狀態**（`management_status`），與新鮮度分開判斷：

| 狀態 | 條件 |
|---|---|
| `approaching` 即將達到 | 管理清理期限 − 3 天 ≤ 今天 ＜ 管理清理期限 |
| `reached` 已達到 | 今天 ≥ 管理清理期限 |
| （空） | 其餘 |

**剩餘天數**（`days_left`）＝ 到期日 − 今天（日數差）。未到期為正數，到期日當天為 0，已過期為負數。前端顯示「剩 N 天」「今天到期」「已過期 N 天」。

**可清理**：新鮮度為 `expired`，或管理清理期限狀態為 `reached`。

### 4.5 到期日、開始提醒日與管理清理期限的決定方式

**到期日**：

| 食品類型 | 到期日 | 到期日來源 |
|---|---|---|
| `packaged` | 使用者送出的日期（必填） | 新增時可一併送出辨識草稿上的包裝標示到期日供系統比對：與送出的到期日相同 → `label`；不同或未送出（辨識讀不到日期或未經辨識）→ `manual` |
| `cooked`、`raw` | 放入日 ＋ 類型保存天數（使用者不能自訂） | `type_default` |

**已知限制**：照片與包裝標示到期日都由前端重新提交，系統無法驗證新增物品時上傳的照片與先前辨識用的照片相同，也無法驗證日期確實來自辨識結果。由於到期日來源只用於顯示，不影響提醒、新鮮度與清理的判斷，MVP 接受此限制（BR-35）；可驗證的做法列於第 9 節範圍外。

**開始提醒日** ＝ max（到期日 − 類型提醒天數，放入日）。提醒日不會早於放入日；如果物品放入時就已經進入提醒期間，會立即列入提醒。

**管理清理期限** ＝ 放入日 ＋ 新增當時的最長存放天數（4.8 節）。新增時計算，之後不再改變；管理員修改最長存放天數只影響之後新增的物品（BR-22）。

### 4.6 辨識草稿（不儲存）

辨識草稿是 `POST /recognitions` 的回傳結果，**只用於有標示的包裝食品**，不寫入資料庫，系統也**不保留辨識用的照片**。使用者確認並送出後才會產生物品。

| 欄位 | 說明 |
|---|---|
| 建議名稱（`suggested_name`） | 可能為空 |
| 包裝標示到期日（`label_expires_on`） | 只在照片上讀得到日期時才有值 |
| 是否讀到日期（`date_detected`） | true／false；false 時前端提示使用者自己輸入日期 |
| 是否辨識失敗（`recognition_failed`） | true／false；辨識服務失敗或逾時為 true，此時建議名稱與包裝標示到期日為空 |

**辨識服務的回傳值與 API 的最終回應分開**：辨識服務（LLM）回傳的值不直接放進回應，由後端先驗證，避免模型產生的 emoji、超長名稱或無效日期破壞回應格式：

- `suggested_name`：先依 4.9 節正規化，再依名稱欄位的規則（1～30 字、字元白名單）驗證；不合規時設為空（`null`），不截斷或改寫。
- `label_expires_on`：必須能解析為 `YYYY-MM-DD` 的有效日曆日期；無法解析或日期不存在時設為空，同時 `date_detected` 為 false。日期早於今天不代表辨識錯誤，照常回傳；超過今天加 3 年也照常回傳，使用者送出新增時再依 BR-11 驗證。
- `date_detected` 為 true 若且唯若 `label_expires_on` 有值。

要沿用這張照片當物品照片時，前端在新增物品時重新上傳同一份照片檔案，並附上草稿上的包裝標示到期日。

### 4.7 日期時間

日期以使用者所在時區 Asia/Taipei 計算；「今天」也以台灣時區計算。時間戳記使用 ISO 8601 格式。

**回應中的所有時間欄位**（`taken_at`、`cleared_at`、冰箱設定的 `updated_at`、429 的 `retry_at` 等）一律含 `+08:00` 時差輸出，例如 `2026-11-28T10:00:00+08:00`，不輸出 `Z`（UTC）格式，避免只有部分回應改用台灣時區。不回傳的內部時間欄位（物品的 `created_at`、`updated_at`，住戶的登記時間，辨識請求的計入時間等）以含時區的型別儲存，比較與計算時同樣依此規則換算。請求中沒有時間戳記欄位，只有日期欄位。

日期欄位一律使用 `YYYY-MM-DD`，年 4 位、月與日各 2 位，且必須是存在的日曆日期；不符合時操作失敗：

| 輸入 | 結果 |
|---|---|
| `2026-02-28` | 有效 |
| `2026-02-30` | 無效（不存在的日期） |
| `2026/02/28` | 格式錯誤 |
| `2026-2-8` | 格式錯誤 |

日期加減以日曆日期計算，不假設每年 365 天；目標月份沒有該日時取該月最後一天（例如 2028-02-29 加 3 年為 2031-02-28）。

### 4.8 冰箱設定（FridgeSetting）

MVP 只管一台冰箱，因此只有一筆設定。

| 欄位 | 說明 |
|---|---|
| 最長存放天數 | N，1～365 的整數，預設 30；只有管理員可以修改；修改後**只適用於之後新增的物品**，前端修改畫面明確顯示「僅對新放入物品生效」；查詢冰箱看板時回傳給所有人 |
| 最後修改時間 | 管理員改為不同的值時記錄；改為相同的值不更新；從未修改時為空 |
| 操作者名稱 | 最後一次修改的操作者；規則同清理者名稱（4.9 節）；從未修改時為空 |

這項設定主要讓系統能套用到不同場景（學校宿舍、員工宿舍、辦公室），通常在開始使用時設定一次。

### 4.9 文字欄位規則

適用於標籤、名稱、備註、清理者名稱、操作者名稱，一律由後端驗證：

1. 先做 Unicode **NFC 正規化**；不額外執行 NFKC，避免把全形英數等字元意外轉成允許的半形字元。
2. 再**去除前後的空白字元**：Unicode White_Space 字元（半形空格、Tab、換行、全形空白 U+3000、NBSP 等），從貼上內容常見的前後空白都會去除；只有空白的字串視為空字串。
3. **只有標籤**（與看板的主人標籤篩選值）另把連續的半形空格（U+0020）合併為一個；Tab、全形空白等其他空白字元不合併，出現在中間時依第 5 步視為不合法字元。
4. 長度以 **Unicode 字元數**計算。
5. 字元**白名單**：

| 欄位 | 允許的字元 | 長度 |
|---|---|---|
| 標籤 | 中文字、半形英文字母、半形數字、空格、`-` | 2～20 |
| 名稱 | 中文字、半形英文字母、半形數字、空格、`- _ . ( ) % & ' 、，` | 1～30 |
| 備註 | 同名稱 | 0～30 |
| 清理者名稱、操作者名稱 | 同名稱 | 1～20 |

不接受 emoji、顏文字、控制字元及白名單以外的符號；全形英數不自動轉換，視為不合法字元。

**中文字的定義**：NFC 正規化後，Unicode Script 屬性為 Han 的字元，包含 CJK 擴充區的漢字。注音符號、日文平假名與片假名不屬於 Han，不接受。

- NFC 只會轉換有標準分解的相容漢字，例如 U+F9F4 轉成 U+6797「林」；沒有標準分解的字元（例如 U+FA0E）保留原字，但仍屬於 Han，照樣接受。
- 康熙部首（例如 U+2F08「⼈」）只有 NFKC 才會轉成一般漢字，NFC 不轉換；它屬於 Han，因此會被接受，且與一般漢字視為不同的字。這是字形相近的已知限制。
- Script 屬性的範圍依實作所使用的 Unicode 版本而定：實作時固定判斷所用的函式庫版本，Python 版本也納入依賴管理，避免不同部署環境的判斷結果不一致。
- 測試須涵蓋邊界案例：CJK 擴充區漢字通過；注音、平假名、片假名、全形英數不通過；不得改用 NFKC。

**標籤的重複比較**：先依上述第 1～3 步正規化，再把英文字母轉小寫後比較（BR-01）；儲存的值是第 1～3 步的結果（保留大小寫）。例如 `305  小林`（兩個空格）儲存為 `305 小林`，與既有的 `305 小林` 重複。

### 4.10 辨識請求紀錄（RecognitionRequest）

用來實際執行辨識次數限制，**只保存計數所需的資訊**，不保存照片或辨識結果。

| 欄位 | 說明 |
|---|---|
| 紀錄 ID | 系統產生 |
| 住戶 | 送出辨識的住戶 ID（依擁有者金鑰識別） |
| 計入時間 | 照片驗證與次數檢查都通過後、呼叫辨識服務前寫入 |

紀錄保留到計入日（Asia/Taipei）的隔天結束，之後由定期作業刪除。

### 4.11 全系統每日辨識計數（RecognitionDailyCount）

| 欄位 | 說明 |
|---|---|
| 計數日期 | `YYYY-MM-DD`（Asia/Taipei）；每天台灣時間 00:00 起改用新日期的一筆，等同重置 |
| 次數 | 當天全系統已計入的辨識次數 |

**額度檢查與占用是不可分割的原子操作**（BR-34、NFR-07），流程為：

1. 原子檢查目前的個人與全系統計數。
2. 任一項已達上限，拒絕請求（不計入）。
3. 都未達上限，計數加一（並寫入辨識請求紀錄）。
4. 開始辨識處理；之後辨識失敗或逾時仍算一次。

- **單機**：在同一個資料庫交易中，依固定順序鎖定該住戶列與當天的全系統計數列（列鎖），完成檢查與加一。
- **多執行個體**：以 Redis Lua Script 把檢查、加一、判斷是否超額放在同一個原子操作中。不以「先 INCR、超過再 DECR」作為主要方案，因為多個請求同時執行時可能發生扣回額度的競態，程序中斷時也可能留下錯誤計數。

Service 透過同一個計數介面存取，部署方式不同時不影響上層邏輯。

**計數的依據**：單機 MVP 以資料庫交易維護辨識次數（RecognitionRequest 與 RecognitionDailyCount）。多執行個體部署時，Redis 是辨識額度計數的唯一依據，RecognitionRequest 不再作為額度依據；它可以保留作為稽核紀錄，但不得以其資料覆蓋 Redis 的計數結果。

### 4.12 待刪除照片（PhotoDeletionTask）

照片清理作業使用的技術資料表（Outbox），讓「不再提供照片」與「刪除實際檔案」分開，避免資料庫仍指向已刪除的照片（BR-36）。

| 欄位 | 說明 |
|---|---|
| 紀錄 ID | 系統產生 |
| 物品 | 照片所屬的物品 ID，供追蹤 |
| 照片種類 | `item` 或 `location` |
| 儲存位置 | 要刪除的照片檔案位置；由伺服器產生且不重複使用，因此刪除時不會刪到其他物品仍在使用的照片 |
| 建立時間 | 照片欄位清空、加入待刪除時記錄 |
| 嘗試次數、最後嘗試時間 | 每次刪除嘗試時更新，供監看長期失敗的紀錄 |
| 完成時間 | 實際檔案刪除成功時記錄；為空表示尚待刪除 |

流程：

1. 交易中以 `SELECT … FOR UPDATE SKIP LOCKED` 選取滿 30 天、照片欄位仍有值的物品（同時執行的另一份作業會略過已被鎖定的物品，不會重複處理），把照片欄位設為空，並為每個照片檔案新增一筆待刪除紀錄；提交後看板不再回傳照片欄位，照片 API 回 404 `PHOTO_NOT_FOUND`。
2. 作業依尚未完成的紀錄刪除實際檔案；檔案已不存在也視為成功，因此可重複執行。
3. 成功時記錄完成時間；失敗時保留紀錄並更新嘗試次數，下次重試。

已完成的紀錄可以保留一段時間供稽核，也可以清除，屬於實作的資料清理策略。

### 4.13 照片處理（上傳、移除中繼資料與重新編碼）

適用於物品照片、位置照片與辨識用的照片。伺服器依下列順序處理，任一步不通過即回 422，不儲存照片、也不呼叫辨識服務：

1. **數量**：每種照片限一張，超過回 `TOO_MANY_IMAGES`。
2. **格式與內容**：檔案不可為 0 byte；依實際檔案內容（magic bytes）與 MIME Type 判斷必須是 JPEG 或 PNG，不只看副檔名；不符合回 `INVALID_IMAGE`。
3. **原始大小**：上傳的檔案不超過 5,242,880 bytes（5 MiB，含），超過回 `IMAGE_TOO_LARGE`。
4. **尺寸**：長邊不超過 16,384 px，且總像素不超過 50,000,000；超過任一項或無法解碼，一律回 `INVALID_IMAGE`。後端自行讀取與解碼影像來判斷，不信任前端或請求中提供的任何尺寸資訊：
   - 先只讀取影像標頭取得寬高，通過才完整解碼，避免解壓縮炸彈耗盡記憶體；完整解碼後再以實際解碼出的像素尺寸確認一次。
   - 尺寸以影像實際的像素寬高判斷。EXIF 方向只會旋轉 90°／180°／270° 或鏡像，最多交換寬與高，長邊與總像素在轉正前後都相同，因此判斷結果不受方向資訊影響。
   - 三項限制各自防範不同的風險：5 MiB 限制上傳的檔案大小；長邊 16,384 px 限制單一維度，避免極端長寬比；總像素 50,000,000 限制解碼後的像素量，控制記憶體與處理成本。
5. **轉正**：依 EXIF 的方向（Orientation）資訊把影像轉正，再進行下一步，避免移除中繼資料後照片變成橫躺或倒置。
6. **移除中繼資料並重新編碼**：以原格式重新編碼（JPEG 仍為 JPEG、PNG 仍為 PNG），不保留 EXIF（含 GPS、拍攝時間、裝置資訊）、XMP、IPTC、內嵌縮圖、PNG 文字區塊等中繼資料，色彩輸出為 sRGB。重新編碼而不是只刪除部分 EXIF 欄位，確保沒有殘留的原始資訊。
7. **重新驗證輸出**：確認輸出仍是 JPEG 或 PNG、尺寸在上限內、大小不超過 5 MiB。重新編碼後若超過 5 MiB，由伺服器降低 JPEG 品質或等比例縮小尺寸（PNG 只能縮小），直到符合；這不是使用者的錯誤，不回 422。
8. **多影格影像**：APNG 等多影格的 PNG，以及 MPO 等內含多張影像的 JPEG，只保留第一個影格（MPO 為主影像），重新編碼成單張影像；第 4 步的尺寸判斷也以這個影格為準。
9. **使用**：物品照片與位置照片儲存處理後的結果，照片 API 的 `Content-Type` 依輸出格式；辨識用的照片以處理後的結果送往辨識服務，之後丟棄。

前端在上傳前把長邊縮小到約 2,048 px 並轉為 JPEG，是減少傳輸量的**建議行為，不是 API 的驗證條件**：前端可能無法縮圖，其他客戶端也可能直接呼叫 API，因此伺服器不依賴前端處理，一律執行上述步驟。

---

## 5. 功能需求

| 編號 | 需求 |
|---|---|
| FR-01 | 訪客可以登記標籤，系統回傳一次擁有者金鑰，之後以該金鑰辨識住戶身分。 |
| FR-02 | 住戶可以上傳一張包裝食品的照片，系統以多模態 LLM 辨識並回傳辨識草稿（建議名稱、包裝標示到期日、是否讀到日期、是否辨識失敗），但不建立物品、不保留照片；辨識次數受每位住戶與全系統的上限限制。 |
| FR-03 | 住戶可以新增有標示的包裝食品，資料包含名稱、到期日、放入日、物品照片、選填的位置照片與備註，以及選填的包裝標示到期日（供系統判斷到期日來源）。 |
| FR-04 | 住戶可以新增無標示的食品，只要選擇熟食類或生鮮類，並填寫名稱、放入日、物品照片、選填的位置照片與備註。 |
| FR-05 | 新增物品時，系統依 4.5 節決定到期日、到期日來源、開始提醒日與管理清理期限。 |
| FR-06 | 住戶可以查詢自己的提醒清單，內容包含：(a) 自己冰箱中「即將到期」與「已過期」的物品；(b) 自己冰箱中即將達到或已達到管理清理期限的物品；(c) 自己在清理時間起未滿 168 小時內被清理的物品，附清理時間與清理者名稱。冰箱中的物品附新鮮度、管理清理期限狀態與剩餘天數。已過期或已達管理清理期限的物品，每天持續列入，直到主人取走或管理員清理。 |
| FR-07 | 任何人都可以查詢冰箱看板，看到冰箱中物品的名稱、食品類型、主人標籤、物品照片、放入日、到期日、新鮮度、剩餘天數、管理清理期限、管理清理期限狀態與狀態，以及目前的最長存放天數；主人與管理員另外看得到位置照片、備註與取走／清理紀錄。已取走、已清理的物品，住戶只能查到自己的，管理員可以查到所有人的，訪客不能查詢。可以依新鮮度、主人標籤、狀態、可清理篩選並同時組合使用，排序見 BR-27。 |
| FR-08 | 管理員可以把已過期或已達管理清理期限的物品標記為已清理，單筆或批次（1～50 個）都使用同一個批次清理操作，並記錄清理者名稱與清理時間；回傳成功清單與略過清單（含原因）。 |
| FR-09 | 住戶可以修正自己冰箱中物品的名稱、備註、包裝食品的到期日；也可以用獨立的操作把自己的物品標記為已取走。 |
| FR-10 | 管理員可以查看目前的冰箱設定（最長存放天數、最後修改時間與操作者），也可以修改最長存放天數並填寫操作者名稱；新的天數只適用於之後新增的物品。 |

---

## 6. 商業規則

### 身分與權限
- **BR-01** 標籤長度 2～20 字，字元規則見 4.9 節，不檢查房號格式；依 4.9 節正規化（NFC、去除前後空白、合併連續的半形空格）並將英文字母轉小寫後，在系統內不可重複。
- **BR-02** 擁有者金鑰由伺服器以 CSPRNG 產生 256 bits 隨機資料、Base64URL 編碼（43 字元、無填充），只在登記時回傳一次，系統只保存 SHA-256 雜湊值，不能再查詢原文（金鑰本身有 256 bits 隨機熵，不需要再使用密碼雜湊演算法）；金鑰沒有到期機制；遺失後不重發，管理員也不能讀取或還原。
- **BR-03** 上傳辨識照片、新增物品、修正物品、標記取走、查看提醒都必須附上有效的擁有者金鑰。
- **BR-04** 住戶只能修正或取走自己的物品；對他人的物品操作因權限不足而失敗。
- **BR-05** 清理物品、修改最長存放天數、查看冰箱設定必須附上有效的管理金鑰；清理與修改時分別填寫清理者名稱、操作者名稱（1～20 字，規則見 4.9 節）。
- **BR-18** 帶有效擁有者金鑰時不能登記標籤，操作因權限不足而失敗。
- **BR-31** 身分判定與失敗原因依 2.4 節：未附金鑰視為訪客；需要住戶或管理員身分的操作未附金鑰時，操作因權限不足而失敗；管理金鑰呼叫住戶專用操作（含登記標籤）時，操作因權限不足而失敗；附無效的金鑰時，操作因金鑰無效而失敗、不降級為訪客，各種無效原因使用相同回應；同時附擁有者金鑰與管理金鑰，或同一種金鑰 Header 重複提供時操作失敗。
- **BR-32** 前端只有在收到 401 且錯誤代碼為 `INVALID_KEY` 時才清除本機保存的金鑰，並提示重新登記；`POST /residents` 收到時，清除後自動以不帶金鑰的請求重試一次；看板與照片讀取清除後以訪客身分重試一次，私人照片重試後的權限不足依原樣顯示（2.4 節）。網路錯誤、無法解析的回應與其他錯誤不清除金鑰。辨識收到 429 時依 2.4 節前端處理第 6 點，切換到手動新增流程。
- **BR-37** 同一把擁有者金鑰可以在多個裝置使用，所有裝置共用同一個住戶身分與物品資料；其他裝置以「輸入既有金鑰」加入，驗證成功才保存（2.1 節）。
- **BR-39** 登記標籤時，若標籤經正規化比對（BR-01）與既有標籤重複，操作失敗，回應 409 與失敗原因代碼 `LABEL_TAKEN`，供前端引導使用者改用「輸入既有金鑰」；唯一性在文字驗證通過後才檢查（2.5.4 節）。

### 文字輸入
- **BR-19** 標籤、名稱、備註、清理者名稱、操作者名稱依 4.9 節處理：NFC 正規化 → 去除前後的 Unicode 空白 → 標籤另合併連續的半形空格 → 以 Unicode 字元數檢查長度 → 字元白名單（中文字指 Script=Han）；不符合時操作失敗（備註修正為空則清除備註）。

### 辨識
- **BR-06** 辨識結果只是草稿，系統不會因為辨識而建立物品；一定要使用者送出後才會新增。
- **BR-07** 辨識服務失敗或逾時時，辨識操作仍成功回傳草稿，標示辨識失敗、建議名稱與包裝標示到期日為空；使用者可以自己輸入名稱和到期日完成新增。讀不到日期時同樣由使用者自行輸入。
- **BR-08** 無標示食品（`cooked`、`raw`）不經過 LLM 辨識，到期日一律由類型保存天數推算。
- **BR-21** 每位住戶每天（Asia/Taipei 日期，台灣時間 00:00 重置）最多辨識 30 次、任意 60 秒內最多 5 次（滑動視窗：計算落在（現在 − 60 秒, 現在］的次數），超過時操作因辨識次數已達上限而失敗，且不呼叫辨識服務。額度依擁有者金鑰識別住戶。
- **BR-33** 全系統每天（Asia/Taipei 日期，台灣時間 00:00 重置）最多辨識 500 次（部署設定的預設值，部署者可依所選模型的免費額度以環境變數調整，管理員不能在系統內修改），超過時所有住戶的辨識都因辨識次數已達上限而失敗，且不呼叫辨識服務；用來保護 LLM 免費額度，避免以登記多個標籤繞過每位住戶的限制。住戶仍可手動輸入名稱與到期日新增物品。
- **BR-34** 辨識次數在照片驗證與次數檢查（BR-21、BR-33）都通過、獲准進入辨識處理時計入一次，之後辨識失敗或逾時仍算一次，避免以重複失敗的請求繞過額度；照片不符或已達上限而被拒絕的請求不計入。額度檢查與占用是不可分割的原子操作，同一住戶或不同住戶同時送出的請求都不能同時通過（4.11 節、NFR-07）。辨識請求紀錄保留到計入日的隔天結束後刪除。
- **BR-35** 包裝食品的到期日來源依前端送出的包裝標示到期日與最終到期日比對決定（4.5 節）。到期日來源只用於顯示，不影響提醒、新鮮度與清理的判斷；系統無法驗證新增時重新上傳的照片與辨識用的照片相同，屬於已知限制。
- **BR-38** 辨識因次數上限被拒絕時，回應附失敗原因代碼 `USER_DAILY_LIMIT`、`USER_MINUTE_LIMIT` 或 `GLOBAL_DAILY_LIMIT`（2.4 節）；每日上限告知隔日台灣時間 00:00 後可再試，每分鐘上限以 `Retry-After` 告知等待秒數。同時達到多種上限時依個人每日、全系統每日、個人每分鐘的順序回報。被拒絕的住戶可以不經辨識直接新增物品。

### 照片
- **BR-09** 新增物品時物品照片必填，位置照片選填（取走或清理滿 30 天後照片會被刪除，見 BR-36）；每種照片限一張；格式為 JPEG 或 PNG，依實際檔案內容與 MIME Type 判斷，不只看副檔名；上傳的檔案不超過 5,242,880 bytes（5 MiB，含）；長邊不超過 16,384 px 且總像素不超過 50,000,000。伺服器在儲存前移除所有中繼資料並重新編碼（4.13 節）。辨識用的照片適用相同限制與處理，不符合時不呼叫辨識服務；辨識完成後系統不保留辨識用的照片。
- **BR-20** （v0.4 刪除：取消照片參照，改由前端重新上傳同一份照片）
- **BR-36** 照片保留期限：`in_fridge` 的物品持續保留；`taken` 自取走時間起、`cleared` 自清理時間起滿 30 天（30 × 24 小時）後，由背景的照片清理作業處理（物品照片與位置照片）：在同一個資料庫交易中把照片欄位設為空，並為每個照片檔案新增一筆待刪除照片紀錄（4.12 節）；交易提交後，看板與照片 API 立即不再提供這些照片。之後由作業依待刪除紀錄刪除實際檔案，成功才把紀錄標記完成；刪除失敗時紀錄保留，下次作業重試，使用者不會看到已失效的照片路徑。名稱、日期、取走／清理時間等文字紀錄保留。照片保留的 30 天與提醒清單的 168 小時互不取代。

### 日期
- **BR-10** 日期欄位必須為 `YYYY-MM-DD` 且為存在的日曆日期（4.7 節）。放入日不可晚於今天，也不可早於今天往前 7 天。到期日可以早於今天（新增後即為已過期）。
- **BR-11** 包裝食品必須有到期日，且到期日不可早於放入日，也不可晚於今天加 3 年（以日曆日期計算，例如今天 2026-11-26 時最晚為 2029-11-26）；新增與修正都適用，熟食類、生鮮類不適用。已過期的包裝食品修正到期日時，新的到期日不可晚於原到期日（只能提前）。
- **BR-12** 無標示食品不接受使用者填寫的到期日：新增時帶有到期日會被拒絕；修正時帶入與目前不同的到期日會被拒絕，相同的到期日視為未修正（BR-13、2.6.6）。無標示食品的食品類型為 `cooked` 或 `raw`。
- **BR-13** 修正包裝食品的到期日為不同的日期時，到期日來源改為 `manual`，並重新計算開始提醒日；送出與原到期日相同的日期視為未修正。食品類型新增後不能修改：修正請求帶入的食品類型與目前相同時視為未修改並忽略，是其他合法類型時操作失敗（`FOOD_TYPE_NOT_MODIFIABLE`），不是合法類型時操作失敗（`INVALID_FOOD_TYPE`），不論前端是否重新送出整份表單；選錯時，先把物品標記為已取走，再重新新增。修正請求中的放入日、物品照片、位置照片、物品狀態會被忽略；物品狀態只能透過標記取走或清理改變。無標示食品的修正請求帶入與目前相同的到期日時視為未修正並忽略，不同時操作失敗（BR-12），與食品類型的處理方式一致，讓前端可以重新送出整份表單。

### 狀態與清理
- **BR-14** 只有 `in_fridge` 的物品可以修正或改變狀態；修正或標記取走 `taken`、`cleared` 的物品時，操作因狀態衝突而失敗。已過期或已達管理清理期限的物品仍是 `in_fridge`，主人可以標記取走；主人自己拿出不論吃掉或丟掉都標記為已取走，「已清理」只用於管理員清理。
- **BR-15** 管理員只能清理可清理的物品：新鮮度為 `expired`，或今天大於等於管理清理期限（期限當天即可清理）。
- **BR-22** 最長存放天數為 1～365 的整數，預設 30；管理清理期限 ＝ 放入日 ＋ 新增當時的最長存放天數。修改最長存放天數只適用於之後新增的物品，既有物品（不論狀態）的管理清理期限與最後修改時間都不變；改為相同的值時不更新設定的修改紀錄。
- **BR-28** 清理一律使用批次清理操作（`POST /clearances`），單筆清理即只含一個物品的批次；一次 1～50 個物品，同一批次不可重複包含相同物品。整個請求不合法（金鑰、身分、清理者名稱、數量、重複物品）時操作失敗，沒有任何物品被清理；個別物品不可清理、不存在或狀態不是 `in_fridge` 時略過並回報原因，其他物品照常清理，操作本身仍成功。整批在同一個交易中處理，只有資料庫故障或未預期的例外才整批回滾；成功與略過清單各自依輸入順序排列（2.5.5）。
- **BR-29** 標記取走與清理都以資料庫條件式更新執行（狀態仍為 `in_fridge` 才更新；清理另須仍符合清理條件），先完成者成功；後到的取走因狀態衝突而失敗，後到的清理略過該物品並回報原因。修正物品的讀取、驗證與更新都在同一個資料庫交易中：先以 `SELECT … FOR UPDATE` 鎖定物品列，作為主要的並行控制，讓驗證時讀到的值在更新前不會被改變；UPDATE 仍把狀態條件與要更新的欄位寫在同一條敘述中，依更新筆數判斷結果，作為額外的防護，兩者不互相取代；更新 0 筆時回 409 `ITEM_NOT_IN_FRIDGE`。不能先查詢狀態再另外執行沒有狀態條件的 UPDATE，避免修正與取走、清理同時發生時改到已不在冰箱中的物品。

### 看板與提醒
- **BR-16** 冰箱看板未指定狀態時只顯示 `in_fridge` 的物品（所有身分）。以狀態 `taken`、`cleared` 篩選時：訪客操作因權限不足而失敗（不回傳空清單，避免誤以為沒有紀錄；權限檢查先於篩選，同時帶可清理等其他條件也一樣）；住戶的結果自動限定為自己的物品；管理員可以查到所有人的物品。已取走、已清理的物品保留紀錄、不刪除。
- **BR-17** 提醒清單只列出主人自己的物品。已過期或已達管理清理期限、仍在冰箱中的物品每天持續列入（管理員通常月底才清理），直到主人標記取走或管理員清理。被清理的物品在「清理時間 ≤ 現在 ＜ 清理時間 ＋ 168 小時」期間列入提醒清單。管理清理期限狀態為 `approaching` 或 `reached` 的物品，即使新鮮度為 `fresh` 也列入；同一物品只出現一列。
- **BR-23** 位置照片、備註、取走時間、清理時間與清理者名稱，只回傳給物品主人與管理員；已取走、已清理物品的物品照片也只有主人與管理員可以讀取（2.6.5）。管理清理期限與管理清理期限狀態回傳給所有人。
- **BR-24** 「可清理」篩選任何身分都可以使用，篩選值只接受 `true`（可清理）與 `false`（冰箱中不可清理的物品）。可清理只適用於 `in_fridge` 的物品，與狀態 `taken`、`cleared` 同時使用時回傳空清單；新鮮度篩選同理。
- **BR-25** 看板篩選：多個條件同時使用時取交集；未提供的條件不限制結果；提供空值或不合法的值時操作失敗。主人標籤篩選值依 4.9 節的標籤規則正規化（NFC、去除前後空白、合併連續的半形空格），採開頭相符、不分英文大小寫。開頭相符代表 `305` 也會找到 `3050-…` 的物品；只要找 305 房時輸入 `305-`。
- **BR-26** 剩餘天數、新鮮度與管理清理期限狀態只適用於冰箱中的物品；已取走、已清理的物品這三個值都為空。
- **BR-27** 排序：
  - 看板的冰箱中物品依剩餘天數由少到多；相同時依放入日由早到晚；再相同時依建立時間由早到晚。已取走的物品依取走時間由新到舊；已清理的物品依清理時間由新到舊。
  - 提醒清單中，冰箱中的物品排在被清理的物品前面；冰箱中的物品裡，已達管理清理期限的排最前面，各組內依剩餘天數由少到多；被清理的物品依清理時間由新到舊。

### 紀錄
- **BR-30** 物品的最後修改時間在修正名稱、到期日或備註且值有實際變動、標記已取走、標記已清理時更新；值沒有實際變動時不更新。

---

## 7. 非功能需求

| 編號 | 需求 |
|---|---|
| NFR-01 | 辨識服務透過可替換的介面呼叫，不綁定特定 LLM 供應商。MVP 預計使用有免費額度的多模態模型（例如 Google Gemini API 免費方案，或在本機以 Ollama 執行的開源視覺模型），額度與條款以官方最新文件為準；全系統每日上限（BR-33）是部署設定，依所選模型的免費額度以環境變數調整，預設 500。 |
| NFR-02 | 辨識請求設有逾時上限 15 秒，逾時視為辨識失敗（BR-07）。 |
| NFR-03 | 擁有者金鑰與管理金鑰只透過 HTTPS 傳輸，分別放在 `X-Owner-Key`、`X-Admin-Key` Header（2.6.1），不出現在 URL、Query Parameter 或一般請求 Body；金鑰不寫入伺服器日誌、前端日誌或分析追蹤資料；管理金鑰原文也不存入資料庫或其他持久化儲存，部署設定只保存其 SHA-256 雜湊值（2.1 節）；金鑰無效的回應不區分原因。 |
| NFR-04 | 辨識用的照片處理完即丟棄，系統不保存；辨識請求紀錄只保存住戶與時間；已取走、已清理物品的照片滿 30 天後刪除（BR-36）。送到外部 LLM 的照片仍可能被供應商依其條款保留，系統提醒使用者避免拍到個人資料（例如收據、證件）。所有照片在儲存或送往辨識服務前，都移除中繼資料（GPS、拍攝時間、裝置資訊、內嵌縮圖等）並重新編碼（4.13 節）。 |
| NFR-05 | 系統分為 Router → Service → Repository 三層；辨識服務、照片儲存、辨識次數計數為 Service 依賴的介面；照片清理（含待刪除照片的實際刪除）與辨識請求紀錄清除為定期執行的背景作業，只依保留期限判斷處理對象，可重複執行。 |
| NFR-06 | 輸入驗證與防注入：所有文字欄位、照片格式與授權都由後端驗證，不能只依賴前端；資料庫存取一律使用參數化查詢；顯示內容進行輸出編碼，防止 SQL Injection、XSS；照片除副檔名外須驗證實際 MIME Type 與檔案內容。 |
| NFR-07 | 一致性：物品狀態變更與修正都以條件式更新執行，狀態條件寫在實際的 UPDATE 中並依更新筆數判斷，確保狀態只會從 `in_fridge` 改變一次、已不在冰箱中的物品不會被修改（BR-29）；辨識額度的檢查與占用是原子操作，單機以資料庫交易鎖定住戶列與全系統計數列，多執行個體以 Redis Lua Script 完成，不採用先 INCR 超過再 DECR（4.11 節、BR-34）。 |
| NFR-08 | 金鑰保存（MVP 採 localStorage ＋ HTTP Header）：擁有者金鑰與管理金鑰保存在瀏覽器 localStorage，每次請求放在 HTTP Header（NFR-03），因此不需要 CSRF 防護，前端也能提供「檢視金鑰」「複製金鑰」。一般畫面不長期明文顯示金鑰，只在使用者明確選擇時顯示；複製時提醒不要分享。為降低 XSS 竊取金鑰的風險：設定嚴格的 Content-Security-Policy（禁止 inline script 與 `eval`，腳本只允許自己的網域；照片以 Blob URL 顯示，因此 `img-src` 需允許 Blob URL：`Content-Security-Policy: img-src 'self' blob:`。這只是在 `img-src` 中放行 Blob URL，其他 directive 仍維持原本的限制）、不載入第三方追蹤或廣告腳本、使用者輸入一律輸出編碼（NFR-06）。改用 HttpOnly Cookie 的做法列於第 9 節。 |

---

## 8. 初步 API 清單（供 W04 推導，正式設計以 `docs/02-api-design.md` 為準）

| # | Method | Path | 用途 | 對應 FR | 身分 |
|---|---|---|---|---|---|
| 1 | POST | `/residents` | 登記標籤，取得擁有者金鑰 | FR-01 | 訪客（帶有效擁有者金鑰或管理金鑰為 403、無效金鑰為 401） |
| 2 | POST | `/recognitions` | 上傳包裝照片，取得辨識草稿（**亮點**） | FR-02 | 擁有者金鑰 |
| 3 | POST | `/items` | 新增物品（包裝或無標示，以 `food_type` 區分） | FR-03、FR-04、FR-05 | 擁有者金鑰 |
| 4 | GET | `/items` | 冰箱看板（篩選、排序；回傳欄位與可查詢的狀態依身分而不同） | FR-07 | 訪客、擁有者金鑰或管理金鑰 |
| 5 | PATCH | `/items/{itemId}` | 修正名稱、備註、包裝食品的到期日 | FR-09 | 擁有者金鑰（限本人） |
| 6 | POST | `/takeouts` | 標記已取走（body 帶 `item_id`） | FR-09 | 擁有者金鑰（限本人） |
| 7 | GET | `/reminders` | 我的提醒清單 | FR-06 | 擁有者金鑰 |
| 8 | POST | `/clearances` | 清理（單筆或批次，1～50 個） | FR-08 | 管理金鑰 |
| 9 | PATCH | `/settings` | 修改最長存放天數 | FR-10 | 管理金鑰 |
| 10 | GET | `/items/{itemId}/photos/{kind}` | 讀取物品照片或位置照片（回傳圖片二進位資料） | FR-07 | 依 2.6.5 的可見範圍：訪客、擁有者金鑰或管理金鑰 |
| 11 | GET | `/settings` | 查看冰箱設定與最後修改紀錄；管理員在新裝置以此驗證管理金鑰 | FR-10 | 管理金鑰 |

核心流程是 #2 → #3 → #7／#4 → #6，#1 為輔助操作。作業建議規模是 2～4 條 API，本設計共 11 條：核心流程為 #2、#3、#4、#7；超出的部分來自「不登入但仍要區分使用者」（#1）、系統內提醒（#7）、規格釐清中新增的批次清理（#8）與最長存放天數設定（#9）、把取走從修正中拆出（#6），保護位置照片可見範圍的照片 API（#10），以及管理員查看設定與驗證管理金鑰的 #11，將在 `docs/05-ai-collaboration.md` 說明這項取捨。

**主要 Entities**：Resident、FoodItem、FridgeSetting、RecognitionRequest、RecognitionDailyCount，以及技術用的 PhotoDeletionTask（待刪除照片，4.12 節），共 6 個。辨識次數達上限後的手動新增直接使用 #3，不另設 API。食品類型是固定規則，辨識草稿不儲存，兩者都不是 Entity。

---

## 9. MVP 範圍外（不建模）

- 帳號密碼登入、Email 驗證、多位管理員分別管理、金鑰到期機制
- 以 HttpOnly Cookie 保存身分（例如伺服器發行工作階段 ID 放在 HttpOnly、Secure、SameSite Cookie）：可避免 XSS 竊取金鑰，但需要 CSRF 防護、換發與登出 API，且登記後前端無法再檢視金鑰；日後需要強化安全時再採用
- 推播、Email、LINE 等主動通知（MVP 只有系統內的提醒清單）
- 多台冰箱（MVP 一套系統只管一台冰箱）
- 每位住戶可建立的物品數量上限、登記標籤的頻率限制（MVP 不限制；風險是標籤被大量占用、照片占用儲存空間）
- 住戶與物品文字紀錄的刪除、匿名化與保留期限（MVP 永久保留文字紀錄；照片依 BR-36 刪除）
- 跨來源存取（MVP 前端與 API 同源部署，不支援跨來源存取及 CORS；API 不提供 `HEAD`、`OPTIONS`）
- 用 LLM 辨識無標示食品的種類或估計保存期限
- 一張照片辨識多項食品（MVP 一張照片只辨識一項包裝食品）
- 伺服器簽章的辨識憑證：辨識時回傳以 HMAC 簽章的憑證（住戶 ID、照片 SHA-256、辨識日期、簽發時間），新增時驗證簽章與照片雜湊，使到期日來源可被驗證；日後到期日來源要用於統計或稽核時再加入
- 依 IP 等方式識別訪客的請求限制
- 物品編號、QR Code 等需要額外貼在物品上的標記
- 每種照片超過一張、照片編輯
- 物品數量、份量、開封後保存期限
- 自訂食品類型或類型天數
- 食譜推薦、購物清單等家庭食材管理功能（SmartFresh 的範疇）
- 未登記實體物品的追蹤
- 擁有者金鑰遺失後的找回或重發
- 修改標籤（例如換寢室、打錯）：替代做法是清除瀏覽器保存的金鑰、重新登記新標籤，舊標籤的物品依到期日與管理清理期限處理
- 物品修改歷程、最長存放天數的完整修改歷程（只記錄最後一次）、爭議申訴流程

---

## 10. 已確認事項

### 10.1 v0.2 的待確認事項（v0.3 確認）

| # | 項目 | 決定 |
|---|---|---|
| 1 | 身分辨識與隱私 | 維持金鑰制；位置照片只給主人與管理員看（BR-23） |
| 2 | 擁有者金鑰遺失 | 不提供重發，管理員也不能讀取或還原（BR-02） |
| 3 | 提醒天數 | 包裝食品 3 天；熟食類、生鮮類維持 1 天 |
| 4 | 熟食類、生鮮類天數 | 維持熟食類 3 天、生鮮類 2 天 |
| 5 | 外觀相同的物品 | 新增選填的備註欄位，只給主人與管理員看（4.3 節） |
| 6 | 最長存放天數 | 加入管理清理期限，N 預設 30、管理員可改（BR-15、BR-22） |
| 7 | 修正已過期包裝食品的到期日 | 可以修正，但只能提前、不能延後（BR-11） |
| 8 | 照片限制 | 維持 JPEG／PNG、5 MB（BR-09；v0.8 起精確定義為 5,242,880 bytes，見 10.6 節 #26） |

### 10.2 v0.4 設計調整（使用者確認）

| # | 項目 | 決定 | 理由 |
|---|---|---|---|
| 1 | 管理清理期限可見範圍 | 公開管理清理期限與其狀態；可清理篩選開放所有身分（BR-23、BR-24） | 放入日與最長存放天數本來就公開，隱藏期限無法達到目的 |
| 2 | 已取走／已清理紀錄 | 訪客不能查詢（403）、住戶限自己、管理員全部；取走與清理時間、清理者名稱只給主人與管理員（BR-16、BR-23） | 東西離開冰箱後實體上已看不到，公開會變成點名 |
| 3 | 照片參照 | 取消；前端重新上傳同一份照片；保留辨識次數限制，新增 RecognitionRequest（BR-09、BR-21、BR-34） | 免去參照資料表、24 小時清除與 XOR 規則 |
| 4 | 辨識次數 | 每位住戶限制＋全系統每天 500 次（BR-33） | 避免多登記標籤繞過限制，保護免費額度；不用 IP 識別，避免共用 IP 互相影響 |
| 5 | 最長存放天數 | 只對新增的物品生效（BR-22） | 設定通常在開始使用時就決定；免去批次重算、交易與預警處理 |
| 6 | 金鑰與失敗回應 | 未附金鑰 → 訪客或 403；金鑰無效 → 401（不降級、不區分錯誤或失效）；前端只在 401 清除金鑰（2.4 節、BR-31、BR-32） | 前端能明確區分「金鑰有問題」與「身分不能做這件事」 |
| 7 | 取走與清理的 API | 取走改為 `POST /items/{itemId}/take`（v0.7 再改為 `POST /takeouts`）；清理一律 `POST /clearances`；條件式更新（BR-28、BR-29） | 一條 API 只負責一種操作，權限與 Schema 清楚 |
| 8 | 到期日來源的驗證 | 維持前端回報、後端比對；記為已知限制；簽章憑證列入範圍外（BR-35） | 到期日來源只用於顯示，偽造沒有額外好處 |

### 10.3 v0.5 設計調整（使用者確認）

| # | 項目 | 決定 |
|---|---|---|
| 1 | 過期與達管理清理期限的提醒 | 每天持續列入提醒清單，直到主人取走或管理員清理（FR-06、BR-17）；主人可以取走已過期或已達期限的物品，不區分吃掉或丟掉（BR-14） |
| 2 | 全系統辨識額度的並行控制 | 檢查與占用為原子操作：單機用交易與全系統計數列鎖，多執行個體用 Redis Lua Script；新增 RecognitionDailyCount（4.11 節、BR-34、NFR-07） |
| 3 | 金鑰無效的定義 | 只有「查不到對應雜湊值」與「管理金鑰與部署設定不同」兩種，取消「已失效」說法（2.1、2.4 節） |
| 4 | 公開管理清理期限的理由 | 改為「宿舍公告的存放規定套在公開放入日上的結果」（2.1 節） |
| 5 | 訪客篩選的優先順序 | 權限檢查先於篩選，訪客帶 `taken`、`cleared` 一律 403（BR-16） |
| 6 | 管理金鑰呼叫住戶操作 | 一律 403，含以管理金鑰登記標籤（2.4 節、BR-31） |
| 7 | 429 的處理 | 固定失敗原因代碼、可再次辨識時間、前端保留照片並切換手動新增（2.4 節、BR-38） |
| 8 | 照片保留 | 已取走、已清理滿 30 天刪除照片檔案與欄位，背景作業可重試（BR-36）；v0.8 改為待刪除照片紀錄（Outbox），先清欄位再刪檔（10.6 節 #8） |
| 9 | 全系統上限 | 部署設定（環境變數），預設 500（BR-33、NFR-01） |
| 10 | 修改標籤 | 列為範圍外，寫明替代做法（第 9 節） |
| 11 | 多裝置與金鑰安全 | 同一把金鑰多裝置共用，以 `GET /reminders` 驗證；複製提醒、不長期明文顯示、HTTPS、不寫日誌；金鑰保存採 localStorage ＋ Header 並以 CSP 降低 XSS 風險，HttpOnly Cookie 列範圍外（2.1 節、BR-37、NFR-08） |
| 12 | 日期 | 嚴格 `YYYY-MM-DD` 與日曆日期；包裝食品到期日不可晚於今天加 3 年（BR-10、BR-11、4.7 節） |
| 13 | 避免在新裝置誤登記成新住戶 | 未保存金鑰的裝置先分流「第一次使用／我已經有金鑰」；標籤重複時回應 `LABEL_TAKEN` 並引導改用輸入既有金鑰（2.1 節、BR-39） |

### 10.4 v0.6 錯誤回應規格（使用者確認）

| # | 項目 | 決定 |
|---|---|---|
| 1 | 狀態碼分類 | 無法解析回 400、業務規則回 422、唯一性與狀態衝突回 409、整體請求過大回 413（2.5.1 節） |
| 2 | 回應格式 | `error.code`、`message`、`field`、`reason`；422 一律附 `details`，多項時頂層為 `VALIDATION_FAILED`；429 附 `retry_at`（2.5.2 節） |
| 3 | 錯誤代碼 | 403 拆為 `KEY_REQUIRED`、`ALREADY_REGISTERED`、`RESIDENT_ONLY`、`ADMIN_ONLY`、`NOT_ITEM_OWNER`、`HISTORY_FORBIDDEN`；管理金鑰登記標籤沿用 `RESIDENT_ONLY`；到期日、放入日、食品類型、文字欄位各有專屬代碼（2.5.3 節） |
| 4 | 3 年上限的基準 | 今天，不是放入日（`INVALID_EXPIRY_DATE`） |
| 5 | 判斷順序 | 憑證衝突 → 金鑰 → 權限 → 請求格式 → 物品存在 → 物品主人 → 物品狀態 → 業務規則 → 唯一性 → 辨識次數（2.5.4 節） |
| 6 | 批次清理 | 請求合法即回 200，`succeeded` 與 `skipped`（`ITEM_NOT_FOUND`、`ITEM_NOT_IN_FRIDGE`、`ITEM_NOT_CLEARABLE`）（2.5.5 節） |
| 7 | 辨識服務失敗 | 回 200 與 `recognition_failed: true`，不回 502／504 |
| 8 | 錯誤代碼與 feature | 代碼集中在 2.5 節、docs/02 與 OpenAPI；feature 只保留前端流程依賴的代碼 |
| 9 | 唯一性檢查 | 只適用於登記標籤，在文字驗證後執行；資料庫對正規化後的標籤設唯一性約束，同時登記相同標籤只有一個成功（2.5.4 節） |
| 10 | 修正時帶入食品類型 | 與目前相同視為未修改並忽略，不同才回 422 `FOOD_TYPE_NOT_MODIFIABLE`（BR-13） |
| 11 | 413 上限與其他補充 | `POST /recognitions` 約 6 MB、`POST /items` 約 11 MB（v0.8 起精確定義為 6 MiB、11 MiB，見 10.6 節 #26）；備註空值不回 `EMPTY`；`LABEL_TAKEN` 訊息加入「輸入既有金鑰」引導 |

### 10.5 v0.7 API 介面約定（使用者確認）

| # | 項目 | 決定 |
|---|---|---|
| 1 | 照片讀取 | 所有照片統一以 `fetch` 讀取；新增 `GET /items/{itemId}/photos/{kind}`（`item`／`location`），依可見範圍判斷，回傳圖片二進位資料與 `Cache-Control: no-store`（前端 `fetch` 另設 `cache: "no-store"`，Blob URL 用完即釋放）；物品不存在 404 `ITEM_NOT_FOUND`、無權限 403 `PHOTO_FORBIDDEN`（不透露照片是否存在）、照片不存在或已刪除 404 `PHOTO_NOT_FOUND`；看板回傳照片 API 路徑，無權限或已刪除時省略（2.6.4、2.6.5） |
| 2 | 金鑰 Header | `X-Owner-Key`、`X-Admin-Key`；空白值視為未提供；不得放在 URL、Query 或 Body（2.6.1） |
| 3 | 成功狀態碼 | `POST /residents`、`POST /items` 回 201，不設定 `Location`（沒有單筆物品查詢 API），其他回 200（2.6.3） |
| 4 | 請求格式 | `POST /recognitions`、`POST /items` 用 multipart，其他寫入 API 用 JSON；欄位沒帶、空字串、`null` 分別處理（2.6.2） |
| 5 | 回應結構 | 看板 `{ max_storage_days, items }`、提醒 `{ items }`、新增／修正／取走都使用單一 `Item` Schema；欄位分為一定回傳、可為 `null`、可省略、不回傳；無權限或無資料省略，不適用給 `null`；伺服器計算的欄位不得由前端決定；照片路徑含 `/api/v1`；登記 `{ id, label, owner_key }`（2.6.3、2.6.4） |
| 6 | 分頁 | 看板不分頁，理由是 MVP 只管一台冰箱（2.6.3） |
| 7 | 取走 API | 改為 `POST /takeouts`，body 帶 `item_id`，與 `POST /clearances` 一致；不另外保存取走紀錄（記錄在物品的 `taken_at`），回 200 |
| 8 | 擁有者金鑰格式 | CSPRNG 產生 256 bits、Base64URL 無填充 43 字元；資料庫只存 SHA-256 雜湊值（4.1 節、BR-02） |
| 9 | API 前綴 | 所有 API 在 `/api/v1` 之下，OpenAPI 以 `servers` 表示，Path 不重複寫前綴（2.6 節） |

### 10.6 v0.8 請求驗證、實作細節與資料一致性（使用者確認，2026-11-27）

| # | 項目 | 決定 |
|---|---|---|
| 1 | 修正物品的空 Body | `PATCH /items/{itemId}` 送 `{}` 時不修改任何資料，回 200 與物品目前的完整資料；未提供的欄位維持原值（2.6.2） |
| 2 | 設定的必填欄位 | `PATCH /settings` 的 `max_storage_days`、`updated_by` 皆必填，缺少回 400 `MISSING_REQUIRED_FIELD`，值不合規定回對應的 422（2.6.2） |
| 3 | 包裝標示到期日格式 | `label_expires_on` 格式錯誤回 400 `INVALID_DATE_FORMAT`（2.6.2） |
| 4 | 400／422 分界 | 沒有 Body、JSON 無法解析或不是物件 → 400 `INVALID_REQUEST`；缺欄位 → 400 `MISSING_REQUIRED_FIELD`；基本型別不符、`null` → 400 `INVALID_PARAMETER`；日期 → 400 `INVALID_DATE_FORMAT`；物品 ID → 400 `INVALID_ITEM_ID`；結構正確但違反業務規則 → 422；`{}` 與沒有 Body 分開處理（2.6.2） |
| 5 | 最長存放天數的型別 | 結構上只要求是數字，整數與範圍屬業務規則，`1.5` 仍回 422 `INVALID_MAX_STORAGE_DAYS`（2.6.2） |
| 6 | 物品 ID 格式 | 有效的物品 ID 為 1～9223372036854775807 的整數；`itemId`、`item_id` 無效，`item_ids` 不是陣列或含無效元素，一律 400 `INVALID_ITEM_ID`（2.6.2） |
| 7 | 文字欄位的型別與規則 | 非字串 → 400 `INVALID_PARAMETER`；字串但空白、長度或字元不合規定 → 422 `INVALID_TEXT`（2.6.2） |
| 8 | 照片清理改用 Outbox | 原 BR-36「先刪檔、再清欄位」在刪檔失敗時，會讓看板顯示照片路徑而照片 API 回 404，或滿 30 天後照片仍可見；改為同一交易清空欄位並新增 PhotoDeletionTask，再由作業刪檔與重試。仍能追蹤每個尚未刪除的檔案（原規則的目的），且使用者不會看到失效照片（BR-36、4.12 節） |
| 9 | ID 欄位的 `null` | 必填 ID 欄位缺少 → 400 `MISSING_REQUIRED_FIELD`；存在但為 `null`、字串、0、負數、超出範圍或前導零 → 400 `INVALID_ITEM_ID`（2.6.2） |
| 10 | 請求中的 `food_type` | 結構上為字串，合法值由業務驗證檢查；修正時不合法的值回 `INVALID_FOOD_TYPE`，其他合法值回 `FOOD_TYPE_NOT_MODIFIABLE`（2.6.6、BR-13） |
| 11 | 未定義欄位與重複參數 | 只忽略明確規定忽略的欄位，其他未定義欄位回 400 `INVALID_PARAMETER`；重複的 Query、JSON 鍵、multipart 文字欄位回 400，重複的照片欄位回 422 `TOO_MANY_IMAGES`（2.6.6） |
| 12 | 400 內部順序與食品類型相關的 422 判斷（修改 BR-12、BR-13） | 解析 → 必填 → 未定義與重複 → 型別與格式 → 清單規則；新增時食品類型不合法則不檢查到期日規則；修正時依物品目前的類型判斷到期日；無標示食品送出相同到期日視為未修正（2.6.6） |
| 13 | 其他 | `30.0` 視為整數；`itemId` 只接受 `^[1-9][0-9]*$`；`clearable` 只接受 `true`、`false`；`owner_label` 只有正規化後為空才回 400（2.6.2、2.6.6） |
| 14 | 無標示食品修正相同到期日 | `cooked`、`raw` 送出與目前相同的 `expires_on` 忽略，不同回 422 `EXPIRY_DATE_NOT_ALLOWED`；格式錯誤仍為 400 `INVALID_DATE_FORMAT`，`null` 仍為 400 `INVALID_PARAMETER`（2.6.6、BR-12） |
| 15 | JSON 重複的鍵 | 400 `INVALID_PARAMETER`；巢狀物件也要檢查（2.6.6） |
| 16 | Query 參數 | 未定義或重複 → 400 `INVALID_PARAMETER`；正規化後為空 → 400；查無資料 → 200 空清單；不適用於 Path 與 Header（2.6.6） |
| 17 | 金鑰 Header 重複 | 同一種金鑰 Header 重複提供 → 400 `CONFLICTING_CREDENTIALS`，與同時提供兩種金鑰相同；須檢查原始 Header 清單（2.6.1） |
| 18 | 訪客重複傳送歷史狀態 | 訪客任一個 `status` 值為 `taken` 或 `cleared` → 先回 403 `HISTORY_FORBIDDEN`；有權限者重複傳送 → 400 `INVALID_PARAMETER`（2.6.6） |
| 19 | 照片驗證順序 | 新增物品與辨識一致：數量 → 格式與內容 → 大小（2.6.6、4.13 節） |
| 20 | 修正的條件式更新 | 狀態條件與更新欄位在同一條 UPDATE 中，依更新筆數判斷，0 筆回 409（BR-29、NFR-07） |
| 21 | 照片中繼資料與重新編碼 | 依 EXIF 方向轉正後以原格式重新編碼，移除所有中繼資料；尺寸上限長邊 16,384 px、總像素 50,000,000；處理後超過 5 MiB 由伺服器壓縮（4.13 節、NFR-04） |
| 22 | CSP 與 Blob URL | `img-src 'self' blob:`，其他 directive 維持原限制（NFR-08） |
| 23 | 管理金鑰與 `GET /settings` | 管理金鑰至少 32 bytes（256 bits）、Base64URL 編碼（至少 43 字元），部署設定保存 SHA-256 雜湊值並以固定時間比較雜湊值；新增僅限管理員的 `GET /settings`，供查看設定與驗證管理金鑰（API 11 條，FR-10） |
| 24 | 同一裝置的兩種金鑰 | 前端以「目前身分」切換，每個請求只附一種金鑰（2.1 節） |
| 25 | 中文字與空白 | 中文字為 NFC 後 Script=Han（含擴充區），不執行 NFKC；前後去除 Unicode 空白，標籤另合併連續的半形空格（4.9 節） |
| 26 | 大小上限 | 照片 5,242,880 bytes；`POST /recognitions` 6,291,456 bytes；`POST /items` 11,534,336 bytes；含等於上限，整體請求含 multipart 額外內容（2.5.1、BR-09） |
| 27 | 時間欄位 | 所有回應的時間欄位一律含 `+08:00`（4.7 節） |
| 28 | 辨識結果的驗證 | `suggested_name` 不合名稱規則設為空；`label_expires_on` 無效設為空且 `date_detected` 為 false；過去的日期照常回傳（4.6 節） |
| 29 | 批次清理的交易與順序 | 同一交易；預期的略過不回滾，未預期錯誤整批回滾並回 500；兩個清單各自依輸入順序（2.5.5、BR-28） |
| 30 | 路由層級錯誤 | 新增 404 `RESOURCE_NOT_FOUND`、405 `METHOD_NOT_ALLOWED`（附 `Allow`）；結尾 `/` 不轉址；同源部署，`HEAD`、`OPTIONS` 回 405（2.5.1、2.5.4） |
| 31 | 401 後的自動重試 | 只在 401 `INVALID_KEY` 時清除金鑰；看板與照片以訪客身分重試一次，私人照片的權限不足依原樣顯示（2.4 節、BR-32） |
| 32 | 其他 | 新鮮度篩選與 `taken`、`cleared` 同時使用回空清單（BR-24）；multipart 檔案欄位送文字 400、空檔 422 `INVALID_IMAGE`；放入日不合法時不比較到期日與放入日；400 依 2.6.2 節的欄位順序；主人標籤開頭比對的說明（BR-25）；物品 ID 可被推測屬已知限制（2.6.5）；設定修改紀錄不加入看板（以 `GET /settings` 查看）；多執行個體時 Redis 為計數唯一依據（4.11 節）；新增範圍外項目（第 9 節） |
| 33 | 影像尺寸的判斷 | 長邊 16,384 px、總像素 50,000,000 與 5 MiB 並存，各防不同風險；以實際解碼出的像素判斷，方向資訊不影響結果；超過一律 422 `INVALID_IMAGE`；前端縮圖是建議行為，不是驗證條件（4.13 節） |
| 34 | 修正物品的鎖定 | 讀取、驗證、更新在同一個交易中；`SELECT … FOR UPDATE` 為主要的並行控制，UPDATE 的狀態條件為額外防護，不互相取代（BR-29） |
| 35 | 批次清理的鎖定 | `item_ids` 排序後依遞增順序取得列鎖；鎖定與清理在同一交易；鎖定後才判斷存在、狀態與是否可清理；輸出依原始順序（2.5.5） |
| 36 | 中文字判斷的實作 | 固定判斷所用的函式庫與 Python 版本；測試擴充區、注音、假名、全形英數等邊界案例；維持 NFC（4.9 節） |
| 37 | 同源部署 | 不支援跨來源存取及 CORS；應用程式路由不提供 `HEAD`、`OPTIONS`（回 405），基礎設施自行處理的請求不在規格範圍（2.5.4、第 9 節） |
| 38 | JSON Body 的合法性 | 非標準常數（`NaN`、`Infinity`、`-Infinity`）與解析後的非有限數值（如 `1e999`）回 400 `INVALID_REQUEST`；重複的鍵維持 400 `INVALID_PARAMETER`，且在整份解析成功後才回報；適用所有 JSON Body 的 API 與巢狀物件；權限檢查仍在解析之前（2.6.6） |
| 39 | 管理金鑰的保存 | SHA-256 雜湊值（64 個小寫十六進位字元）保存於部署設定，不存入資料庫；以 `hmac.compare_digest()` 比較雜湊值；原文不得持久化；啟動時檢查雜湊值，缺漏或格式錯誤不得啟動；更新透過部署設定，不提供 API（2.1 節、NFR-03） |
| 40 | JSON Body 的處理順序 | BOM → 嚴格 UTF-8 → 語法與非標準常數 → 整數 4,300 位與非有限數值 → 未配對的 surrogate（以上 `INVALID_REQUEST`）→ 重複鍵（`INVALID_PARAMETER`）→ 欄位驗證；整數上限由 ChillTag 自行定義，不依賴執行環境預設（2.6.6） |
| 41 | multipart 文字欄位的編碼 | `POST /recognitions`、`POST /items` 的文字欄位與欄位名稱以嚴格 UTF-8 解碼，只接受 `utf-8` 的 `charset`；非法 UTF-8 或未配對的 surrogate 回 400 `INVALID_REQUEST`，在欄位驗證之前；檔案欄位維持原始位元組，不驗證檔名編碼；必須檢查原始位元組，不能只檢查框架解碼後的字串；文字欄位以檔案形式送出回 400 `INVALID_PARAMETER`（2.6.6） |
| 42 | 400 的內部順序 | 解析錯誤 → 重複 → 未定義 → 缺少必填 → 型別與格式 → 清單規則；與解析器的實際處理順序一致，拼錯欄位名稱時回報未定義的欄位（2.6.6） |
| 43 | multipart 的文字與檔案欄位 | 文字欄位帶 `filename`、檔案欄位以文字值送出 → 400 `INVALID_PARAMETER`；未提供 `charset` 預設 UTF-8，提供時只接受 `utf-8`（不分大小寫），`utf8` 等其他值 → 400 `INVALID_REQUEST`（2.6.6） |
| 44 | Content-Type 與 GET 的 Body | JSON API 必須 `application/json`（`charset` 只接受 `utf-8`），multipart API 必須 `multipart/form-data` 帶 `boundary`，不符或缺少 → 400 `INVALID_REQUEST`；GET 帶 Body 時忽略（2.6.6） |
| 45 | Query 字串的編碼 | 百分比解碼後必須是合法的 UTF-8，否則 400 `INVALID_REQUEST`，不以替換字元處理（2.6.6） |
| 46 | 照片 API 的參數順序 | `itemId` 與 `kind` 同時不合法時，依路徑由左到右先回報 `INVALID_ITEM_ID`（2.6.5） |
| 47 | 照片清理與多影格影像 | 照片清理作業第 1 階段以 `SELECT … FOR UPDATE SKIP LOCKED` 選取物品，避免同時執行的作業重複處理；多影格影像只保留第一個影格（4.12、4.13 節） |

---

## 11. 變更紀錄

| 版本 | 日期 | 變更 |
|---|---|---|
| v0.1 | 2026-11-03 | 初稿 |
| v0.2 | 2026-11-07 | LLM 只用於有標示的包裝食品；無標示食品分為熟食類、生鮮類，固定天數，不經 LLM；以「食品類型」固定規則取代 Category Entity，刪除 `GET /categories`；取消 4 碼物品編號，改用標籤、照片、位置照片對應實體物品；確定 MVP 只管一台冰箱。FR、BR 重新編號。 |
| v0.3 | 2026-11-10 | 同步三輪規格釐清（共 58 項）：新增管理清理期限、最長存放天數設定（FridgeSetting、FR-10）、管理清理期限狀態與「可清理」篩選；清理條件改為已過期或已達管理清理期限，並支援批次清理；新增備註欄位；辨識草稿加入是否辨識失敗與照片參照（24 小時、限本人、與上傳照片二擇一）；辨識次數限制；文字欄位 NFC、去空白、字數與字元白名單；照片依實際內容驗證；位置照片、備註、管理清理期限與取走／清理紀錄只給主人與管理員；看板與提醒清單的篩選、排序、剩餘天數規則；提醒改為 168 小時；新增 NFR-06、NFR-07；API 增為 8 條；第 10 節待確認事項全部確認。既有 FR-01～09、BR-01～17 編號不變，新增 FR-10、BR-18～30。 |
| v0.4 | 2026-11-23 | 第 10.2 節 8 項設計調整：新增 2.4 節（身分判定、失敗原因與 HTTP 狀態碼、前端 401 處理）、4.10 節與 RecognitionRequest Entity；刪除 BR-20（照片參照），修改 BR-02、04、09、13、14、16、18、21、22、23、24、26、28、29、30，新增 BR-31～35；修改 FR-02、07、08、09、10；修改 NFR-01、03、04、05、07；API 增為 9 條（新增 `POST /items/{itemId}/take`，`PATCH /items/{itemId}` 只負責修正，清理統一走 `POST /clearances`）；Entity 增為 4 個。 |
| v0.5 | 2026-11-26 | 第 10.3 節 13 項設計調整：新增 4.11 節與 RecognitionDailyCount Entity（5 個 Entity）；2.1 節加入金鑰無效的定義與多裝置使用；2.4 節加入管理金鑰呼叫住戶操作的 403、429 失敗原因代碼與前端處理；4.7 節加入日期格式與日曆運算；修改 FR-06，BR-10、11、14、16、17、21、31、32、33、34，新增 BR-36～39；修改 NFR-01、03、04、05、07，新增 NFR-08（金鑰保存採 localStorage ＋ Header 與 CSP）；第 9 節加入修改標籤與 HttpOnly Cookie。 |
| v0.6 | 2026-11-26 | 修改 BR-13（相同食品類型視為未修改）；新增 2.5 節錯誤回應規格（狀態碼分類、回應格式、錯誤代碼表、判斷順序與辨識 API 流程、批次清理回應、前端錯誤處理）；2.4 節 409 加入 `LABEL_TAKEN`、429 加入 `retry_at`；4.6 節加上欄位英文名稱；BR-39 定為 409；新增 10.4 節。 |
| v0.7 | 2026-11-26 | 新增 2.6 節 API 介面約定（金鑰 Header、請求格式、成功回應、照片欄位、照片 API）；取走改為 `POST /takeouts`；新增 `GET /items/{itemId}/photos/{kind}`（API 增為 10 條）；新增錯誤代碼 `PHOTO_FORBIDDEN`、`PHOTO_NOT_FOUND`；照片回應 `Cache-Control: no-store` 與前端 Blob URL 規則；擁有者金鑰格式（4.1 節、BR-02）；API 前綴 `/api/v1`；所有照片統一以 `fetch` 讀取；單一 `Item` Schema 與欄位分類、依查看者套用可見性、伺服器計算欄位不得由前端決定；`POST /items` 不設定 `Location`；修改 BR-02、BR-23、NFR-03；新增 10.5 節。 |
| v0.8 | 2026-11-27 | 第 10.6 節 47 項：新增 2.6.6 節請求驗證的細節與優先順序（400 內部順序、未定義欄位與重複參數、看板篩選值、新增與修正物品的 422 判斷）、4.12 節待刪除照片（PhotoDeletionTask，Entity 增為 6 個）、4.13 節照片處理（中繼資料移除與重新編碼、尺寸上限）、`GET /settings`（API 增為 11 條）、錯誤代碼 `RESOURCE_NOT_FOUND`、`METHOD_NOT_ALLOWED`（共 42 個）；有效的物品 ID、ID 欄位的 `null`、請求中的 `food_type` 為字串、`{}` 與沒有 Body、400／422 分界、文字欄位型別與文字規則分開、金鑰 Header 重複、管理金鑰規格、精確的大小上限、時間欄位時區、中文字與空白的定義、辨識結果驗證、批次清理的交易與順序、401 後的自動重試；修改 FR-10，BR-01、05、09、12、13、24、25、28、29、31、32、36，NFR-04、05、07、08；第 9 節新增 3 項範圍外。 |
