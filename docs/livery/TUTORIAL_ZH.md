# 示範教學：做一台黑白警用 Cybertruck

[English](TUTORIAL.md)

這份教學帶你從一張空白模板做到在遊戲裡看到車。每個欄位的完整規則在[作者指南](README_ZH.md)，這裡只走一遍流程。

![成品：遊戲裡的黑白警用 Cybertruck，旁邊是原廠的 Cybertruck](tutorial/result.jpg)

## 你需要

- Project Zomboid Build 42，並訂閱 [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237)（`42.22.2-0.16.0` 以上）。
- 有圖層、能存透明 PNG 的繪圖軟體（Krita、GIMP、Photopea、Photoshop 都可以）。
- 不想畫圖、只想先試工具：下載範例的五張圖
  （[左](tutorial/sample/left.png)、[右](tutorial/sample/right.png)、[頂](tutorial/sample/top.png)、[前](tutorial/sample/front.png)、[後](tutorial/sample/rear.png)），直接跳到步驟 3。

## 步驟 1：選車，下載線稿模板

打開工具：<https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

工具在你的瀏覽器裡執行，圖不會上傳。右上角可以換語言和亮色／暗色主題。

![步驟 1 的畫面](tutorial/zh/step1.png)

1. **車款**選 `Tesla Cybertruck (Cyberbeast)`。
2. **底色（沒畫到的地方）**選 `隱形黑`。你沒畫的地方都會是這個顏色，所以黑白警車只要畫白色的部分。
3. **漆面**選 `亮面`（Cybertruck 預設是 `不鏽鋼`）。
4. 按 **下載五張線稿模板（.zip）**，解壓縮後會有 `cybertruck_template_left.png` 和右、頂、前、後四張模板。

## 步驟 2：在模板上畫

模板長這樣。車身（淺色）是畫得上去的地方；玻璃、車燈、輪子和深灰色的飾板不管畫什麼都保持原廠的樣子。

![左視圖的線稿模板](tutorial/template-left.png)

在繪圖軟體打開模板，**新增一個圖層**，畫在新圖層上：

![模板上面疊一層：白色門板、POLICE、徽章、LOUISVILLE](tutorial/paint-layers.png)

畫完把**模板那一層關掉**，存成 PNG。存出來的圖只有你畫的東西，其他地方透明（下圖的灰白格子就是透明）：

![匯出的圖：只有畫上去的部分，其餘透明](tutorial/paint-export.png)

五張圖都這樣做。要注意的事：

- 圖的尺寸要和模板一樣，不要裁切或縮放。
- 右視圖是從車的右邊看過去，字照正常方向寫，不用鏡像。
- 不想畫的視圖可以不放，那一面就是底色。
- 字不要太小：在模板上至少 64 px 高，不然遊戲裡會糊掉。
- 檔名裡留著 `left`、`right`、`top`、`front` 或 `rear`：工具靠它把圖放到對的位置。
- 更多畫圖要點在作者指南的「[畫圖要點](README_ZH.md#畫圖要點)」。

## 步驟 3：把圖放回工具，看預覽

![步驟 3 的畫面](tutorial/zh/step3.png)

1. 把五張 PNG 一次拖到 **把五張 PNG 一起拖到這裡**（或按 **選擇檔案** 一起選）。
2. 每張圖照檔名自動放到對應的位置。也可以一張一張放：拖到那一格，或按那一格的 **瀏覽**。
3. 勾 **加上警示燈**，車頂就有警示燈和警笛；下面的 **燈罩顏色** 選單維持 **紅藍（警車）**，或改成 **紅紅（消防）**、**藍藍（救護）**。再下一列 **加上警車推桿** 會在前保險桿加一支推桿（Cybertruck、Model 3、Model Y、Model X），這個例子不勾。Model 3 另有 **加上計程車頂燈**。
4. 右邊的預覽會自己更新。**車身預覽** 是整台車：拖曳可以轉，滾輪可以縮放。亮面、霧面只是接近遊戲裡的樣子。
5. **攤平貼圖** 是遊戲實際用的整張貼圖。位置不對就回繪圖軟體改，再放一次。

## 步驟 4：命名，下載

![步驟 4 的畫面](tutorial/zh/step4.png)

1. **遊戲內顯示名稱**：例如 `Louisville Police`（手機 App 和儀表會顯示）。
2. **外觀 ID 後綴**：例如 `Patrol`。
3. **Mod ID**：例如 `MyPoliceTesla`。只能用英文字母、數字和底線。
4. **MOD 名稱（選填）**：例如 `My Police Tesla`。這是玩家在遊戲的 MOD 清單看到的名字；不填就用 Mod ID。
5. 下面的框顯示這台車在遊戲裡的 ID：`Base.MyPoliceTesla_Cybertruck_Patrol`。
6. 按 **下載外觀包（.zip）**。
7. 綠色的框告訴你解壓縮到哪裡，並再列一次生車用的車輛 ID。
8. 同一個外觀包還想做別款（同一台車或別台車）：下載前按 **＋再做一款，加進同一個外觀包**。這一款會進清單、兩個名稱清空，再從步驟 1 做下一款。之後按 **下載外觀包（.zip）**，清單和畫面上這一款會一起放進同一個 zip。

Mod ID 和車輛 ID 發布之後就不能改，改了會讓玩家存檔裡的車變成別的車。先想好再填。

## 步驟 5：裝進遊戲

把 zip 解壓縮到 `%USERPROFILE%\Zomboid\mods\`，解完應該是這樣：

```
Zomboid\mods\MyPoliceTesla\
├─ README.txt
├─ common\ …
└─ 42\
   ├─ mod.info
   └─ media\ …
```

開遊戲，在 MOD 清單同時啟用 **Tesla Collection** 和你的 **My Police Tesla**。

## 步驟 6：在遊戲裡看車

外觀包不會自己把車放進世界。先用除錯模式或管理員的載具生成器生一台，車輛 ID 是 `Base.MyPoliceTesla_Cybertruck_Patrol`。

![成品的四個方向](tutorial/result.jpg)

它就是一台 Cybertruck：電量、充電、儀表、手機 App、升級件都和原車一樣，只有外觀不同。按 V 開圓盤可以開警示燈和警笛。

## 之後：在同一個外觀包加車

zip 要留著。之後想再加車：

![在之前做的外觀包裡加車](tutorial/zh/step7.png)

1. 打開工具，先別加任何一款，把舊的 zip 拖到 **已經有外觀包？把 .zip 拖進來繼續加**（或按 **選擇 .zip**）。
2. Mod ID 會鎖成舊外觀包的，玩家存檔裡已經有的車 ID 才不會變。按 **清空外觀包** 可以解除。
3. 舊的外觀排在清單最前面，標著「從 zip 檔名讀回」。舊款不能單獨移除：移除了，存檔裡那些車會變成別的車。
4. 照步驟 1 到 4 做新的一款，按 **下載外觀包（.zip）**。解壓縮蓋過 `Zomboid\mods\` 裡的舊資料夾。你手改過的 `mod.info` 或 `README.txt` 會保留你的版本，工具會列出它本來要加的行；你另外放進外觀包的檔案會原樣帶回。

## 接下來

- 讓車自己出現在世界裡（例如警局停車場）：作者指南「[4. 把車放進世界](README_ZH.md#4-把車放進世界)」。
- 發布到 Workshop 之前一定要讀：「[5. 保護存檔的規則](README_ZH.md#5-保護存檔的規則)」和「[6. 授權](README_ZH.md#6-授權)」。
- 外觀沒出現、車不像特斯拉：看 `console.txt` 裡的 `livery <id> refused`，原因對照作者指南第 2 節。
