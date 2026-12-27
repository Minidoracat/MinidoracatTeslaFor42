# 替 Tesla Collection 做外觀包

[English](README.md)

外觀包是另一個 MOD，替 [Minidoracat Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237)
的車加上特殊外觀（警車、計程車、迷彩、公司車隊…）。每一款外觀是一台新的車，沿用特斯拉的車身，所以開車、充電、上鎖、
手機 App 都和原廠車一樣，只有車漆是你的。選一個車色，或畫五張平面圖，工具把它們轉成車的貼圖，並寫好 MOD 的檔案。

需要：有外觀包功能的 Tesla Collection（更新說明裡有「外觀包」；`42.22.2-0.15.5` 以前的版本沒有）。加圖案才另外需要能存透明 PNG 的繪圖軟體；純色和配件都不用。

第一次做？先看有圖的[示範教學](TUTORIAL_ZH.md)：先不畫圖做一台粉紅色 Cybertruck，再從模板做到遊戲裡的黑白警用 Cybertruck，一步一張圖。

## 1. 用網頁工具做一個外觀包

打開工具：https://minidoracat.github.io/MinidoracatTeslaFor42/livery/

工具在你的瀏覽器裡執行，圖不會上傳到任何地方。介面語言和亮色／暗色主題預設跟著系統，右上角可以切換（窄螢幕收在 **選單** 裡）。

1. **選車與車色**：選車、底色（沒畫的地方顯示的車漆：有名字的色票，或按 **自訂** 輸入 `#EE91AF` 這樣的色碼）、漆面（亮面、不鏽鋼、消光／緞面、柔光、特柔光；半拖車只有拖車烤漆）。只換車色就直接到步驟 3。
2. **圖案與配件（選用）**：打開 **加圖案 · 模板與 PNG**，按 **下載五張線稿模板（.zip）** 拿那台車的五張線稿模板（左、右、頂、前、後），在上面畫。這個 zip 只是拿來畫圖的，不是 MOD。每張圖保持模板的尺寸，不上色的地方留透明，再把 PNG 一起拖進去，工具照檔名裡的視圖名稱放到對應的位置。沒放圖的視圖就是底色。
   在 **加配件** 選警示燈（並選燈罩：紅藍、全紅或全藍）、計程車頂燈或 **不裝車頂配件**（兩者都裝在車頂，只能選一個），以及推桿（第 3 節；每一項只在有這個配件的車上出現）。右邊的預覽會自己更新：**車身預覽**（拖曳可以轉，或用 **旋轉與縮放**）或 **攤平貼圖**。
3. **命名與下載**：填玩家在手機 App 看到的名稱，按 **下載外觀包（.zip）**。新的外觀包會自動拿到 `Paint_` 加六個隨機英數字的 Mod ID；取了名的外觀依序拿到後綴 `L01`、`L02`…（跳過清單裡已有的車輛 ID，不分大小寫）。
   要自己決定，打開 **自訂 ID 與 MOD 名稱**，在第一次加入清單或下載之前填 Mod ID（每個車輛 ID 都用它開頭）、ID 後綴（`A-Z a-z 0-9 _`）和外觀包的名稱；之後這個外觀包就固定用這組 ID。
   下載的 zip 包含畫面上這一款；同一個外觀包還要做別款（同一台車或別台），按 **加入清單，再做一款**（圖案與配件會留著，直到你清除），再重複步驟 1–3。改了卻沒取名的一款不會被下載。

zip 要留著：工具不會幫你存外觀。要在之前做的外觀包加車，先按 **開啟舊包 .zip**（或把 zip 拖到「把原本的 .zip 拖到這裡，就能繼續加款。」那一區）：Mod ID 會鎖成它的，舊款都會保留且不能改。工具只會提醒上次下載的檔名；沒有那份 zip，只能做新包。

解壓縮到 `%USERPROFILE%\Zomboid\mods\`（在舊外觀包加車時蓋過舊資料夾），兩個 MOD 都啟用後開始遊戲。外觀包不會自己把車放進世界：用載具生成器生成一台（單人：除錯模式；多人：請管理員在伺服器啟用兩個 MOD 後生成），
車輛 ID 是 `Base.<ModId>_<車>_<後綴>`；或加進生成表（第 4 節）。

### 畫圖要點

- 側視圖是從那一側看過去的車，所以兩側的字都正著寫，右側不用鏡像。
- 頂視圖看不到的地方（車門側面）取自側視圖，反過來也一樣；兩張視圖交界處工具會混合。跨過交界的線條兩張圖都要畫到。
- 玻璃、車燈、輪子、車內與沒上漆的飾板不管你畫什麼，都保持原廠的樣子。
- 小字會糊掉：整台車只有一張 2048 × 2048 的貼圖，遊戲預設用 512 顯示載具貼圖。字在模板上至少 64 px 高（車上約 19 公分）。
- 拖車左右兩面側牆是分開的，和車一樣。

## 2. 外觀包裡有什麼

```
MyPack/42/mod.info                                  require=\MinidoracatTeslaFor42
MyPack/42/media/scripts/vehicles/MyPack.txt         每款外觀一台車
MyPack/42/media/lua/shared/MyPack/Liveries.lua      向 Tesla Collection 登記
MyPack/42/media/textures/Vehicles/<車輛 ID>.png     工具烘好的貼圖
MyPack/README.txt                                   安裝說明與必須保留的署名
```

車輛腳本，寫法同原版的警車與公司車：

```
module Base
{
    vehicle MyPack_Cybertruck_Camo
    {
        template! = MinidoracatTesla_Body_Cybertruck,
        carModelName = MinidoracatTesla_Cybertruck,
        skin
        {
            texture = Vehicles/MyPack_Cybertruck_Camo,
        }
    }
}
```

登記。把項目加進佇列，寫在檔案最外層（不要包在事件裡：佇列只在遊戲啟動時讀一次），並保留 `or {}` 那一行，才不會蓋掉別的外觀包加的項目。不要直接呼叫主 MOD 的函式：你的檔案可能比主 MOD 先載入。

```lua
MinidoracatTeslaLiveries = MinidoracatTeslaLiveries or {}
MinidoracatTeslaLiveries[#MinidoracatTeslaLiveries + 1] = {
    api = 1,
    id = "MyPack_Cybertruck_Camo",          -- 車輛 ID，不含 "Base."
    base = "MinidoracatTesla_Cybertruck",   -- 原廠車
    uv = 2,                                 -- 工具烘貼圖時的貼圖版面版次
    name = "Urban Camo",                    -- 手機 App 顯示的名稱
    colors = { { h = 0.25, s = 0.5, v = 0.3 } },  -- 每個 skin 一筆、照順序：刮痕與掉漆的顏色
    -- picture = "media/textures/MyPack/app_Cybertruck_Camo.png",  -- 選填：手機 App 的車圖，480 × 240
}
```

`colors`：`h` 是 0 到 0.999，`s`、`v` 是 0 到 1；`weight`（遊戲選到那個 skin 的機率比重）是 1 以上的整數，同一款外觀的 `weight` 加起來最多 2147483647。`name`：遊戲的 Lua 讀取器會把
直接寫在 `.lua` 檔裡的非 ASCII 字（中文、日文）讀壞。工具會寫成位元組跳脫（`"\233\131\189"`）；手寫檔案時名稱用英數字，或照抄工具寫出的跳脫形式。

| 車身範本 | `base` | 警示燈 | 推桿 | 計程車頂燈 |
|---|---|---|---|---|
| `MinidoracatTesla_Body_ModelY` | `MinidoracatTesla_ModelY` | 有 | 有 | 沒有 |
| `MinidoracatTesla_Body_ModelYL` | `MinidoracatTesla_ModelYL` | 有 | 沒有 | 沒有 |
| `MinidoracatTesla_Body_Model3` | `MinidoracatTesla_Model3` | 有 | 有 | 有 |
| `MinidoracatTesla_Body_ModelS` | `MinidoracatTesla_ModelS` | 有 | 沒有 | 沒有 |
| `MinidoracatTesla_Body_ModelX` | `MinidoracatTesla_ModelX` | 有 | 有 | 沒有 |
| `MinidoracatTesla_Body_Cybertruck` | `MinidoracatTesla_Cybertruck` | 有 | 有 | 沒有 |
| `MinidoracatTesla_Body_Cybercab` | `MinidoracatTesla_Cybercab` | 有 | 沒有 | 沒有 |
| `MinidoracatTesla_Body_Semi` | `MinidoracatTesla_Semi` | 有 | 沒有 | 沒有 |
| `MinidoracatTesla_Body_Roadster` | `MinidoracatTesla_Roadster` | 沒有 | 沒有 | 沒有 |
| `MinidoracatTesla_Body_Roadster2` | `MinidoracatTesla_Roadster2` | 沒有 | 沒有 | 沒有 |
| `MinidoracatTesla_Body_SemiTrailer` | `MinidoracatTesla_SemiTrailer` | 沒有 | 沒有 | 沒有 |
| `MinidoracatTesla_Body_SemiTrailerPup` | `MinidoracatTesla_SemiTrailerPup`（28 呎；要 Tesla Collection `42.23.0-0.28.0` 以上） | 沒有 | 沒有 | 沒有 |
| `MinidoracatTesla_Body_SemiTrailerContainer` | `MinidoracatTesla_SemiTrailerContainer`（40 呎貨櫃；要 Tesla Collection `42.23.0-0.28.0` 以上） | 沒有 | 沒有 | 沒有 |

遊戲用車輛 ID 裡的字認某些車，所以：拖車外觀的 ID 一定要含 `Trailer`（不用寫 `colors`），其他外觀的 ID 不能含；任何 ID 都不能含
`burnt` 或 `smashed`（不分大小寫）。每個 `id` 必須是你的外觀包裡的一台車，而且它的 `carModelName` 等於 `base`；`colors` 的筆數要和那台車的 `skin` 數相同。

ID 裡其他的字會決定鑰匙在哪種殭屍身上（遊戲拿 ID 和殭屍的服裝比對）：含 `Police`、`Fire`、`Spiffo` 的車，鑰匙只會在穿那種服裝的殭屍身上；
`Ranger`、`Lights`、`Fossoil`、`Mail`、`Mccoy`、`Taxi`、`Van`、`Pickup`、`Small`、`Normal`、`SUV`、`Sports`、`Luxury`、`Modern` 也各自對應一組服裝
（`Luxury`、`Modern` 另外會把收音機換成紅色款）。不要無意間用到這些字，或者刻意用：警車外觀的 ID 含 `Police` 就很合適。

外觀被拒絕時，`console.txt` 有一行 `[MinidoracatTeslaFor42] livery <id> refused: <原因>`：`NOT_A_TABLE`、`NO_API`、`API_TOO_NEW`
（玩家的 Tesla Collection 比你的外觀包需要的舊）、`BAD_ID`、`UNKNOWN_BASE`、`NO_COLORS`、`BAD_COLOR`（也包括 `colors` 筆數和 skin 數不同）、`DUPLICATE_ID`、`NO_SCRIPT`
（沒有那個 ID 的車，或它的 `carModelName` 不是 `base`）。被拒絕的外觀，車還在遊戲裡，但已經不是特斯拉（沒有儀表、不能充電、App 看不到）：發布前把每一條拒絕都修好。

## 3. 警示燈、推桿、計程車頂燈與自己的零件

前三樣是主 MOD 畫的零件：在工具裡勾選，或在 `bake.js` 加 `--lightbar [red|blue]`、`--pushbar`、`--taxi-sign`。哪幾台車有哪一樣，看第 2 節的表。
工具把這些行寫在 `carModelName` 後面，順序是警示燈、推桿、計程車頂燈、你自己的零件，最後才是 skin。每個 `/part/<id>` 都要照寫：整台車的 `template =`
會換掉車子的碰撞形狀。

推桿和計程車頂燈要玩家的 Tesla Collection 是 `42.22.2-0.17.0` 以上；全紅、全藍的警示燈、`MinidoracatTeslaAPI.glassLast` 和跟大燈一起亮的燈面（`MinidoracatTeslaAPI.SHADER_API`）要 `42.22.2-0.18.0` 以上；`MinidoracatTeslaAPI.outerKit`（以及防護件變動時自動重跑自帶零件 `init`）要 `42.22.2-0.19.0` 以上；`MinidoracatTeslaAPI.roofRack`（以及 Cybertruck 車頂架變動時重跑）要 `42.22.2-0.23.0` 以上；其他車的架子（`roofRack` 的回傳值與變動時重跑、Model X 的車尾載物台、Cybercab 警示燈架高）要 `42.23.0-0.26.0` 以上。
在更舊的版本，車照樣載入；找不到的範本，`console.txt` 會有一行 `template "..." not found`：車上沒有推桿、計程車頂燈；全紅、全藍的警示燈沒有車頂燈架，燈光與警笛照常（遊戲從 `lightbar` 區塊產生它們）。你自己的零件照常顯示（範本在你的外觀包裡），只是沒有 `glassLast`；照下方守衛寫的燈面不會顯示，守衛了 `outerKit` 或 `roofRack` 的零件會維持一直顯示。

### 警示燈

勾選警示燈會在車輛腳本加這幾行；燈、警笛、圓盤選單項目與多人同步都是遊戲原版警車的：

```
        template = MinidoracatTesla_Lightbar_Cybertruck/part/lightbar,
        lightbar
        {
            soundSiren = VehicleSiren,
            leftCol = 1;0;0,
            rightCol = 0;0;1,
        }
```

模型上的燈罩是左紅右藍；`leftCol`、`rightCol` 是照在地上的光，保持一樣。要兩邊都紅或都藍，用下表的範本與顏色（在工具選燈罩顏色就會這樣寫）：

| 燈罩 | 範本 | `leftCol` | `rightCol` |
|---|---|---|---|
| 左紅右藍 | `MinidoracatTesla_Lightbar_<Car>` | `1;0;0` | `0;0;1` |
| 全紅 | `MinidoracatTesla_LightbarRed_<Car>` | `1;0;0` | `1;0;0` |
| 全藍 | `MinidoracatTesla_LightbarBlue_<Car>` | `0;0;1` | `0;0;1` |

`<Car>` 是第 2 節有警示燈的車（`Cybertruck`、`Model3`、`ModelY`、`ModelYL`、`ModelS`、`ModelX`、`Cybercab`、`Semi`）；三種的零件都叫 `lightbar`，一台車只能接一個。
Model 3、Model Y、Model Y L、Model S 的防撞桿套件（主 MOD 的升級件）在警示燈的位置有車頂籃：裝著套件時，警示燈會架到車頂籃上面。
Cybercab 裝著車頂架時，警示燈同樣會架到車頂架上面；Cybercab 的防撞桿套件沒有車頂籃，不會移動警示燈。

### 推桿

```
        template = MinidoracatTesla_PushBar_Cybertruck/part/TeslaPushBar,
```

裝在前保桿的警車推桿，只是外觀：不加防護、沒有車況，機械介面也看不到。車子裝上防撞桿套件（主 MOD 的升級件）時推桿會藏起來、換成防撞桿；
拆掉套件，推桿就回來。

### 計程車頂燈

```
        template = MinidoracatTesla_TaxiSign_Model3/part/TeslaTaxiSign,
```

車頂黃底的 `TAXI` 燈箱，開大燈時亮，所以要有 12V 電瓶的電、至少一顆大燈是好的。它裝在警示燈的位置：一台車只能有其中一樣，工具裡兩者只能選一個。
車子裝上防撞桿套件時，燈箱和警示燈一樣架到套件的車頂籃上面。

### 自己的零件

外觀包可以加自己的零件（尾翼、LED 燈條、座位上的公仔）：把零件寫在外觀包自己的範本裡，在車輛腳本用一行接上，放在主 MOD 的零件之後、skin 之前：

```
        template = MyPack_Aero_ModelS/part/TeslaLiveryAero,
```

命令列工具用 `--part MyPack_Aero_ModelS/part/TeslaLiveryAero`（一個零件給一次，照你要的順序）；網頁工具在你拖回外觀包 zip 時會保留這些行。工具會檢查這幾條規則：

- 範本名以你的 Mod ID 加 `_` 開頭：範本名是所有 MOD 共用的，同名的兩個會被合成一個。
- 零件 id 以 `TeslaLivery` 開頭，同一台車不重複。Tesla Collection 永遠不用這個開頭，你的零件就不會取代車子原本的零件；零件 id 和車子原本的某個零件相同，會在所有存檔裡取代它。
- 零件和 skin 一樣只能加在最後：已發布的車要保留它原有的零件與順序。`bake.js` 重烘時拿掉或移動零件會被拒（沒發布過的車加 `--replace-parts`）。
- 範本寫在 `module Base` 裡：沒寫 module 的範本名，遊戲只在 `Base` 找。
- 一台車連你的零件最多 128 個：多人連線用一個有號 byte 傳零件編號。

範本照主 MOD 推桿的寫法：沒有物品，所以零件沒有車況、機械介面看不到、拆不下來；模型由零件的 `init` 顯示，遊戲在伺服器與每位玩家那邊、每次車子載入時都會跑它：

```
module Base
{
    template vehicle MyPack_Aero_ModelS
    {
        part TeslaLiveryAero
        {
            category = nodisplay,
            setAllModelsVisible = false,
            model Aero
            {
                file = MyPack_Aero_ModelS,
            }
            lua
            {
                init = MyPack.InitAero,
            }
        }
    }
}
```

```lua
MyPack = MyPack or {}
function MyPack.InitAero(vehicle, part)
    part:setModelVisible("Aero", true)
    if MinidoracatTeslaAPI and MinidoracatTeslaAPI.glassLast then MinidoracatTeslaAPI.glassLast(vehicle) end
end
```

遊戲照模型顯示的先後畫一台車，而車窗是半透明的：在車窗之後才顯示的模型，從某些角度會被玻璃蓋住。`MinidoracatTeslaAPI.glassLast(vehicle)` 把玻璃移回最後。
每次顯示你零件的模型之後都呼叫它；它只改呼叫的那台機器（專用伺服器上不做事），所以在顯示模型的地方呼叫（`init` 在每台機器都會跑）。呼叫前先確認它存在：舊版 Tesla Collection 沒有它。

檢查外觀包的車輛腳本：在 Tesla Collection 的 repo 跑 `python scripts/vehicle_parts.py --extra <你的外觀包>/42/media/scripts`（先把腳本開頭的 `PZ` 改成你遊戲的 `media/scripts` 資料夾）：
每台車要原樣保留車子的零件，接著是主 MOD 的零件，最後只能是 `TeslaLivery` 開頭的零件。

#### 跟大燈一起亮的燈面

如果要讓自己零件的一部分跟著大燈亮（例如車頂 LED 燈條的發光面），把燈面拆成同一個零件的第二個 model：外殼與支架留在原本的 `vehiclewheel` model（用你自己的貼圖），燈面改用主 MOD 的車輛 shader `MinidoracatTesla_vehicle`（`42.22.2-0.18.0` 以上，外觀包 `api` 維持 1，貼圖不必重烘）。同一個零件可以同時顯示多個 model，原本的零件 id 與範本名不變。

燈面的 model 腳本不要寫 `texture`（車輛 shader 一律讀車身貼圖，不會讀 model 自己的貼圖），`static`、`invertX` 與 `scale` 照外殼那份寫，也不寫 `offset`（位置寫在零件範本裡，見下面）：

```
module Base
{
    model MyPack_LedBar_Lamp
    {
        mesh = vehicles/MyPack_LedBar_Lamp,
        shader = MinidoracatTesla_vehicle,
        static = true,
        invertX = false,
        scale = 0.5495,
    }
}
```

燈面網格要有兩層 UV、法線朝外：第一層（`UV0`）內容不會被讀但必須存在，第二層（`UV1`）每個頂點都填 `(-81.5, 0.5)`（cell 17）。**`v` 一律填 `0.5`，其他 `v` 值保留；只使用 cell 17，其餘 cell 是主 MOD 內部的。** 網格只能有這兩層 UV：遊戲照順序讀前兩層，從外殼拆出來的面通常已帶著一層，要先刪掉，不然遊戲讀到的第二層不是 cell 17，燈面會顯示成車身貼圖、不會亮。匯出 FBX 時不要把 UV 夾在 0–1 之間（做法見主 MOD 的 `scripts/blender/skf/lightbar.py` `make_object()` 與 `scripts/blender/common/pzveh.py` `export_fbx()`）：

```python
me = bpy.context.object.data            # 只含燈面的網格，法線朝外
while me.uv_layers:                     # 只能有下面兩層
    me.uv_layers.remove(me.uv_layers[0])
uv0, uv1 = me.uv_layers.new(name="UV0"), me.uv_layers.new(name="UV1")
for l in me.loops:
    uv0.data[l.index].uv = (0.5, 0.5)   # 不會被讀，但第一層要在
    uv1.data[l.index].uv = (-81.5, 0.5) # cell 17
```

外殼在燈面後面要留一個面，燈面比外殼凸出幾毫米：舊版上燈面不顯示時看到的是外殼，不是洞；兩個面重疊在同一個平面上會閃爍。

在零件範本的 `model Default`（外殼）後面加第二個 `model Lamp`。`model Default` 有寫 `offset`、`rotate` 的話，`model Lamp` 寫得一樣；外殼沒寫就都不寫：

```
module Base
{
    template vehicle MyPack_LedBar_Cybertruck
    {
        part TeslaLiveryLedBar
        {
            category = nodisplay,
            setAllModelsVisible = false,
            model Default
            {
                file = MyPack_LedBar,
            }
            model Lamp
            {
                file = MyPack_LedBar_Lamp,
            }
            lua
            {
                init = MyPack.InitLedBar,
            }
        }
    }
}
```

`init` 檢查 `MinidoracatTeslaAPI.SHADER_API` 後才顯示燈面：

```lua
MyPack = MyPack or {}
function MyPack.InitLedBar(vehicle, part)
    part:setModelVisible("Default", true)
    local api = MinidoracatTeslaAPI
    part:setModelVisible("Lamp", api ~= nil and (api.SHADER_API or 0) >= 1)
    if api and api.glassLast then api.glassLast(vehicle) end
end
```

在沒有 `SHADER_API` 的舊版 Tesla Collection 上，燈面不會顯示（露出後面的外殼），避免走到未定義的色格。

- **亮的條件**：和大燈、計程車頂燈相同——大燈開著、12V 電瓶有電、左右至少一顆大燈是好的。
- **顏色**：只有白色（亮時純白、不受環境光壓暗；沒亮時是受光照的淡灰白，深淺可能微調）。
- **只亮燈面，不照亮地面**：不會額外產生照在地上的燈光光錐。
- **哨兵模式**：哨兵警報閃燈時，燈面會跟著大燈一起閃。

#### 讓位給防撞桿套件

如果你自己的零件裝在會和主 MOD 防撞桿套件（外側防護件，`Base.MinidoracatTesla_ArmorOuter`）重疊的位置——例如前保桿、護桿或車頂架——可以在零件的 `init` 檢查 `MinidoracatTeslaAPI.outerKit(vehicle)`（需要 Tesla Collection `42.22.2-0.19.0` 以上）：

```lua
MyPack = MyPack or {}
function MyPack.InitBumper(vehicle, part)
    local api = MinidoracatTeslaAPI
    local show = not (api and api.outerKit and api.outerKit(vehicle))
    part:setModelVisible("Default", show)
    if show and api and api.glassLast then api.glassLast(vehicle) end
end
```

- 裝著外側防護件時 `outerKit(vehicle)` 回 `true`（耐久歸 0 但未拆下時仍為 `true`，因為防撞桿照常顯示）；裝車身補強套件（內側防護件）或沒裝時回 `false`。
- 每當防護件裝上、拆下，或由管理員修車裝上時，Tesla Collection 會自動在伺服器（或單人）重新執行車上每個 `TeslaLivery*` 零件的 `init`（每個呼叫皆包在 `pcall` 裡；拆下防護件時也會替每位客戶端把車窗玻璃排回最後）。
- 只有伺服器（或單人）會重跑。多人時客戶端只收到伺服器送來的模型顯示結果，所以跟防護件有關的事都用 `setModelVisible` 表達。
- `init` 出錯時，防護件照常裝上或拆下；伺服器的 `console.txt` 會記 `livery part <零件 id>: init <函式名> failed: <訊息>`（找不到函式時寫 `not found`）。
- **`init` 要能重複執行**：同一台車在每次載入、每次裝卸防護件與管理員修理時都會再跑一次 `init`，所以不要在裡面重複註冊事件監聽器或無條件累加計數器。
- 呼叫前先以 `api and api.outerKit` 守衛：在沒有 `outerKit` 的舊版 Tesla Collection 上，`show` 會維持 `true`，零件照舊一直顯示。如果同一個零件也有跟大燈亮的 `Lamp` model，把 `Lamp` 也一併受 `show` 控制，才不會外殼藏起而燈面還留著。

#### 讓位給車頂架

有五款車的車頂架裝在 `TeslaRoofRack` 零件：Cybertruck（三款擇一）、Cybercab、Semi、Roadster（車尾行李架）和 Roadster Rocket（車頂箱）。如果你自己的零件裝在會和架子重疊的位置，可以在零件的 `init` 檢查 `MinidoracatTeslaAPI.roofRack(vehicle)`（Cybertruck 需要 Tesla Collection `42.22.2-0.23.0` 以上，其他四款車需要 `42.23.0-0.26.0` 以上）：

```lua
MyPack = MyPack or {}
function MyPack.InitPlating(vehicle, part)
    local api = MinidoracatTeslaAPI
    local show = not (api and api.roofRack and api.roofRack(vehicle) == "RoofRackBed")
    part:setModelVisible("Rack", show)
    if show and api and api.glassLast then api.glassLast(vehicle) end
end
```

- `roofRack(vehicle)` 回裝著的款式，原廠車和外觀車都一樣：
  - `"RoofRack"`：Cybertruck 鋼管籃、Roadster 車尾行李架
  - `"RoofRackDeck"`：Cybertruck 平台、Cybercab 車頂架、Semi 車頂架
  - `"RoofRackBed"`：Cybertruck 車斗架，從後車門上方到尾門前
  - `"RoofRackPod"`：Roadster Rocket 車頂箱
  - `nil`：沒有裝，或車上沒有 `TeslaRoofRack` 零件（Model 3、Model Y、Model Y L、Model S、Model X）
- Model 3、Model Y、Model Y L、Model S 的車頂籃是防撞桿套件的一部分，要讓位給它就檢查 `outerKit`。
- Model X 的車尾載物台是另一個零件 `TeslaHitchRack`，所以 `roofRack` 對 Model X 一律回 `nil`。要讓位給它，就自己看這個零件：

  ```lua
  local hitch = vehicle:getPartById("TeslaHitchRack")
  local hitchRack = hitch ~= nil and hitch:getInventoryItem() ~= nil
  ```
- 架子（包括車尾載物台）裝上、拆下或由管理員修車裝上時，會和上面的防護件一樣重跑車上每個 `TeslaLivery*` 零件的 `init`（伺服器或單人、包在 `pcall` 裡，拆下時把車窗玻璃排回最後），上一段的各點都適用：顯示與否用 `setModelVisible` 表達，`init` 要能重複執行。
- 同一個零件要同時讓位給防撞桿套件和車頂架時，在同一個 `init` 裡兩個都檢查。
- 呼叫前先以 `api and api.roofRack` 守衛：在舊版 Tesla Collection 上零件照舊一直顯示。

## 4. 把車放進世界

在 `media/lua/shared/` 底下的檔案、寫在檔案最外層（不要包在事件裡），把車加進遊戲的生成表：

```lua
require "MinidoracatTesla/API"
local Z = VehicleZoneDistribution
local API = MinidoracatTeslaAPI
if API and (API.LIVERY_API or 0) >= 1 and API.baseOf("MinidoracatTesla_Cybertruck") and Z and Z.police and Z.police.vehicles then
    Z.police.vehicles["Base.MyPack_Cybertruck_Patrol"] = { index = -1, spawnChance = 5 }
end
```

這個檢查是為了：玩家的 Tesla Collection 比你的外觀包需要的舊（`1` 是你的外觀的 `api`）或沒有那台車時，車不會生成（否則會生出沒有零件的空殼，或不是特斯拉的車）。區域名稱在遊戲的
`media/lua/shared/VehicleZoneDefinition.lua`（`parkingstall`、`good`、`police`、`fire`、`ambulance`、`spiffo`、`fossoil`…）。只用名稱全小寫的區域：
遊戲查表前會把區域名稱轉成小寫，寫進名稱含大寫的區域（`luxuryDealership`、`middleClass`）的車不會生成。

### Semi 與拖車

Tesla Semi 與它的拖車不走 `VehicleZoneDistribution`（原版車位太短），所以不要把它們加進那張表；Tesla Collection 會自己在夠長的停車場放置，放車時從 `MinidoracatTeslaAPI.semiSpawns` 抽選要生成的腳本（需要 Tesla Collection `42.22.2-0.19.0` 以上）：

```lua
require "MinidoracatTesla/API"
local API = MinidoracatTeslaAPI
if API and (API.LIVERY_API or 0) >= 1 and API.semiSpawns then
    if API.baseOf("MinidoracatTesla_Semi") then
        API.semiSpawns.semi.vehicles["Base.MyPack_Semi_Fleet"] = { spawnChance = 10 }
    end
    if API.baseOf("MinidoracatTesla_SemiTrailer") then
        API.semiSpawns.trailer.vehicles["Base.MyPack_SemiTrailer_Fleet"] = { spawnChance = 10 }
    end
end
```

- 28 呎拖車和 40 呎貨櫃各有自己的表：`API.semiSpawns.pup` 放 `MinidoracatTesla_SemiTrailerPup` 的外觀，`API.semiSpawns.container` 放 `MinidoracatTesla_SemiTrailerContainer` 的外觀；`42.23.0-0.28.0` 之前的版本沒有這兩張表，寫之前先用 `if API.semiSpawns.pup then`、`if API.semiSpawns.container then` 守衛。這兩款的車身範本也是同一版才有，守衛擋不住腳本：在舊版上，用它們的外觀讀不到車身，所以外觀包要註明需要 Tesla Collection `42.23.0-0.28.0` 以上。
- 原廠 Semi 與拖車預設各是 `spawnChance = 100`。伺服器在每次放車當下才讀 `API.semiSpawns.<semi|trailer|pup|container>.vehicles`（寫在檔案最外層或在 `OnInitGlobalModData` 調整權重都可以），並依 `spawnChance` 的比例抽選（支援浮點權重、上限 `1000000`；設為 `0` 以下會安靜停用該列）。
- 只有腳本是該原廠車或其已登記的外觀才算合格；如果沒有合格列，會退回原廠車。
- 寫之前先以 `API.semiSpawns` 與 `API.baseOf(...)` 守衛：在沒有 `semiSpawns` 的舊版 Tesla Collection 上會安全略過 Semi 與拖車列，不影響其他車款生成。
- 放下你的外觀時，伺服器 log 的 `semi spawn: placed at ...` 那行結尾會加 `as <腳本>`（原廠車沒有）。不合格的列每個鍵記一次 `semi spawn: row <鍵> skipped: ...`。
- **舊存檔**：伺服器替每個停車場的 Semi 與拖車各記一個「已處理」。某個停車場已經處理過哪一種車，就不會為那種車重新放；只有那種車還沒處理過的停車場才會抽到新的列。

## 5. 保護存檔的規則

- **發布過的車輛 ID 不要改名、不要刪。** 存檔用 ID 記車。
- **提醒玩家不要從進行中的存檔移除你的外觀包。** 遊戲會把那些車換成別的隨機車款，前車廂裡的東西會不見；之後裝回外觀包也變不回來。
- **skin 只能加在最後。** 車用序號記自己的 skin；`colors` 照同樣的順序。
- **每個 ID 都用你的 Mod ID 開頭。** 兩個外觀包用了同一個車輛 ID 會互相弄壞。
- **手改過的外觀包之後都要手改。** 指令工具和網頁工具（把外觀包的 zip 拖回去時）只在外觀包的車輛腳本和 `Liveries.lua` 跟它自己寫出的完全一樣時才追加；不一樣就停下、什麼都不改，所以不會弄丟你改的內容或 ID。
  你改過的 `mod.info`、`README.txt` 會原樣保留。只差大小寫的兩個 ID 會被拒絕。
- **`uv`**：Tesla Collection 改了某台車的貼圖版面時，log 會寫
  `made for UV 1 of its car, now 2 (its texture needs baking again)`。用最新的工具把五張圖重烘一次、發布更新；ID 不變。網頁工具在你拖回外觀包 zip 時會標出這樣的外觀，但不能取代包裡已有的外觀：用 `bake.js` 和同一個 `--id` 重烘（`--lightbar`、`--pushbar`、`--taxi-sign`、`--part` 照原本的再給一次）。
- 多人：伺服器和每位玩家的外觀包版本要相同。

## 6. 授權

工具替你做出的貼圖，可以放在需要 Tesla Collection 的外觀包裡免費發布。Tesla Collection 的模型與其他貼圖不能放進你的外觀包。

你的貼圖含有從車身烘出的明暗，而車身改作自下列作品。保留工具寫進 `README.txt` 的署名，並放到你的 Workshop 頁面：

| 車 | 車身來源 | 授權 | 你的外觀包 |
|---|---|---|---|
| Model Y | BloxBloger「2026 Tesla Model Y Performance」 | CC BY-NC 4.0 | 不得營利、要署名 |
| Model Y L | BloxBloger「2025 Tesla Model Y」 | CC BY-NC 4.0 | 不得營利、要署名 |
| Model 3 | RBLXSupercars「2024 Tesla Model 3」（brandonleong28 轉載） | CC BY 4.0 | 要署名 |
| Model S | ValentunW（Lals）「Tesla Model S Plaid」 | CC BY 4.0 | 要署名 |
| Model X | Abdul.Hannan「Tesla Model X」 | CC BY 4.0 | 要署名 |
| Cybertruck | adamsochi2010（Mr3DDD）「Tesla CyberTruck」 | CC BY 4.0 | 要署名 |
| Roadster | the 86 guy「2008 Tesla Roadster」 | CC BY 4.0 | 要署名 |
| Cybercab、Semi、拖車、Roadster Rocket | Tesla Collection 自製 | 見 `LICENSE-ASSETS.md` | 不用另外署名 |

各作品的連結在 [`CREDITS.md`](../../CREDITS.md)。真實的警察、政府或企業標誌，沒有使用權就不要放在外觀上。
