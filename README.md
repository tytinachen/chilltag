# ChillTag｜共用冰箱的數位標籤

> **狀態：Design Only（尚未實作）**。本 Repository 只包含需求、API、OpenAPI、架構與資料模型等設計文件，沒有程式碼、資料庫或可執行的 API。

**一句話價值主張**：冰入共用冰箱時拍一張照片，系統就幫你記住到期日、在過期或被清理前提醒你；管理員只能清理已過期或放太久的東西，清理結果主人看得到。

**名稱由來**：Chill（冷藏）＋ Tag（標籤）。宿舍規定冰入共用冰箱的東西要貼標籤；ChillTag 就是這張標籤的數位版。

---

## 使用者與問題

| 使用者 | 在共用冰箱遇到的問題 |
|---|---|
| **住戶**：使用宿舍、辦公室共用冰箱的學生或員工 | 忘了自己冰過什麼，想起來時已經過期；回來找不到東西，不知道是被清掉、被拿走還是被移位 |
| **管理員**：舍監、樓長、總務 | 月底清冰箱時，看不出哪些東西有主人、是否還能吃，只好把標示不清的東西整批丟掉，容易引起爭議 |
| **訪客**：任何打開系統的人 | 想知道冰箱裡有什麼、是誰的（看板公開冰箱中物品的基本資訊） |

手寫標籤麻煩，也常常沒寫到期日，因為自己分裝的食物本來就沒有到期日可抄。

## 系統亮點

**拍照確認取代手填，系統決定提醒時間。**

1. **拍包裝照片 → AI 讀出名稱與到期日**：住戶拍下包裝，多模態 LLM 產生草稿，住戶確認後送出，不必手抄日期。讀不到日期、辨識失敗或當天的辨識次數用完時，保留照片並改為手動輸入，一樣能完成登記。
2. **沒有標示的食物也有到期日**：自己分裝的熟食、生鮮不經 AI，依類型以放入日推算（熟食 3 天、生鮮 2 天）。
3. **系統主動提醒**：依食品類型決定開始提醒的日期；即將到期、已過期、快要達到「最長存放天數」的物品，每天都列在住戶的提醒清單，直到取走或被清理。
4. **清理有依據、結果看得到**：管理員只能清理已過期或已放滿最長存放天數的物品；被清理的物品會在主人的提醒清單顯示 168 小時，附清理時間與清理者。

亮點對應的需求、API 與資料見 [`docs/01-requirements.md`](docs/01-requirements.md) 第 3 節（以情境說明亮點）與 [`docs/04-architecture-data-model.md`](docs/04-architecture-data-model.md) 第 7.1 節（FR-02 的追蹤範例）。

> 天數（熟食 3 天、生鮮 2 天、提醒天數等）為**模擬資料**，只用於設計示範，不是食品安全建議。

## 主要使用情境

| 情境 | 說明 |
|---|---|
| 一、冰入有標示的包裝食品（**亮點主流程**） | 小林拍下鮮奶包裝 → 系統讀出「鮮奶、2026-11-14」→ 確認後送出 → 到期前 3 天出現在提醒清單 → 喝完標記取走 |
| 二、冰入自己分裝的食物 | 小美選「熟食類」、輸入「咖哩飯」並拍照 → 系統以放入日加 3 天推算到期日，不經過 AI |
| 三、管理員月底清理 | 舍監以「可清理」篩選看板 → 批次清理 → 阿哲在提醒清單看到「蛋糕已由舍監王小姐清理」 |
| 四、長期存放的醬料 | 醬料半年後才到期，但放滿 30 天就達到管理清理期限 → 期限前 3 天起提醒主人，期限當天起管理員可以清理 |

## 核心使用流程（情境一）

```mermaid
flowchart LR
    A["1. 登記標籤<br/>POST /residents"] --> B["2. 拍照辨識<br/>POST /recognitions"]
    B --> C["3. 確認並新增<br/>POST /items"]
    C --> D["4. 到期前收到提醒<br/>GET /reminders"]
    D --> E["5. 取走物品<br/>POST /takeouts"]
```

| 步驟 | 使用者動作 | 系統做什麼 |
|:-:|---|---|
| 1 | 第一次使用，登記標籤 `305-小林`（房號＋稱呼） | 發一把只顯示一次的擁有者金鑰，存在瀏覽器；不需要帳號密碼 |
| 2 | 選「有標示的包裝食品」，拍下鮮奶包裝 | 多模態 LLM 讀出名稱與到期日，回傳草稿；不建立物品、不保留照片 |
| 3 | 確認草稿，補拍放在冰箱哪一格的位置照片，送出 | 決定到期日來源、開始提醒日（2026-11-11）與管理清理期限（2026-12-07） |
| 4 | 2026-11-11 打開 ChillTag | 提醒清單出現「鮮奶，剩 3 天到期」 |
| 5 | 喝完後標記取走 | 物品狀態改為已取走，不再提醒 |

## Client–Server 與 HTTP

```mermaid
flowchart LR
    U["瀏覽器（手機）<br/>單頁網頁"] -- "HTTPS ＋ JSON／multipart<br/>X-Owner-Key／X-Admin-Key" --> API["ChillTag API<br/>FastAPI：Router → Service → Repository"]
    API --> DB[("PostgreSQL")]
    API --> FS[("照片儲存")]
    API --> LLM["多模態 LLM<br/>（可替換）"]
```

- **Client**：手機瀏覽器上的單頁網頁，與 API 同源部署。金鑰存在 localStorage，每次請求放在 HTTP Header。
- **Server**：RESTful API，所有路徑在 `/api/v1` 之下，共 11 條。以 HTTP Method 表達動作，以狀態碼表達結果；錯誤一律回傳可程式判斷的 `code`。
- **不做登入**：住戶以「擁有者金鑰」、管理員以「管理金鑰」辨識身分；沒有附金鑰就是訪客。

### 一次 HTTP 往返：登記標籤（POST）

住戶第一次使用時，前端（Client）把標籤送給 ChillTag API（Server），Server 建立住戶並回傳擁有者金鑰。

```http
POST /api/v1/residents HTTP/1.1
Host: chilltag.example
Content-Type: application/json

{ "label": "305-小林" }
```

```http
HTTP/1.1 201 Created
Content-Type: application/json

{
  "id": 7,
  "label": "305-小林",
  "owner_key": "Jq3x8Kd0vR2mT9wY4bN6cF1hL5pS7uA0eG2iK4oM6qU"
}
```

| HTTP 的組成 | 在這個例子中 | 說明 |
|---|---|---|
| Base URL | `https://chilltag.example/api/v1` | 所有 API 的共同前綴 |
| Path | `/residents` | 要操作的資源（名詞複數） |
| 完整 URL | `https://chilltag.example/api/v1/residents` | Base URL ＋ Path |
| Method | `POST` | 要做的動作：建立 |
| Endpoint | `POST /residents` | API 文件以 Method ＋ Path 表示一個操作 |
| Header | `Content-Type: application/json` | 描述這次請求：Body 是 JSON |
| Request Body | `{ "label": "305-小林" }` | Client 要交給 Server 的資料 |
| Status Code | `201 Created` | 處理結果：成功建立一筆新資源 |
| Response Body | `id`、`label`、`owner_key` | Server 回傳的資料；`owner_key` 只出現這一次 |

### 再看一次：查看提醒清單（GET，帶金鑰）

之後的請求，前端把擁有者金鑰放在 `X-Owner-Key` Header，Server 依金鑰辨識是哪一位住戶。GET 只讀取資料，沒有 Request Body。

```http
GET /api/v1/reminders HTTP/1.1
Host: chilltag.example
X-Owner-Key: Jq3x8Kd0vR2mT9wY4bN6cF1hL5pS7uA0eG2iK4oM6qU
```

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "items": [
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
      "item_photo": "/api/v1/items/123/photos/item"
    }
  ]
}
```

### 不同的 Client 呼叫同一個 API

瀏覽器中的前端是 Client，curl 也可以扮演 Client，送出同樣的請求：

```bash
curl -X POST https://chilltag.example/api/v1/residents \
  -H "Content-Type: application/json" \
  -d '{"label": "305-小林"}'

curl https://chilltag.example/api/v1/reminders \
  -H "X-Owner-Key: <登記時取得的擁有者金鑰>"
```

金鑰無效時回 `401 INVALID_KEY`，沒有附金鑰時回 `403 KEY_REQUIRED`。各 API 的狀態碼與錯誤代碼見 [`docs/02-api-design.md`](docs/02-api-design.md)。

## 本次不做什麼

- 帳號密碼登入、Email 驗證、多位管理員分別管理、金鑰到期與遺失後重發
- 推播、Email、LINE 等主動通知（只有系統內的提醒清單）
- 多台冰箱、看板分頁、跨來源存取（CORS）
- 用 AI 辨識沒有標示的食物或估計保存期限；一張照片辨識多項食品
- 物品數量、份量、開封後的保存期限；自訂食品類型或天數
- 食譜推薦、購物清單等家庭食材管理功能；修改歷程與爭議申訴流程

完整清單見 [`spec.md`](spec.md) 第 9 節與 [`docs/01-requirements.md`](docs/01-requirements.md) 第 4 節。

## 文件與閱讀順序

| 順序 | 文件 | 內容 | 對應週次 |
|:-:|---|---|:-:|
| 1 | **README.md**（本文件） | 題目入口：問題、亮點、核心流程、文件導覽 | W02 |
| 2 | [`docs/01-requirements.md`](docs/01-requirements.md) | 問題、使用者、情境、範圍、FR-01～10、業務規則、驗收條件 | W03 |
| 3 | [`docs/02-api-design.md`](docs/02-api-design.md) | 11 條 RESTful API：資源、Method、Path、請求與回應、狀態碼、錯誤代碼、對應 FR | W04 |
| 4 | [`docs/03-openapi.yaml`](docs/03-openapi.yaml) | OpenAPI 3.1.0 規格（可貼到 [Swagger Editor](https://editor.swagger.io) 閱讀） | W06 |
| 5 | [`docs/04-architecture-data-model.md`](docs/04-architecture-data-model.md) | Router → Service → Repository 分層、Request Flow、Entity 與關聯、需求追蹤 | W07 |
| 6 | [`docs/05-ai-collaboration.md`](docs/05-ai-collaboration.md) | 與 AI 協作的過程、採納與不採納的建議 | — |

**規格來源**（設計文件的依據，文件之間不一致時以規格為準）：

| 檔案 | 內容 |
|---|---|
| [`spec.md`](spec.md) | MVP 規格（v0.8）：使用者、權限、錯誤回應、API 介面約定、資料、FR／BR／NFR、決策紀錄、變更紀錄 |
| [`spec/erm.dbml`](spec/erm.dbml) | 資料模型（6 個 Entity，DBML） |
| [`spec/features/`](spec/features/) | 功能模型（12 個 Gherkin feature 檔，共 255 條 Rule、412 個 Example） |
| [`.clarify/`](.clarify/) | 規格釐清的提問與決策紀錄（`resolved/` 為已確認的項目） |

## Repository 結構

```
chilltag/
├── README.md                         題目入口（本文件）
├── spec.md                           MVP 規格 v0.8
├── spec/
│   ├── erm.dbml                      資料模型
│   └── features/                     功能模型（Gherkin）
├── docs/
│   ├── 01-requirements.md
│   ├── 02-api-design.md
│   ├── 03-openapi.yaml
│   ├── 04-architecture-data-model.md
│   └── 05-ai-collaboration.md
└── .clarify/                         規格釐清紀錄
```

個人筆記、工具與 AI 工作紀錄（`notes/`、`tools/`、`prompts/`、`.claude/`）列在 `.gitignore`，不上傳；規格流程的過程摘要寫在 `docs/05-ai-collaboration.md`。

## 版本管理

- **規格版本**：`spec.md` 標示版本（目前 v0.8），每次修改記錄在第 11 節「變更紀錄」，設計決策與理由記錄在第 10 節；`docs/03-openapi.yaml` 的 `info.version` 與規格版本同步（0.8.0）。
- **Commit**：每個 commit 對應一個完整的修改段落（例如一個規格版本，或一批設計文件），訊息說明這次變更的內容；可以從 `git log` 追蹤規格與各文件的演進。
- **分工**：本專案為個人作業，以 `main` 分支直接管理；規格、設計文件與釐清紀錄都納入版本控制。

## 技術選擇（設計假設）

| 項目 | 選擇 |
|---|---|
| 後端 | Python ＋ FastAPI，分為 Router → Service → Repository 三層 |
| 資料庫 | PostgreSQL（需要交易、條件式更新、唯一性約束與列鎖） |
| 辨識服務 | 有免費額度的多模態 LLM（例如 Gemini 或 Ollama 視覺模型），透過介面呼叫、可替換 |
| 前端 | 手機瀏覽器上的單頁網頁，與 API 同源部署 |

詳細理由見 [`docs/04-architecture-data-model.md`](docs/04-architecture-data-model.md) 第 1 節。
