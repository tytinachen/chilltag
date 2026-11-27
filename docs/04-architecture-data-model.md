# 04 Architecture & Data Model｜ChillTag 分層架構與資料模型

> 狀態：**Design Only**。本次不實作程式、不建資料庫；本文件描述日後實作時的分層、元件與資料表。
> 依據：[`spec.md`](../spec.md) v0.8（NFR-05、NFR-07、第 4 節）、資料模型 [`spec/erm.dbml`](../spec/erm.dbml)。本文件與規格不一致時，以規格為準。
> 需求見 [`01-requirements.md`](01-requirements.md)；API 見 [`02-api-design.md`](02-api-design.md) 與 [`03-openapi.yaml`](03-openapi.yaml)。

---

## 1. 架構總覽

| 項目 | 選擇 | 說明 |
|---|---|---|
| 前端 | 單頁網頁（SPA），手機瀏覽器為主，與 API 同源部署 | 金鑰存在 localStorage，每次請求放在 Header，只附「目前身分」的一種金鑰；照片以 `fetch` 讀取後轉 Blob URL 顯示，因此 CSP 需要 `img-src 'self' blob:`（其他 directive 維持嚴格限制，NFR-08） |
| 後端 | Python ＋ FastAPI | Router Prefix `/api/v1`；分為 Router → Service → Repository 三層（NFR-05） |
| 資料庫 | PostgreSQL | 需要交易、條件式更新、唯一性約束與列鎖（`SELECT … FOR UPDATE`），見第 5.6 節 |
| 照片儲存 | 本機檔案系統或物件儲存服務 | 透過 `PhotoStorage` 介面存取，資料庫只存儲存位置 |
| 辨識服務 | 有免費額度的多模態 LLM（例如 Gemini 或 Ollama 視覺模型） | 透過 `RecognitionClient` 介面呼叫，不綁定供應商（NFR-01），逾時 15 秒（NFR-02） |
| 辨識次數計數 | 單機：資料庫交易與列鎖；多執行個體：Redis Lua Script | 透過 `QuotaCounter` 介面存取（4.11 節、NFR-07） |
| 背景作業 | 定期執行的排程 | 照片清理、辨識請求紀錄清除 |

> **為什麼選 PostgreSQL**：spec 4.11 節要求單機部署時，以同一個資料庫交易鎖定住戶列與全系統計數列，完成辨識額度的原子檢查與占用。PostgreSQL 支援列鎖（`SELECT … FOR UPDATE`）、函式唯一索引（`UNIQUE (LOWER(label))`）與 `CHECK` 約束，能直接落實這些規則；SQLite 沒有列鎖，只能鎖定整個資料庫。前端框架不影響 API 設計，實作時再決定。

```mermaid
flowchart LR
    subgraph Client["瀏覽器（SPA）"]
        UI["畫面"]
        KS["localStorage<br/>擁有者金鑰／管理金鑰"]
    end

    subgraph Server["ChillTag API（FastAPI）"]
        R["Router 層<br/>身分判定、請求解析、HTTP 轉換"]
        S["Service 層<br/>業務規則、交易邊界"]
        P["Repository 層<br/>資料存取"]
        IF["外部介面<br/>RecognitionClient／PhotoStorage／QuotaCounter／Clock"]
        J["背景作業<br/>PhotoCleanupJob／RecognitionRequestCleanupJob"]
    end

    DB[("PostgreSQL")]
    FS[("照片儲存")]
    LLM["多模態 LLM"]
    RD[("Redis<br/>（多執行個體時）")]

    UI -- "HTTPS ＋ X-Owner-Key／X-Admin-Key" --> R
    R --> S
    S --> P
    S --> IF
    P --> DB
    IF --> FS
    IF --> LLM
    IF -. 多執行個體 .-> RD
    J --> S
```

## 2. 分層職責

### 2.1 三層的責任與界線

| 層 | 負責 | 不負責 |
|---|---|---|
| **Router** | 定義 Path 與 Method；從 Header 取出金鑰並判定身分；依 API 檢查允許的身分；解析 JSON、multipart、Query 與 Path Parameter，處理欄位沒帶、空字串與 `null`；呼叫 Service；把 Service 的結果轉成 HTTP 狀態碼與回應 Body；把領域錯誤轉成 `ErrorResponse` | 業務規則（到期日怎麼算、能不能清理）；直接存取資料庫 |
| **Service** | 業務規則與欄位驗證（422，可一次回報多項）；物品存在、物品主人、物品狀態的檢查；計算到期日、開始提醒日、管理清理期限與衍生值；決定交易邊界；協調 Repository 與外部介面；依查看者產生 `Item` | HTTP 細節（狀態碼、Header）；SQL |
| **Repository** | 以參數化查詢讀寫資料表；條件式更新（`WHERE status = 'in_fridge'`）；把資料庫錯誤轉成領域錯誤（例如唯一性約束衝突 → `LabelTakenError`） | 業務判斷；權限 |

**依賴方向只能往下**：Router → Service → Repository／外部介面。Service 不知道 HTTP，Repository 不知道業務規則，因此業務規則可以不經 HTTP 直接測試，資料庫或 LLM 供應商更換時也不影響上層。

### 2.2 錯誤判斷順序在各層的位置

spec 2.5.4 規定了 10 步的判斷順序（[`02-api-design.md`](02-api-design.md) 第 3.8 節），各步驟由下列元件負責：

| 步驟 | 檢查 | 負責元件 |
|:-:|---|---|
| 1～2 | 同時附兩種金鑰或同一種金鑰 Header 重複（400）、金鑰無效（401） | Router：`IdentityResolver` |
| 3 | 身分與操作權限（403） | Router：各路由宣告允許的身分；`HISTORY_FORBIDDEN` 以 `getlist("status")` 讀取所有值，訪客只要任一個值為 `taken` 或 `cleared` 即回 403，**在重複參數檢查之前**判斷 |
| 4 | 請求結構、必要欄位、日期解析、ID 格式（400） | Router：`RequestParser` |
| 5～7 | 物品存在（404）、物品主人（403）、物品狀態（409） | Service |
| 8 | 業務規則與欄位驗證（422） | Service：`TextNormalizer`、`ItemRules` |
| 9 | 唯一性（409，只有登記標籤） | Service 先查詢；Repository 把唯一性約束衝突轉成同一個錯誤 |
| 10 | 辨識次數（429） | Service：`QuotaCounter` |

**實作注意：由程式控制驗證順序**

FastAPI 把 Pydantic Model 宣告為路由的 Body 參數、把 Path 或 Query 宣告為 `int`、`bool` 時，會在進入路由前先驗證，失敗時一律回 422，而且早於權限檢查。這與 spec 不同：格式錯誤應為 400，排在 401、403 之後；422 只用於業務規則。因此有嚴格判斷順序的 API 採用「延後解析」：

1. 路由**不直接**以 Pydantic Model 作為 Body 參數，改以 FastAPI 的 `Request` 接收原始請求；Path 的 `itemId` 與 Query 參數也以字串接收。
2. 先執行 `IdentityResolver`（金鑰、身分）與路由宣告的權限檢查（第 1～3 步）。
3. 通過後，`RequestParser` 才讀取並解析請求（第 4 步，順序依 spec 2.6.6）：
   0. 檢查 Content-Type：JSON API 必須是 `application/json`（`charset` 只接受 `utf-8`），multipart API 必須是 `multipart/form-data` 且帶 `boundary`，否則回 `INVALID_REQUEST`；`GET` 類 API 不檢查、也不讀取 Body。Query 字串由共用的 Query 解析器（見下方）從原始位元組嚴格解碼，不使用框架已解碼的 `request.query_params`。
   1. 讀取 Body。multipart 以共用的 multipart 解析器（見下方）保留原始位元組並嚴格以 UTF-8 解碼文字欄位，編碼錯誤回 `INVALID_REQUEST`；JSON 以共用的 JSON 解析器（見下方）解析。要求 JSON 的 API 沒有 Body、JSON 無法解析、含非標準常數或非有限數值、或不是物件時，回 `INVALID_REQUEST`；`{}` 是合法的物件，例如空的 `PATCH`。
   2. 解析成功後，先檢查重複：JSON 解析器記錄到重複的鍵（含巢狀物件）、Query 或 multipart 同一名稱出現多次，回 `INVALID_PARAMETER`。
   3. 再以 API 的欄位清單找出未定義的欄位：明確規定忽略的欄位先移除，其餘未定義的欄位回 `INVALID_PARAMETER`。
   4. 最後以 Pydantic 的 `model_validate()`（strict）驗證必填與基本型別，以共用的 ID 解析器、日期解析器檢查 ID 與日期。
4. 交給 Service 檢查物品存在、主人、狀態，再驗證業務規則（第 5～10 步）。

這些步驟拆成共用元件，不在每個路由重複撰寫：`IdentityResolver` 與權限檢查做成共用依賴，`RequestParser` 負責解析與結構驗證，`ErrorHandler` 統一轉換錯誤。

**統一的錯誤轉換層**：錯誤代碼不能只由 Pydantic 或 FastAPI 自動決定。`RequestParser` 與 Service 只產生帶 `code`、`field`、`reason` 的領域錯誤，由 `ErrorHandler` 統一轉成 HTTP 回應：

| 錯誤來源 | HTTP | 代碼 |
|---|:-:|---|
| JSON 或 multipart 解析、基本結構錯誤 | 400 | `INVALID_REQUEST`、`MISSING_REQUIRED_FIELD`、`INVALID_PARAMETER` |
| 物品 ID 欄位存在但無效（含 `null`） | 400 | `INVALID_ITEM_ID` |
| 日期格式錯誤 | 400 | `INVALID_DATE_FORMAT` |
| 業務規則錯誤 | 422 | 對應的錯誤代碼，可一次回報多項 |
| 不可修改欄位帶入合法的不同值 | 422 | `FOOD_TYPE_NOT_MODIFIABLE` |

FastAPI 預設的 `RequestValidationError` 處理器也要覆寫，不能一律轉成 400 或 422；正常流程中路由不會觸發它，覆寫是為了避免遺漏時回傳框架預設格式。

**驗證分工**：

| 驗證內容 | 階段 | 結果 |
|---|---|---|
| JSON 是否有效、是否為物件；multipart 是否合法 | 結構解析 | 400 `INVALID_REQUEST` |
| 無條件必填的欄位是否存在（例如 `label`、`name`、`updated_by`、`item_id`、`item_ids`） | 結構驗證（Pydantic 必填） | 400 `MISSING_REQUIRED_FIELD` |
| 未定義的欄位、重複的參數或鍵 | 結構驗證（`RequestParser`） | 400 `INVALID_PARAMETER`；重複的照片欄位為 422 `TOO_MANY_IMAGES` |
| 欄位是否為正確的基本型別、是否為不允許的 `null` | 結構驗證（strict） | 400 `INVALID_PARAMETER` |
| 物品 ID 的型別、格式與範圍，含 `null`（`itemId`、`item_id`、`item_ids` 及其元素） | 結構驗證（ID 解析器） | 400 `INVALID_ITEM_ID` |
| 日期是否符合 `YYYY-MM-DD` 且為存在的日期 | 結構驗證（日期解析器） | 400 `INVALID_DATE_FORMAT` |
| 文字是否空白、長度、字元白名單 | 業務驗證（`TextNormalizer`） | 422 `INVALID_TEXT` |
| `max_storage_days` 是否為整數、是否在 1～365 | 業務驗證 | 422 `INVALID_MAX_STORAGE_DAYS` |
| `food_type` 是否缺少、是否為合法值；修正時是否不同 | 業務驗證（`ItemRules`） | 422 `INVALID_FOOD_TYPE`（`MISSING`、`UNSUPPORTED`）、`FOOD_TYPE_NOT_MODIFIABLE` |
| 包裝食品是否缺少 `expires_on`、無標示食品是否帶了不同的 `expires_on` | 業務驗證（`ItemRules`，依食品類型） | 422 `EXPIRY_DATE_REQUIRED`、`EXPIRY_DATE_NOT_ALLOWED` |

`food_type`、`expires_on`、`label_expires_on` 的錯誤不能只看欄位值決定，還要先看食品類型與 API 情境。`ItemRules` 依 spec 2.6.6 的順序判斷：

- 新增時先確認 `food_type` 合法，才套用該類型的到期日規則；類型不合法時不檢查到期日。
- 修正時依物品**目前的**類型判斷到期日，不依請求帶入的 `food_type`。

文字欄位的型別驗證與文字規則分開（以 `updated_by` 為例）：

| 輸入 | 階段 | 結果 |
|---|---|---|
| 欄位不存在 | 結構驗證（Pydantic 必填） | 400 `MISSING_REQUIRED_FIELD` |
| `"updated_by": 123` | 結構驗證（strict `str`） | 400 `INVALID_PARAMETER` |
| `"updated_by": ""` | 業務驗證（`TextNormalizer`） | 422 `INVALID_TEXT`（`reason: EMPTY`） |
| `"updated_by": "   "` | 業務驗證（去除空白後為空） | 422 `INVALID_TEXT`（`reason: EMPTY`） |

**Pydantic 實作注意**：只把 `int` 改成 `float` 並不夠。例如：

```python
class SettingsRequest(BaseModel):
    max_storage_days: float
    updated_by: str
```

以 Pydantic 2.9 實測，預設（lax）模式會把字串 `"30"` 轉成 `30.0`、把 `true` 轉成 `1.0` 並視為通過，與「不是數字回 400」的文件說明不一致。結構模型應該：

| 原則 | 做法（括號內為 Pydantic 2.9.2、FastAPI 0.115 的實測結果） |
|---|---|
| 只負責基本型別與可解析性 | 使用 `ConfigDict(strict=True)`（`"30"`、`true`、`null` 都回 `float_type`；`30`、`1.5` 通過並交給業務驗證） |
| 不提前攔截業務規則 | `max_storage_days` 不使用 `Field(ge=1, le=365)`、`StrictInt`；文字欄位不使用 `min_length`、`max_length`、`pattern`；`food_type` 宣告為 `str`，不用 `Literal` 或 `Enum` |
| 無條件必填可以宣告為必填 | 缺少時回 `missing`，對應 400 `MISSING_REQUIRED_FIELD`，符合 spec（空字串 `""` 會通過，交給業務驗證） |
| 條件式必填宣告為選填 | `food_type`、`expires_on` 交給 `ItemRules` |
| `PATCH` 區分「沒帶」與 `null` | 選填欄位寫成 `name: str = None`（沒帶時不在 `model_fields_set` 中；送 `null` 回 `string_type`）。**不要**寫成 `Optional[str] = None`，否則 `null` 會被接受 |
| 未定義的欄位 | 使用 `extra="forbid"`（回 `extra_forbidden`，對應 `INVALID_PARAMETER`）；明確規定忽略的欄位須在驗證前移除，否則也會被拒絕 |
| 重複的鍵與參數 | `model_validate_json()` 遇到重複的鍵會**默默取最後一個值**（實測 `{"item_id":1,"item_id":2}` 得到 2），因此先以 `json.loads(object_pairs_hook=…)` 偵測重複，再以 `model_validate()` 驗證（strict 模式下規則相同）；FastAPI 的一般 Query 參數同樣只取一個值，須以 `request.query_params.getlist()` 檢查 |
| 日期由共用解析器處理 | 日期欄位宣告為字串，由日期解析器嚴格比對 `YYYY-MM-DD` 並檢查日曆日期，JSON 與 multipart 共用（Pydantic 的 `date` 在 lax 模式接受 `"2026-11-14T00:00:00"`） |
| 物品 ID 由共用解析器處理 | strict `int` 會讓 `0`、`-3` 與超過 `BIGINT` 的值通過，`1.0` 則回 `int_type`；Path 的 `int` 會接受 `-1`、`007`。ID 解析器檢查型別、`null`、範圍與 Path 的 `^[1-9][0-9]*$` |
| Query 的布林值自行解析 | FastAPI 的 `bool` Query 會把 `yes`、`1`、`on`、`TRUE` 都當成 `true`；`clearable` 以字串接收，只接受 `true`、`false` |

**Pydantic 錯誤類型的轉換**：

| 條件 | 代碼 |
|---|---|
| `json_invalid`（含沒有 Body）、`model_type`（JSON 不是物件） | `INVALID_REQUEST` |
| `missing` | `MISSING_REQUIRED_FIELD` |
| 錯誤位置是 `item_id`、`item_ids` 或其元素，不論錯誤類型（含 `null`、`int_type`、`list_type`）；ID 解析器的錯誤 | `INVALID_ITEM_ID` |
| 日期解析器的錯誤 | `INVALID_DATE_FORMAT` |
| `extra_forbidden`、重複的鍵或參數 | `INVALID_PARAMETER` |
| 其餘型別錯誤（`string_type`、`float_type` 等），含不允許的 `null` | `INVALID_PARAMETER` |

multipart 的文字欄位一律以字串送達，結構驗證檢查欄位是否存在、是否重複、檔案欄位是否為檔案；其餘交給業務驗證。

`number` 是 OpenAPI 文件層的型別；實作時必須確認框架沒有額外的型別強制轉換，文件說明才會和實際行為一致。

**共用的 multipart 解析器**：`POST /recognitions` 與 `POST /items` 不使用 `request.form()`。Starlette 的 `FormData` 已經是解碼後的結果，實測遇到非法 UTF-8 會改用 latin-1 解碼而不報錯（`\xff\xfe` 變成 `ÿþ`），無法再判斷原始位元組是否合法。因此以 `await request.body()` 取得原始內容，交給 python-multipart 的底層解析器，在解析階段保留並檢查每個 part 的原始位元組：

```python
try:
    from python_multipart.multipart import MultipartParser, parse_options_header
except ImportError:                                    # python-multipart 0.0.12 的模組名稱為 multipart
    from multipart.multipart import MultipartParser, parse_options_header

class InvalidRequestError(Exception): ...              # → 400 INVALID_REQUEST

FILE_FIELDS = {"item_photo", "location_photo", "photo"}   # 欄位種類依 API 定義，不依是否帶 filename

def parse_multipart(body: bytes, content_type: str):
    _, params = parse_options_header(content_type)
    if b"boundary" not in params:
        raise InvalidRequestError("INVALID_REQUEST")
    parts, cur = [], {}
    def on_part_begin(): cur.clear(); cur.update(headers={}, data=bytearray(), hname=b"", hval=b"")
    def on_header_field(d, s, e): cur["hname"] += d[s:e]
    def on_header_value(d, s, e): cur["hval"] += d[s:e]
    def on_header_end():
        cur["headers"][cur["hname"].lower()] = cur["hval"]; cur["hname"] = b""; cur["hval"] = b""
    def on_part_data(d, s, e): cur["data"] += d[s:e]
    def on_part_end(): parts.append((dict(cur["headers"]), bytes(cur["data"])))
    parser = MultipartParser(params[b"boundary"], callbacks=dict(
        on_part_begin=on_part_begin, on_header_field=on_header_field,
        on_header_value=on_header_value, on_header_end=on_header_end,
        on_part_data=on_part_data, on_part_end=on_part_end))
    try:
        parser.write(body); parser.finalize()
    except Exception:
        raise InvalidRequestError("INVALID_REQUEST")       # multipart 結構不合法
    fields = []                                            # (name, kind, value)；重複與未定義欄位之後再檢查
    for headers, data in parts:
        _, disp = parse_options_header(headers.get(b"content-disposition", b""))
        try:
            name = disp[b"name"].decode("utf-8")           # 4. 欄位名稱必須是 UTF-8
        except (KeyError, UnicodeDecodeError):
            raise InvalidRequestError("INVALID_REQUEST")
        has_filename = b"filename" in disp
        if name in FILE_FIELDS:                            # 6. 檔案欄位：不論是否帶 filename 都不解碼
            fields.append((name, "file" if has_filename else "file_as_text", data)); continue
        if has_filename:                                   # 文字欄位或未定義欄位以檔案形式送出
            fields.append((name, "text_as_file", data)); continue
        _, ct = parse_options_header(headers.get(b"content-type", b"text/plain"))
        charset = ct.get(b"charset")
        if charset is not None and charset.lower() != b"utf-8":
            raise InvalidRequestError("INVALID_REQUEST")   # 3. 只接受 utf-8
        try:
            text = data.decode("utf-8")                    # 2. 嚴格 UTF-8，不用 errors="replace"
        except UnicodeDecodeError:
            raise InvalidRequestError("INVALID_REQUEST")   # 5. 非法位元組
        if any("\ud800" <= ch <= "\udfff" for ch in text):
            raise InvalidRequestError("INVALID_REQUEST")   # 5. 未配對的 surrogate（多一層防護）
        fields.append((name, "text", text))
    return fields   # 之後依 400 內部順序檢查：重複 → 未定義 → 必填 → 型別（file_as_text、text_as_file → INVALID_PARAMETER）
```

- 只對文字欄位與未定義的欄位做 UTF-8 解碼；API 定義的檔案欄位不論是否帶 `filename` 都不解碼，照片位元組（例如 JPEG 開頭的 `0xFF`）不受影響。文字欄位帶 `filename`、檔案欄位不帶 `filename` 時標記起來，在型別檢查階段回 `INVALID_PARAMETER`。
- 以 python-multipart 0.0.12 實測：合法 UTF-8 與宣告 `charset=UTF-8` 的欄位通過；`\xff\xfe`、被編碼成位元組的 surrogate（`ED A0 80`）、`charset=big5`、非 UTF-8 的欄位名稱都回 `INVALID_REQUEST`；照片含 `0xFF`、檔名不是 UTF-8 時照常解析。
- python-multipart 的版本也固定在依賴管理中；新版本的模組名稱為 `python_multipart`，舊版本為 `multipart`。
- 整體請求大小已由反向代理限制（413，6 MiB／11 MiB），因此一次讀入記憶體解析是可接受的。

**共用的 Query 解析器**：實測 Starlette 會把 Query 中的非法 UTF-8 替換成 U+FFFD（`owner_label=%FF305` 變成 `�305`）而不報錯，因此從 `request.scope["query_string"]` 的原始位元組自行解析：

```python
from urllib.parse import unquote_to_bytes

def parse_query(raw: bytes) -> list[tuple[str, str]]:
    pairs = []
    for part in raw.split(b"&"):
        if not part:
            continue
        key, _, value = part.partition(b"=")
        try:
            k = unquote_to_bytes(key.replace(b"+", b" ")).decode("utf-8")
            v = unquote_to_bytes(value.replace(b"+", b" ")).decode("utf-8")
        except UnicodeDecodeError:
            raise InvalidRequestError("INVALID_REQUEST")   # 不以替換字元處理
        if any("\ud800" <= ch <= "\udfff" for ch in k + v):
            raise InvalidRequestError("INVALID_REQUEST")
        pairs.append((k, v))
    return pairs        # 保留重複；看板先做歷史紀錄權限檢查，再檢查重複與未定義的參數
```

**共用的 JSON 解析器**：所有接受 JSON Body 的 API 都使用同一個解析器，依 spec 2.6.6 節的 7 步處理，不在個別 API 分別處理。Python 標準的 `json.loads()` 預設會接受 UTF-16、UTF-8 BOM、`NaN`、`Infinity`，並把 `1e999` 解析成 `float('inf')`，因此要自行檢查：

```python
import json, math

MAX_INT_DIGITS = 4300                          # spec 2.6.6 自行定義的上限，不依賴 Python 預設

class InvalidRequestError(Exception): ...      # → 400 INVALID_REQUEST
class DuplicateKeyError(Exception): ...        # → 400 INVALID_PARAMETER；不繼承 ValueError

def reject_constant(value: str):
    raise ValueError(f"Invalid JSON constant: {value}")

def parse_finite_float(value: str):
    number = float(value)
    if not math.isfinite(number):
        raise ValueError("Non-finite JSON number")
    return number

def parse_bounded_int(value: str):
    if len(value.lstrip("-")) > MAX_INT_DIGITS:
        raise ValueError("Integer too long")
    return int(value)

def has_unpaired_surrogate(s: str) -> bool:
    return any("\ud800" <= ch <= "\udfff" for ch in s)   # 正確配對的 surrogate 已被合併成一個字元

def contains_bad_string(value) -> bool:
    if isinstance(value, str):
        return has_unpaired_surrogate(value)
    if isinstance(value, dict):
        return any(has_unpaired_surrogate(k) or contains_bad_string(v) for k, v in value.items())
    if isinstance(value, list):
        return any(contains_bad_string(v) for v in value)
    return False

def parse_json(body: bytes):
    if body.startswith(b"\xef\xbb\xbf"):                  # 1. UTF-8 BOM
        raise InvalidRequestError("INVALID_REQUEST")
    try:
        text = body.decode("utf-8")                         # 2. 嚴格 UTF-8
    except UnicodeDecodeError:
        raise InvalidRequestError("INVALID_REQUEST")
    duplicated = False
    def check_duplicate_keys(pairs):
        nonlocal duplicated
        keys = [k for k, _ in pairs]
        if len(keys) != len(set(keys)):
            duplicated = True                               # 只記錄，第 6 步才回報
        return dict(pairs)
    try:
        data = json.loads(text,                             # 3. 語法、4. 數值
                          parse_constant=reject_constant,
                          parse_float=parse_finite_float,
                          parse_int=parse_bounded_int,
                          object_pairs_hook=check_duplicate_keys)
    except ValueError:
        raise InvalidRequestError("INVALID_REQUEST")
    if contains_bad_string(data):                           # 5. 未配對的 surrogate
        raise InvalidRequestError("INVALID_REQUEST")
    if duplicated:                                          # 6. 重複的鍵
        raise DuplicateKeyError("INVALID_PARAMETER")
    return data                                             # 7. 交給欄位與業務驗證
```

- **整數位數**：`parse_bounded_int` 在轉成 `int` 前先數位數，規格的上限由程式自己決定。以 Python 3.13 實測，部署環境若以 `sys.set_int_max_str_digits()` 把解譯器上限調得比 4,300 低，沒超過規格上限的整數也會被拒絕；因此應用程式啟動時要確認解譯器的上限為 0（不限制）或不低於 4,300，否則不啟動。
- **編碼**：沒有 BOM 的 UTF-16-LE、UTF-32-LE 可能「成功」以 UTF-8 解碼（NUL 位元組也是合法的 UTF-8），但會在第 3 步因語法錯誤被拒絕，結果同樣是 `INVALID_REQUEST`。
- **surrogate**：`object_pairs_hook` 不會單獨檢查陣列中的字串，因此解析完成後遞迴檢查所有的鍵與字串值。
- 重複的鍵只記錄、在第 6 步才回報，所有 `INVALID_REQUEST` 都優先於它；`DuplicateKeyError` 不繼承 `ValueError`，避免被一起轉成 `INVALID_REQUEST`。
- spec 2.6.6 節的測試案例表都應納入單元測試。
- 解析器在 2.5.4 第 1～3 步（金鑰、身分、權限）之後才執行，不改變既有的錯誤順序。

**管理金鑰的部署設定**：應用程式啟動時讀取管理金鑰的雜湊值（例如環境變數 `CHILLTAG_ADMIN_KEY_SHA256`），確認存在且為 64 個小寫十六進位字元，否則不啟動服務。部署者產生金鑰與雜湊值時，金鑰原文只交給管理員，不寫入任何設定檔、資料庫或日誌；更換管理金鑰時更新這個設定並重新部署。

**路由層級的錯誤**：FastAPI 預設的 404、405 回應是 `{"detail": …}`，路徑結尾多了 `/` 時會 307 轉址（以 FastAPI 0.115 實測）。因此：

- 建立應用程式時設定 `redirect_slashes=False`，讓 `/items/` 回 404，不轉址。
- 覆寫 404、405 的例外處理，回 `ErrorResponse`：`RESOURCE_NOT_FOUND`、`METHOD_NOT_ALLOWED`；405 保留 `Allow` 標頭。
- 資源層級的 `ITEM_NOT_FOUND`、`PHOTO_NOT_FOUND` 由 Service 產生，與路由層級的 404 分開。

**中文字的判斷**：Python 標準的 `re` 不支援 Unicode Script 屬性，因此以第三方套件 `regex` 判斷：

```python
import regex
HAN = regex.compile(r"\p{Script=Han}+")
```

- `regex` 與 Python 的版本都固定在依賴管理中（例如 `requirements.txt` 寫明 `regex==2024.9.11`），Script 的範圍才不會因部署環境的 Unicode 版本不同而改變。
- 維持 NFC 正規化，不改用 NFKC，避免全形英數被轉成允許的半形字元。
- 單元測試涵蓋邊界案例，確認只有規格允許的文字通過：CJK 擴充區漢字通過；注音、平假名、片假名、全形英數不通過。
實測（`regex` 2024.9.11）：擴充 B 區的 U+20000、相容漢字 U+FA0E、康熙部首 U+2F08 都屬於 Han；注音 U+3105、平假名、片假名、全形英數不屬於。

### 2.3 橫切元件

| 元件 | 層 | 職責 |
|---|---|---|
| `IdentityResolver` | Router（FastAPI Dependency） | 以 `request.headers.getlist()` 或原始 Header 清單（ASGI `scope["headers"]`）讀 `X-Owner-Key`、`X-Admin-Key`；實測 FastAPI 0.115 收到兩個 `X-Owner-Key` 時，`request.headers.get()` 只回傳第一個值、不會報錯；空白視為沒有提供；同一種金鑰出現多次、或值含逗號（代理合併後的形式）回 `CONFLICTING_CREDENTIALS`；計算擁有者金鑰的 SHA-256，經 `ResidentRepository` 查詢住戶；管理金鑰則先對收到的金鑰計算 SHA-256，再以 `hmac.compare_digest()` 比較計算結果與部署設定中保存的雜湊值（比較雜湊值，不比較原始字串，避免一般字串比較的時間差異）；原始金鑰不儲存、不記錄；產生 `Viewer`（訪客／住戶／管理員）。錯誤回應與日誌不得記錄金鑰明文（NFR-03） |
| `ErrorHandler` | Router | 把 Service 拋出的領域錯誤（帶 `code`、`field`、`reason`）轉成 HTTP 狀態碼與 `ErrorResponse`；未預期的例外回 500，不回傳堆疊資訊 |
| `TextNormalizer` | Service | NFC 正規化（不做 NFKC）→ 去除前後的 Unicode 空白（Python 的 `str.strip()` 會去除 Tab、換行、全形空白、NBSP，符合 spec）→ 只有標籤與主人標籤篩選值再把連續的 U+0020 合併為一個（不可用 `\s+`，否則中間的 Tab 會被變成空格而通過）→ 以 Unicode 字元數檢查長度 → 字元白名單；回傳正規化後的值或 `INVALID_TEXT`（附 `reason`）（spec 4.9 節） |
| `ItemRules` | Service | 食品類型規則（保存天數、提醒天數）、到期日與到期日來源、開始提醒日、管理清理期限、新鮮度、管理清理期限狀態、剩餘天數、可清理；日期加減以日曆計算 |
| `ItemSerializer` | Service | 依 `Viewer` 把 `FoodItem` 轉成 `Item`：決定省略或 `null`，照片欄位轉成 `/api/v1/items/{id}/photos/{kind}`（[`02-api-design.md`](02-api-design.md) 第 3.5 節）。所有回傳 `Item` 的 API 都使用這一個函式 |
| `Clock` | 外部介面 | 提供「現在」與「今天（Asia/Taipei）」；測試時可固定日期，對應 feature 的「Given 今天是 …」 |

## 3. 元件清單

### 3.1 Router

| Router | API | 允許的身分 |
|---|---|---|
| `ResidentRouter` | `POST /residents` | 訪客 |
| `RecognitionRouter` | `POST /recognitions` | 住戶 |
| `ItemRouter` | `POST /items`、`GET /items`、`PATCH /items/{itemId}` | 住戶；看板為所有人 |
| `PhotoRouter` | `GET /items/{itemId}/photos/{kind}` | 所有人（可見範圍由 Service 判斷） |
| `TakeoutRouter` | `POST /takeouts` | 住戶 |
| `ReminderRouter` | `GET /reminders` | 住戶 |
| `ClearanceRouter` | `POST /clearances` | 管理員 |
| `SettingRouter` | `GET /settings`、`PATCH /settings` | 管理員 |

### 3.2 Service

| Service | 主要方法 | 規則（BR） |
|---|---|---|
| `ResidentService` | `register(label)` | 標籤驗證、唯一性、金鑰產生與雜湊（BR-01、02、39） |
| `RecognitionService` | `recognize(resident, photo)` | 照片驗證、原子額度檢查與占用、呼叫辨識服務、失敗轉成草稿（BR-06、07、09、21、33、34、38） |
| `ItemService` | `create(resident, form)`、`update(resident, itemId, patch)`、`takeOut(resident, itemId)` | 新增與修正規則、條件式取走（BR-08～14、22、29、30、35） |
| `BoardService` | `list(viewer, filters)` | 篩選、可見範圍、排序（BR-16、23～27） |
| `ReminderService` | `list(resident)` | 列入條件與排序（BR-17、27） |
| `ClearanceService` | `clear(admin, itemIds, clearedBy)` | 批次驗證、逐筆條件式清理、略過原因（BR-15、28、29） |
| `SettingService` | `get(admin)`、`update(admin, days, updatedBy)` | 天數範圍、相同值不更新紀錄（BR-22）；`get` 也用於新裝置驗證管理金鑰 |
| `PhotoService` | `read(viewer, itemId, kind)` | 照片可見範圍與判斷順序（BR-23、36；spec 2.6.5） |

### 3.3 Repository

| Repository | 資料表 | 重要操作 |
|---|---|---|
| `ResidentRepository` | `Resident` | 依雜湊值查詢住戶；新增住戶（唯一性約束衝突轉成 `LabelTakenError`）；依 ID 鎖定住戶列 |
| `FoodItemRepository` | `FoodItem` | 新增；依 ID 查詢；看板與提醒清單查詢；更新可修正欄位；條件式取走與清理；查詢滿 30 天且仍有照片的物品並清空照片欄位 |
| `FridgeSettingRepository` | `FridgeSetting` | 讀取唯一一筆設定；更新 |
| `RecognitionRequestRepository` | `RecognitionRequest` | 計算住戶當天與 60 秒內的筆數；新增；刪除過期紀錄 |
| `RecognitionDailyCountRepository` | `RecognitionDailyCount` | 鎖定或建立當天的計數列；加一 |
| `PhotoDeletionTaskRepository` | `PhotoDeletionTask` | 新增待刪除紀錄；查詢尚未完成的紀錄；記錄嘗試與完成 |

### 3.4 外部介面

| 介面 | 方法 | 實作 |
|---|---|---|
| `RecognitionClient` | `recognize(image) → {name?, expires_on?}` | Gemini API、Ollama 等；逾時 15 秒視為失敗 |
| `PhotoStorage` | `save(bytes, mime) → key`、`open(key)`、`delete(key)` | 本機檔案系統或物件儲存；儲存位置由伺服器產生且不重複使用（不使用使用者提供的檔名）；`delete` 在檔案已不存在時視為成功，可重複呼叫（BR-36） |
| `QuotaCounter` | `tryAcquire(residentId, now) → OK／USER_DAILY_LIMIT／GLOBAL_DAILY_LIMIT／USER_MINUTE_LIMIT` | 單機：資料庫交易與列鎖；多執行個體：Redis Lua Script |
| `Clock` | `now()`、`today()` | 系統時鐘（Asia/Taipei）；測試用固定時鐘。回應中的時間欄位一律以 `+08:00` 輸出 |
| `ImageProcessor` | `process(bytes) → {bytes, format, width, height}` | 依 spec 4.13 節處理照片：檢查是否為 0 byte、magic bytes 與 MIME、原始大小 ≤ 5,242,880 bytes；只讀標頭檢查長邊 ≤ 16,384 px、總像素 ≤ 50,000,000，才完整解碼，解碼後再以實際像素尺寸確認一次（不信任任何外部提供的尺寸；方向資訊不影響長邊與總像素）；依 EXIF 方向轉正；多影格影像（APNG、MPO）只保留第一個影格；以原格式重新編碼、不保留任何中繼資料、輸出 sRGB；重新驗證輸出，超過 5 MiB 時降低 JPEG 品質或縮小尺寸。物品照片、位置照片、辨識用照片都先經過這個元件，才交給 `PhotoStorage` 或 `RecognitionClient` |

### 3.5 背景作業

| 作業 | 處理對象（依保留期限判斷） | 做法 | 規則 |
|---|---|---|---|
| `PhotoCleanupJob` 第 1 階段：停止提供 | `status = taken` 且 `taken_at + 30 × 24 小時 ≤ 現在`，或 `status = cleared` 且 `cleared_at + 30 × 24 小時 ≤ 現在`，而且照片欄位仍有值的物品；`in_fridge` 的物品永遠不處理 | 在**同一個交易**中以 `SELECT … FOR UPDATE SKIP LOCKED` 選取物品（同時執行的另一份作業會略過已鎖定的列，不會重複寫入 `PhotoDeletionTask` 而撞上 `storage_key` 的唯一索引），把照片欄位設為 `NULL`，並為每個照片檔案新增一筆 `PhotoDeletionTask`；提交後看板與照片 API 立即不再提供照片 | BR-36、spec 4.12 節 |
| `PhotoCleanupJob` 第 2 階段：刪除檔案 | `completed_at` 為空的 `PhotoDeletionTask` | 呼叫 `PhotoStorage.delete`；成功記錄 `completed_at`，失敗更新 `attempts`、`last_attempt_at`，下次重試 | BR-36、spec 4.12 節 |
| `RecognitionRequestCleanupJob` | 計入日（Asia/Taipei）隔天結束後的 `RecognitionRequest`，也就是 `requested_at` 的台灣日期早於「今天 − 1 天」的紀錄 | 依條件刪除；不是每次執行都清空資料表 | 4.10 節 |

**為什麼照片清理採用待刪除紀錄（Outbox）**：原本 BR-36 規定「先刪檔、再清欄位」，刪檔失敗時欄位維持原值。這樣檔案不會無人追蹤，但會讓使用者看到不一致：

- 刪檔成功、清欄位前中斷：看板仍回傳照片路徑，照片 API 卻回 404。
- 刪檔持續失敗：滿 30 天後照片仍持續提供給主人與管理員。

改為先在交易中清除資料庫引用、同時寫入待刪除紀錄，再非同步刪檔：

| 項目 | 結果 |
|---|---|
| 使用者看到的狀態 | 交易提交的瞬間，看板與照片 API 同時不再提供照片，符合「照片存在才出現欄位」（spec 2.6.4） |
| 刪檔失敗 | 最多暫時留下沒有被引用、但仍由待刪除紀錄追蹤的檔案；不會讓使用者看到失效照片 |
| 程序中斷 | 第 1 階段是單一交易，不會只完成一半；第 2 階段的紀錄仍在，下次繼續 |
| 重複執行 | 第 1 階段只處理照片欄位仍有值的物品；第 2 階段只處理未完成的紀錄，且檔案已不存在視為成功 |
| 前提 | 儲存位置由伺服器產生且不重複使用，因此刪除舊檔不會影響其他物品的照片 |
| 代價 | 多一張技術用資料表；需要監看 `attempts` 持續增加、長期未完成的紀錄 |

**刪除與否只看保留期限，不看排程**：

- 執行頻率屬於實作排程，不是 API 的對外行為，也不是使用者可以依賴的精確清理時間。
- 不論排程多久執行一次，都只處理已超過保留期限的資料：照片不會因為「作業又執行了一次」就被提前刪除，辨識紀錄也不會在每天執行時被無條件清空。
- 照片在第 1 階段執行前，仍依可見範圍提供；執行後照片 API 回 404 `PHOTO_NOT_FOUND`。

**可重複執行（冪等）**：同一筆資料被處理兩次，或作業中途中斷後重跑，都不應造成錯誤。

- 第 1 階段的條件包含「照片欄位仍有值」，已處理過的物品不會再產生待刪除紀錄。
- 第 2 階段只處理 `completed_at` 為空的紀錄；檔案已不存在時，`PhotoStorage.delete` 視為成功。
- 辨識紀錄以條件刪除，重複執行只是刪除 0 筆。
- 已完成的 `PhotoDeletionTask` 可以保留一段時間供稽核，也可以清除，屬於資料清理策略。

**全系統每日計數：換日與清除是兩件事**

| 事項 | 性質 | 做法 |
|---|---|---|
| 每日額度換日 | 正確性要求，必須確保每日額度正確 | `RecognitionDailyCount` 以 `count_date`（Asia/Taipei 日期）為 PK；台灣時間 00:00 之後的請求自然讀寫新日期的那一列，不需要排程「歸零」，也不受背景作業是否執行影響 |
| 清除已過去日期的計數列 | 資料清理策略，不是規格要求 | 過去日期的計數列不再影響額度判斷，可以保留最近一段時間作為使用量紀錄，也可以由 `RecognitionRequestCleanupJob` 一併清除；不必在換日時立即刪除 |

## 4. Request Flow

### 4.1 核心 API：辨識包裝照片 `POST /recognitions`（亮點）

```mermaid
sequenceDiagram
    autonumber
    actor U as 住戶
    participant R as RecognitionRouter
    participant ID as IdentityResolver
    participant S as RecognitionService
    participant Q as QuotaCounter
    participant DB as PostgreSQL
    participant AI as RecognitionClient

    U->>R: POST /api/v1/recognitions（photo, X-Owner-Key）
    R->>ID: 解析金鑰
    ID->>DB: 以 SHA-256 雜湊值查詢 Resident
    DB-->>ID: Resident 7
    ID-->>R: Viewer = 住戶 7
    R->>R: 檢查身分為住戶、解析 multipart、確認有 photo
    R->>S: recognize(住戶 7, photo)
    S->>S: ImageProcessor：數量、JPEG／PNG、≤ 5 MiB、尺寸上限；轉正並移除中繼資料
    S->>Q: tryAcquire(7, now)
    Q->>DB: BEGIN；鎖定 Resident 7 列與當天 RecognitionDailyCount 列
    Q->>DB: 計算個人當天筆數、60 秒內筆數、全系統當天次數
    Q->>DB: 都未達上限：INSERT RecognitionRequest；count + 1；COMMIT
    Q-->>S: OK
    S->>AI: recognize(photo)（逾時 15 秒）
    AI-->>S: 鮮奶、2026-11-14
    S-->>R: RecognitionDraft
    R-->>U: 200 { suggested_name, label_expires_on, date_detected, recognition_failed }
    Note over S: 照片只在記憶體中處理，<br/>回應後即丟棄，不寫入 PhotoStorage
```

**文字說明**

1. **Router — 身分（第 1～3 步）**：`IdentityResolver` 確認沒有同時附兩種金鑰，計算 `X-Owner-Key` 的 SHA-256 並查詢 `Resident`。查不到回 401 `INVALID_KEY`；沒附金鑰回 403 `KEY_REQUIRED`；管理金鑰回 403 `RESIDENT_ONLY`。
2. **Router — 格式（第 4 步）**：確認是 multipart 且有 `photo` 欄位，否則回 400。整體請求超過 6,291,456 bytes（6 MiB，含 multipart 額外內容）時，由反向代理或框架回 413。
3. **Service — 照片驗證與處理**：`ImageProcessor` 依序檢查數量、格式與內容（magic bytes 與 MIME Type）、原始大小與尺寸，不符合回 422 `TOO_MANY_IMAGES`、`INVALID_IMAGE`、`IMAGE_TOO_LARGE`，**不計次、不呼叫辨識服務**；通過後依方向轉正、移除中繼資料並重新編碼，送往辨識服務的是處理後的照片。
4. **Service — 額度（第 10 步）**：`QuotaCounter.tryAcquire` 在**同一個交易**中依固定順序鎖定住戶列與當天的全系統計數列，檢查個人每日 30 次、全系統每日 500 次、個人 60 秒內 5 次。任一項達到上限即回 429，並依「個人每日 → 全系統每日 → 個人每分鐘」選擇代碼與 `retry_at`；都未達上限才寫入 `RecognitionRequest` 並將計數加一。檢查與占用不能拆開，否則同時送出的請求可能一起突破上限。
5. **Service — 辨識**：呼叫 `RecognitionClient`。成功時先驗證回傳值再整理成草稿：`suggested_name` 經 `TextNormalizer` 依名稱規則驗證，不合規設為 `null`；`label_expires_on` 經日期解析器驗證，無效設為 `null`；`date_detected` 依 `label_expires_on` 是否有值決定；失敗或逾時時回 `recognition_failed: true`，仍是 200，**已占用的額度不退回**（BR-34）。
6. **Router — 回應**：回 200 與 `RecognitionDraft`。照片不寫入 `PhotoStorage`、草稿不寫入資料庫，因此這條 API 不會產生 `FoodItem`。

### 4.2 新增物品 `POST /items`

1. Router 判定身分為住戶，解析 multipart（`name`、`food_type`、日期、照片）；日期無法解析回 400 `INVALID_DATE_FORMAT`。
2. `ItemService.create` 以 `TextNormalizer` 驗證名稱與備註、以 `ItemRules` 驗證食品類型、放入日、到期日與照片，**收集所有 422 錯誤一次回報**。
3. 讀取 `FridgeSetting.max_storage_days`，計算 `expires_on`、`expiry_source`、`remind_from`、`management_expired_on`。
4. `ImageProcessor` 處理物品照片與位置照片（轉正、移除中繼資料、重新編碼），再以 `PhotoStorage.save` 儲存處理後的結果，取得儲存位置。
5. 在交易中 `FoodItemRepository.insert`；若寫入失敗，刪除第 4 步已存的照片，避免留下沒有物品對應的檔案。
6. `ItemSerializer` 以主人視角產生 `Item`，Router 回 201。

### 4.3 標記已取走 `POST /takeouts`：條件式更新

```sql
UPDATE food_item
SET status = 'taken', taken_at = :now, updated_at = :now
WHERE id = :item_id AND owner_id = :resident_id AND status = 'in_fridge';
```

更新 0 筆時，Service 再查詢一次以區分原因：物品不存在回 404，不是主人回 403，狀態不是 `in_fridge` 回 409。主人取走與管理員清理同時送出時，資料庫保證只有一個更新成功（BR-29、NFR-07）。清理的條件式更新另外加上可清理條件：

```sql
UPDATE food_item
SET status = 'cleared', cleared_at = :now, cleared_by = :cleared_by, updated_at = :now
WHERE id = :item_id AND status = 'in_fridge'
  AND (expires_on < :today OR management_expired_on <= :today);
```

`expires_on < 今天` 即新鮮度為 `expired`；`management_expired_on <= 今天` 即管理清理期限狀態為 `reached`。

### 4.4 修正物品 `PATCH /items/{itemId}`：條件式更新

修正的 422 規則需要讀取物品目前的值（例如已過期的物品不能延後到期日），因此在同一個交易中：

```sql
BEGIN;
SELECT owner_id, food_type, placed_on, expires_on, status
FROM food_item WHERE id = :item_id FOR UPDATE;          -- 鎖定物品列，取得驗證所需的目前值
-- Service：不存在 404、不是主人 403、不是 in_fridge 409、業務規則 422
UPDATE food_item
SET name = :name, remark = :remark, expires_on = :expires_on,
    expiry_source = :expiry_source, remind_from = :remind_from, updated_at = :now
WHERE id = :item_id AND owner_id = :resident_id AND status = 'in_fridge';
-- 更新 0 筆：回 409 ITEM_NOT_IN_FRIDGE
COMMIT;
```

- 狀態條件**必須寫在實際的 UPDATE 中**，並依更新筆數判斷結果；不能只在應用程式先查詢狀態，再另外執行沒有狀態條件的 UPDATE（BR-29）。
- 讀取、驗證與更新必須在**同一個資料庫交易**中，否則鎖定無法涵蓋整個流程。
- `SELECT … FOR UPDATE` 是**主要的並行控制**：同時送出的取走或清理會等到這個交易結束，驗證時讀到的值在更新前不會被改變。
- UPDATE 的狀態條件是**額外的防護**：即使實作漏了鎖定，也不會改到已不在冰箱中的物品。兩者不互相取代。
- 只更新有實際變動的欄位；沒有任何變動時不執行 UPDATE，也不更新 `updated_at`（BR-30），直接回傳目前的資料。

### 4.5 批次清理 `POST /clearances`：交易與順序

1. 驗證整個請求（400、401、403、422）；不合法時不進入批次處理。
2. 開始交易；先把 `item_ids` 排序，依遞增順序取得物品列鎖，讓同時處理重疊物品的批次以相同順序鎖定，避免死結：

   ```sql
   SELECT id, status, expires_on, management_expired_on
   FROM food_item WHERE id = ANY(:sorted_ids) ORDER BY id FOR UPDATE;
   ```

3. 鎖定後才逐筆判斷：查不到的 ID 為 `ITEM_NOT_FOUND`；狀態不是 `in_fridge` 為 `ITEM_NOT_IN_FRIDGE`；不可清理為 `ITEM_NOT_CLEARABLE`；其餘執行第 4.3 節的條件式清理（更新 0 筆也記為略過）。略過不是錯誤，不回滾。所有鎖定與清理都在同一個交易中。
4. 資料庫故障或未預期的例外：整批回滾，回 500，沒有任何物品被清理。
5. 提交後，`succeeded` 與 `skipped` 各自依請求中 `item_ids` 的原始順序輸出，不依處理順序。

## 5. 資料模型

### 5.1 ER 圖

```mermaid
erDiagram
    Resident ||--o{ FoodItem : "擁有（owner_id）"
    Resident ||--o{ RecognitionRequest : "送出（resident_id）"
    FoodItem ||--o{ PhotoDeletionTask : "待刪除照片（food_item_id）"

    Resident {
        long id PK
        string label UK "房號＋稱呼，正規化後不分大小寫唯一"
        string owner_key_hash "SHA-256"
        string registered_at
    }
    FoodItem {
        long id PK
        long owner_id FK "→ Resident.id"
        string name
        string food_type "packaged／cooked／raw"
        string placed_on
        string expires_on
        string expiry_source "label／manual／type_default"
        string remind_from
        string management_expired_on
        string item_photo "儲存位置，可為 null"
        string location_photo "儲存位置，可為 null"
        string remark "可為 null"
        string status "in_fridge／taken／cleared"
        string taken_at "可為 null"
        string cleared_at "可為 null"
        string cleared_by "可為 null"
        string created_at
        string updated_at
    }
    FridgeSetting {
        long id PK "只有一筆"
        int max_storage_days "1～365，預設 30"
        string updated_at "可為 null"
        string updated_by "可為 null"
    }
    RecognitionRequest {
        long id PK
        long resident_id FK "→ Resident.id"
        string requested_at
    }
    RecognitionDailyCount {
        string count_date PK "YYYY-MM-DD"
        int count
    }
    PhotoDeletionTask {
        long id PK
        long food_item_id FK "→ FoodItem.id"
        string photo_kind "item／location"
        string storage_key "要刪除的檔案位置"
        string enqueued_at
        int attempts
        string last_attempt_at "可為 null"
        string completed_at "可為 null，為空表示待刪除"
    }
```

型別沿用 [`spec/erm.dbml`](../spec/erm.dbml) 的邏輯型別（`int`、`long`、`string`）；建議的實體型別見第 5.3 節。`FridgeSetting` 與 `RecognitionDailyCount` 和其他資料表沒有外鍵關聯。

### 5.2 Entity 與 Relationship

| Entity | 說明 | 識別方式 | 關聯 |
|---|---|---|---|
| `Resident` 住戶 | 以標籤與擁有者金鑰辨識的冰箱使用者；不建立帳號、不使用密碼 | PK `id`；`label` 正規化後唯一；以 `owner_key_hash` 查找身分 | 1 : N `FoodItem`；1 : N `RecognitionRequest` |
| `FoodItem` 物品 | 放入冰箱並登記的物品；取走或清理後保留紀錄、不刪除 | PK `id` | N : 1 `Resident`（FK `owner_id`，必填） |
| `FridgeSetting` 冰箱設定 | 最長存放天數；MVP 只管一台冰箱，全系統一筆 | PK `id`（固定為 1） | 無 |
| `RecognitionRequest` 辨識請求紀錄 | 只保存計數所需的住戶與時間，不保存照片或結果 | PK `id` | N : 1 `Resident`（FK `resident_id`，必填） |
| `RecognitionDailyCount` 全系統每日辨識計數 | 當天全系統已計入的次數；單機時作為列鎖對象 | PK `count_date` | 無 |
| `PhotoDeletionTask` 待刪除照片（技術用） | 照片清理的 Outbox：照片欄位清空後，追蹤尚未刪除的實際檔案 | PK `id` | N : 1 `FoodItem`（FK `food_item_id`，必填）；一個物品最多兩筆（物品照片、位置照片） |

**不是 Entity 的資料**

| 資料 | 為什麼不建表 |
|---|---|
| 食品類型（`packaged`、`cooked`、`raw`） | 只有三種，天數固定寫在 `ItemRules`；不需要類別資料表或查詢 API |
| 辨識草稿 | 只是 `POST /recognitions` 的回應，使用者確認後才以 `POST /items` 建立物品 |
| 新鮮度、管理清理期限狀態、剩餘天數、可清理 | 依「今天」變化，每次查詢時計算，儲存反而會過期 |
| 取走紀錄、清理紀錄 | 記錄在物品本身（`taken_at`、`cleared_at`、`cleared_by`），所以 `POST /takeouts`、`POST /clearances` 回 200，不建立新資源 |
| 管理員 | 只有一把部署者設定的管理金鑰（環境變數），不存在資料庫；操作者名稱以文字記錄 |

### 5.3 資料表欄位

`Resident`

| 欄位 | 邏輯型別 | 建議實體型別 | 限制 | 說明 |
|---|---|---|---|---|
| `id` | long | `BIGINT` identity | PK | 住戶 ID |
| `label` | string | `VARCHAR(20)` | NOT NULL；唯一（正規化後不分大小寫） | 儲存 NFC 正規化、去除前後空白後的值，保留使用者輸入的大小寫 |
| `owner_key_hash` | string | `CHAR(64)` | NOT NULL；唯一索引 | 擁有者金鑰的 SHA-256，以 64 個小寫十六進位字元儲存；金鑰原文不保存 |
| `registered_at` | string | `TIMESTAMPTZ` | NOT NULL | 登記時間 |

`FoodItem`

| 欄位 | 邏輯型別 | 建議實體型別 | 限制 | 說明 |
|---|---|---|---|---|
| `id` | long | `BIGINT` identity | PK | 物品 ID |
| `owner_id` | long | `BIGINT` | NOT NULL；FK → `Resident.id` | 主人 |
| `name` | string | `VARCHAR(30)` | NOT NULL | 1～30 字 |
| `food_type` | string | `VARCHAR(16)` | NOT NULL；CHECK `IN ('packaged','cooked','raw')` | 新增後不能修改 |
| `placed_on` | string | `DATE` | NOT NULL | 放入日 |
| `expires_on` | string | `DATE` | NOT NULL；CHECK `expires_on >= placed_on` | 到期日 |
| `expiry_source` | string | `VARCHAR(16)` | NOT NULL；CHECK `IN ('label','manual','type_default')` | 只用於顯示 |
| `remind_from` | string | `DATE` | NOT NULL | 開始提醒日，系統計算，不回傳給前端 |
| `management_expired_on` | string | `DATE` | NOT NULL | 新增時計算，之後不變 |
| `item_photo` | string | `VARCHAR(255)` | NULL | 物品照片的儲存位置；新增時必填，30 天清理後為 `NULL` |
| `location_photo` | string | `VARCHAR(255)` | NULL | 位置照片的儲存位置 |
| `remark` | string | `VARCHAR(30)` | NULL | 備註；清除時存 `NULL` |
| `status` | string | `VARCHAR(16)` | NOT NULL；CHECK `IN ('in_fridge','taken','cleared')` | 初始為 `in_fridge` |
| `taken_at` | string | `TIMESTAMPTZ` | NULL | `status = taken` 時有值 |
| `cleared_at` | string | `TIMESTAMPTZ` | NULL | `status = cleared` 時有值 |
| `cleared_by` | string | `VARCHAR(20)` | NULL | `status = cleared` 時有值 |
| `created_at` | string | `TIMESTAMPTZ` | NOT NULL | 建立時間；排序的最後依據 |
| `updated_at` | string | `TIMESTAMPTZ` | NOT NULL | 值有實際變動時才更新（BR-30） |

`FridgeSetting`

| 欄位 | 邏輯型別 | 建議實體型別 | 限制 | 說明 |
|---|---|---|---|---|
| `id` | long | `SMALLINT` | PK；CHECK `id = 1` | 部署時建立唯一一筆 |
| `max_storage_days` | int | `SMALLINT` | NOT NULL；DEFAULT 30；CHECK 1～365 | 最長存放天數 |
| `updated_at` | string | `TIMESTAMPTZ` | NULL | 改為不同值時記錄 |
| `updated_by` | string | `VARCHAR(20)` | NULL | 最後修改的操作者 |

`RecognitionRequest`

| 欄位 | 邏輯型別 | 建議實體型別 | 限制 | 說明 |
|---|---|---|---|---|
| `id` | long | `BIGINT` identity | PK | 紀錄 ID |
| `resident_id` | long | `BIGINT` | NOT NULL；FK → `Resident.id` | 送出辨識的住戶 |
| `requested_at` | string | `TIMESTAMPTZ` | NOT NULL | 計入時間（取得額度時寫入） |

`RecognitionDailyCount`

| 欄位 | 邏輯型別 | 建議實體型別 | 限制 | 說明 |
|---|---|---|---|---|
| `count_date` | string | `DATE` | PK | Asia/Taipei 日期 |
| `count` | int | `INTEGER` | NOT NULL；DEFAULT 0 | 當天全系統已計入的次數 |

`PhotoDeletionTask`

| 欄位 | 邏輯型別 | 建議實體型別 | 限制 | 說明 |
|---|---|---|---|---|
| `id` | long | `BIGINT` identity | PK | 紀錄 ID |
| `food_item_id` | long | `BIGINT` | NOT NULL；FK → `FoodItem.id` | 照片所屬的物品 |
| `photo_kind` | string | `VARCHAR(16)` | NOT NULL；CHECK `IN ('item','location')` | 照片種類 |
| `storage_key` | string | `VARCHAR(255)` | NOT NULL；唯一索引 | 要刪除的檔案位置；與 `FoodItem` 照片欄位清空前的值相同 |
| `enqueued_at` | string | `TIMESTAMPTZ` | NOT NULL | 與清空照片欄位在同一交易中寫入 |
| `attempts` | int | `INTEGER` | NOT NULL；DEFAULT 0 | 刪除嘗試次數 |
| `last_attempt_at` | string | `TIMESTAMPTZ` | NULL | 最後一次嘗試的時間 |
| `completed_at` | string | `TIMESTAMPTZ` | NULL | 刪除成功的時間；為空表示待刪除 |

> DBML 依 spec 流程只使用 `int`、`long`、`float`、`bool`、`string` 五種型別，日期與時間戳記以 `string` 表示並在說明中規定格式；上表的實體型別是實作時的建議。

### 5.4 狀態與跨欄位規則

```mermaid
stateDiagram-v2
    [*] --> in_fridge : POST /items
    in_fridge --> taken : POST /takeouts（主人）
    in_fridge --> cleared : POST /clearances（管理員，限可清理）
    taken --> [*]
    cleared --> [*]
```

`taken`、`cleared` 是終止狀態，不能改回 `in_fridge`，也不能再修正。

| # | 規則 | 落實位置 |
|:-:|---|---|
| 1 | `packaged` 的 `expiry_source` 為 `label` 或 `manual`；`cooked`、`raw` 為 `type_default`，`expires_on` ＝ 放入日 ＋ 3／2 天 | `ItemRules` |
| 2 | `remind_from` ＝ max（`expires_on` − 提醒天數, `placed_on`），提醒天數 `packaged` 3、其他 1 | `ItemRules` |
| 3 | `management_expired_on` ＝ `placed_on` ＋ 新增當時的 `max_storage_days`，之後不變 | `ItemService.create` |
| 4 | `expires_on >= placed_on`；`packaged` 的 `expires_on <= 今天 ＋ 3 年` | `ItemRules`；資料庫 CHECK（第一項） |
| 5 | 狀態只從 `in_fridge` 改變一次 | 條件式更新（第 4.3 節） |
| 6 | `taken` 時 `taken_at` 有值；`cleared` 時 `cleared_at`、`cleared_by` 有值 | 條件式更新同時寫入；可加資料庫 CHECK |
| 7 | 只有已過期或已達管理清理期限的物品可以清理 | 清理的條件式更新 |
| 8 | 已取走或已清理滿 30 天後照片欄位為 `NULL`，並有對應的 `PhotoDeletionTask` 追蹤實際檔案；文字紀錄保留 | `PhotoCleanupJob` 第 1 階段（單一交易） |

### 5.5 索引

| 資料表 | 索引 | 用途 |
|---|---|---|
| `Resident` | `UNIQUE (LOWER(label))` | 標籤唯一性（BR-01）。`label` 已在寫入前完成 NFC 與去除空白，白名單內只有半形英文字母有大小寫，因此以 `LOWER` 即可得到正規化後的值；DBML 的 `label [unique]` 以此索引落實 |
| `Resident` | `UNIQUE (owner_key_hash)` | 每次請求依雜湊值查詢身分 |
| `FoodItem` | `(status, owner_id)` | 看板（預設 `in_fridge`）、住戶的取走／清理紀錄、提醒清單 |
| `FoodItem` | `(status, taken_at)`、`(status, cleared_at)` | 已取走、已清理物品的排序；提醒清單的 168 小時；照片清理作業 |
| `RecognitionRequest` | `(resident_id, requested_at)` | 個人每日與 60 秒內的筆數 |
| `PhotoDeletionTask` | `UNIQUE (storage_key)`；`(enqueued_at) WHERE completed_at IS NULL` | 同一個檔案只會有一筆待刪除紀錄；快速找出尚未完成的紀錄 |

看板的主人標籤篩選是開頭相符、不分大小寫，可以用 `LOWER(label) LIKE :prefix || '%'`。前綴中的 `%`、`_` 要先跳脫，但標籤白名單本來就不允許這兩個字元。

### 5.6 一致性與並行

| 情況 | 做法 | 依據 |
|---|---|---|
| 兩人同時登記相同標籤 | Service 先查詢；仍可能同時通過，因此由唯一性索引保證只有一筆寫入成功，另一筆的衝突由 Repository 轉成 409 `LABEL_TAKEN` | BR-39、NFR-07 |
| 主人取走與管理員清理同時送出 | 兩者都是 `WHERE status = 'in_fridge'` 的條件式更新，先完成者成功；後到的取走回 409，後到的清理列入 `skipped` | BR-29 |
| 修正與取走或清理同時送出 | 修正在交易中 `SELECT … FOR UPDATE`，UPDATE 也帶 `status = 'in_fridge'` 條件；後到的修正因 0 筆回 409（第 4.4 節） | BR-29、NFR-07 |
| 兩個批次清理同時處理重疊的物品 | 依物品 ID 由小到大處理，鎖定順序一致，避免死結（第 4.5 節） | BR-28 |
| 同一住戶或不同住戶同時辨識 | 單機：同一交易中依固定順序（住戶列 → 當天計數列）`SELECT … FOR UPDATE`，固定順序避免死結；多執行個體：Redis Lua Script 一次完成檢查、加一與超額判斷，不用先 INCR 再 DECR。多執行個體時 Redis 是計數的唯一依據，`RecognitionRequest` 只作為稽核紀錄，不得覆蓋 Redis 的計數 | BR-34、4.11 節 |
| 新增物品時照片已存、資料庫寫入失敗 | 刪除已存的照片 | 第 4.2 節 |
| 照片清理時檔案刪除失敗 | 照片欄位已在第 1 階段清空；`PhotoDeletionTask` 保留，下次作業重試 | BR-36、spec 4.12 節 |
| 修改最長存放天數 | 只更新 `FridgeSetting`，不碰既有物品 | BR-22 |

## 6. API 與資料表的對應

確認每條 API 都有資料模型支援（C 新增、R 讀取、U 更新）：

| API | Resident | FoodItem | FridgeSetting | RecognitionRequest | RecognitionDailyCount | PhotoDeletionTask | 外部介面 |
|---|:-:|:-:|:-:|:-:|:-:|:-:|---|
| `POST /residents` | C、R | | | | | | |
| `POST /recognitions` | R（鎖定） | | | C、R | C、R、U | | `RecognitionClient`、`QuotaCounter` |
| `POST /items` | R | C | R | | | | `PhotoStorage.save` |
| `GET /items` | R | R | R | | | | |
| `PATCH /items/{itemId}` | R | R、U | | | | | |
| `GET /items/{itemId}/photos/{kind}` | R | R | | | | | `PhotoStorage.open` |
| `POST /takeouts` | R | U（條件式） | | | | | |
| `GET /reminders` | R | R | | | | | |
| `POST /clearances` | | R、U（條件式） | | | | | |
| `PATCH /settings` | | | R、U | | | | |
| `GET /settings` | | | R | | | | |
| 背景作業 | | R、U | | D | D（可選） | C、R、U | `PhotoStorage.delete` |

所有帶擁有者金鑰的請求都會以 `owner_key_hash` 讀取 `Resident`。表中的 R 也包含 `IdentityResolver` 的這次讀取，以及看板要以 `owner_label` 顯示主人時對 `Resident` 的 JOIN。D 表示刪除。

## 7. 需求追蹤

### 7.1 追蹤範例：FR-02 辨識包裝照片（亮點）

| 層次 | 對應 |
|---|---|
| **FR** | FR-02：住戶上傳一張包裝照片，系統以多模態 LLM 回傳辨識草稿，不建立物品、不保留照片；辨識次數受個人與全系統上限限制 |
| **API** | `POST /api/v1/recognitions`（`multipart/form-data`，欄位 `photo`） |
| **OpenAPI Schema** | Request `RecognitionCreateRequest`；200 `RecognitionDraft`；422 `ErrorResponse`（`INVALID_IMAGE` 等）；429 共用回應 `RecognitionLimitReached`（`components.responses`；Body 為 `ErrorResponse`，附 `retry_at` 與 `Retry-After`） |
| **Component** | `RecognitionRouter` → `IdentityResolver` → `RecognitionService` → `QuotaCounter`、`RecognitionClient`；`RecognitionRequestRepository`、`RecognitionDailyCountRepository`、`ResidentRepository` |
| **Entity** | `Resident`（身分與列鎖）、`RecognitionRequest`（個人每日與每分鐘計數）、`RecognitionDailyCount`（全系統每日計數）；**不寫入** `FoodItem` |
| **BR／驗收** | BR-06、07、09、21、33、34、38；AC-02-1～4；[`辨識包裝照片.feature`](../spec/features/辨識包裝照片.feature) |

### 7.2 追蹤範例：FR-08 清理物品

| 層次 | 對應 |
|---|---|
| **FR** | FR-08：管理員把已過期或已達管理清理期限的物品標記為已清理（1～50 個），記錄清理者與時間，回傳成功與略過清單 |
| **API** | `POST /api/v1/clearances`（`{ item_ids, cleared_by }`） |
| **OpenAPI Schema** | Request `ClearanceRequest`；200 `ClearanceResult`（`succeeded`、`skipped: [SkippedItem]`） |
| **Component** | `ClearanceRouter` → `ClearanceService`（`TextNormalizer`、`ItemRules`）→ `FoodItemRepository`（條件式更新） |
| **Entity** | `FoodItem`（`status`、`cleared_at`、`cleared_by`、`updated_at`）；被清理的物品之後經 `ReminderService` 出現在主人的提醒清單 |
| **BR／驗收** | BR-05、15、28、29；AC-08-1～4；[`清理物品.feature`](../spec/features/清理物品.feature) |

### 7.3 全部 FR

| FR | API | OpenAPI Schema | Component | Entity |
|---|---|---|---|---|
| FR-01 | `POST /residents` | `ResidentCreateRequest`、`ResidentCreated` | `ResidentRouter`、`ResidentService`、`ResidentRepository` | `Resident` |
| FR-02 | `POST /recognitions` | `RecognitionCreateRequest`、`RecognitionDraft` | `RecognitionRouter`、`RecognitionService`、`QuotaCounter`、`RecognitionClient` | `Resident`、`RecognitionRequest`、`RecognitionDailyCount` |
| FR-03 | `POST /items` | `ItemCreateRequest`、`Item` | `ItemRouter`、`ItemService`、`ItemRules`、`PhotoStorage`、`FoodItemRepository` | `FoodItem`、`FridgeSetting` |
| FR-04 | `POST /items` | `ItemCreateRequest`、`Item` | 同 FR-03 | `FoodItem`、`FridgeSetting` |
| FR-05 | `POST /items` | `Item`（`expiry_source`、`management_expired_on`） | `ItemRules` | `FoodItem`（`expires_on`、`expiry_source`、`remind_from`、`management_expired_on`）、`FridgeSetting` |
| FR-06 | `GET /reminders` | `ReminderList`、`Item` | `ReminderRouter`、`ReminderService`、`ItemSerializer`、`FoodItemRepository` | `FoodItem` |
| FR-07 | `GET /items`、`GET /items/{itemId}/photos/{kind}` | `Board`、`Item`、`PhotoKind` | `ItemRouter`、`BoardService`、`PhotoRouter`、`PhotoService`、`ItemSerializer`、`PhotoStorage` | `FoodItem`、`Resident`、`FridgeSetting` |
| FR-08 | `POST /clearances` | `ClearanceRequest`、`ClearanceResult` | `ClearanceRouter`、`ClearanceService`、`FoodItemRepository` | `FoodItem` |
| FR-09 | `PATCH /items/{itemId}`、`POST /takeouts` | `ItemUpdateRequest`、`TakeoutRequest`、`Item` | `ItemRouter`、`TakeoutRouter`、`ItemService`、`FoodItemRepository` | `FoodItem` |
| FR-10 | `PATCH /settings`、`GET /settings` | `SettingUpdateRequest`、`FridgeSetting` | `SettingRouter`、`SettingService`、`FridgeSettingRepository` | `FridgeSetting` |

Schema 名稱與 [`03-openapi.yaml`](03-openapi.yaml) 的 `components.schemas` 一致；所有錯誤回應共用 `ErrorResponse`。
