# 教程：制作一辆黑白警用 Cybertruck

[English](TUTORIAL.md)

这份教程带你从一张空白模板做到在游戏里看到车。每个栏位的完整规则在[作者指南](README_ZH.md)，这里只走一遍流程。

![成品：游戏里的黑白警用 Cybertruck，旁边是原厂的 Cybertruck](tutorial/result.jpg)

## 你需要

- Project Zomboid Build 42，并订阅 [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237)（`42.22.2-0.16.0` 以上）。
- 支持图层、能保存透明 PNG 的绘图软件（Krita、GIMP、Photopea、Photoshop 都可以）。
- 不想画图、只想先试工具：下载示例的五张图
  （[左](tutorial/sample/left.png)、[右](tutorial/sample/right.png)、[顶](tutorial/sample/top.png)、[前](tutorial/sample/front.png)、[后](tutorial/sample/rear.png)），直接跳到步骤 3。

## 步骤 1：选车，下载线稿模板

打开工具：<https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

工具在你的浏览器里运行，图片不会上传。右上角可以切换语言和浅色／深色主题。

![步骤 1 的画面](tutorial/zh-hans/step1.png)

1. **车型**：选择 `Tesla Cybertruck (Cyberbeast)`。
2. **底色（未绘制的区域）**：选择 `隐形黑`。你没画的地方都会是这个颜色，所以黑白警车只需要画白色的部分。
3. **漆面**：选择 `亮面`（Cybertruck 默认是 `不锈钢`）。
4. 点击 **下载五张线稿模板（.zip）**，解压后会得到 `cybertruck_template_left.png` 以及右、顶、前、后四张模板。

## 步骤 2：在模板上绘制

模板长这样。车身（浅色）是可以画上去的区域；玻璃、车灯、轮子和深灰色饰板无论画什么都保持原厂样子。

![左视图的线稿模板](tutorial/template-left.png)

在绘图软件中打开模板，**新建一个图层**，画在新图层上：

![模板上面叠一层：白色车门、POLICE、徽章、LOUISVILLE](tutorial/paint-layers.png)

画完后把**模板图层隐藏**，保存为 PNG。导出的图片只包含你画的内容，其余部分透明（下图的灰白格子就是透明）：

![导出的图片：只有画上去的部分，其余透明](tutorial/paint-export.png)

五张图都按这样处理。需要注意：

- 图片尺寸要和模板完全一致，不要裁剪或缩放。
- 右视图是从车身右侧看过去，文字按正常方向写，不要镜像。
- 不想画的视图可以不放，那一面会保持底色。
- 文字不要太小：在模板上至少 64 px 高，否则游戏里会糊掉。
- 文件名里保留 `left`、`right`、`top`、`front` 或 `rear`：工具靠它把图片放进对应位置。
- 更多绘图要点见作者指南的“[畫圖要點](README_ZH.md#畫圖要點)”。

## 步骤 3：把图片放回工具，查看预览

![步骤 3 的画面](tutorial/zh-hans/step3.png)

1. 把五张 PNG 一次拖到 **把五张 PNG 一起拖到这里**（或点击 **选择文件** 一起选中）。
2. 每张图按文件名自动放进对应的格子。也可以一张一张放：拖到那一格，或点击那一格的 **浏览**。
3. 勾选 **加上警灯**，车顶就会有警灯和警笛；下面的 **灯罩颜色** 菜单保持 **红蓝（警车）**，或改成 **红红（消防）**、**蓝蓝（救护）**。再下一行 **加上警车推杆** 会在前保险杠加装推杆（Cybertruck、Model 3、Model Y、Model X），这个例子不勾选。Model 3 另有 **加上出租车顶灯**。
4. 右侧的预览会自动更新。**车身预览** 显示整辆车：拖拽可以旋转，滚轮可以缩放。亮面、哑光只是接近游戏里的效果。
5. **摊平贴图** 是游戏实际使用的整张贴图。位置不对就回绘图软件修改，再放进来一次。

## 步骤 4：命名并下载

![步骤 4 的画面](tutorial/zh-hans/step4.png)

1. **游戏内显示名称**：例如 `Louisville Police`（手机 App 和仪表盘会显示）。
2. **外观 ID 后缀**：例如 `Patrol`。
3. **Mod ID**：例如 `MyPoliceTesla`。只能使用英文字母、数字和下划线。
4. **MOD 名称（选填）**：例如 `My Police Tesla`。这是玩家在游戏 MOD 列表里看到的名字；留空就用 Mod ID。
5. 下方的框显示这辆车在游戏里的 ID：`Base.MyPoliceTesla_Cybertruck_Patrol`。
6. 点击 **下载外观包（.zip）**。
7. 绿色框会告诉你解压到哪里，并再次列出刷车用的车辆 ID。
8. 同一个外观包里还想做其他涂装（同一款车或别的车）：下载前点击 **＋再做一款，加进同一个外观包**。当前这一款会加入清单、两个名称清空，再从步骤 1 做下一款。之后点击 **下载外观包（.zip）**，清单里的和当前画面上的会一起打包进同一个 zip。

Mod ID 和车辆 ID 发布之后就不能修改，修改会让玩家存档里的车变成别的车。填之前先想好。

## 步骤 5：安装进游戏

把 zip 解压到 `%USERPROFILE%\Zomboid\mods\`，解压完应该是这样：

```
Zomboid\mods\MyPoliceTesla\
├─ README.txt
├─ common\ …
└─ 42\
   ├─ mod.info
   └─ media\ …
```

启动游戏，在 MOD 菜单中同时启用 **Tesla Collection** 和你的 **My Police Tesla**。

## 步骤 6：在游戏里看车

外观包不会自己把车放进世界。先用调试模式或管理员的刷车工具生成一辆，车辆 ID 是 `Base.MyPoliceTesla_Cybertruck_Patrol`。

![成品的四个方向](tutorial/result.jpg)

它完全就是一辆 Cybertruck：电量、充电、仪表盘、手机 App、升级件都和原车一样，只有外观不同。按 V 打开轮盘菜单可以开关警灯和警笛。

## 之后：向同一个外观包继续加车

留好那个 zip。以后想再加车：

![向之前做的外观包里加车](tutorial/zh-hans/step7.png)

1. 打开工具，先别添加任何涂装，把旧的 zip 拖到 **已经有外观包？把 .zip 拖进来继续加**（或点击 **选择 .zip**）。
2. Mod ID 会锁定为旧外观包的 ID，这样玩家存档里已有的车 ID 才不会变。点击 **清空外观包** 可以解锁。
3. 旧的外观排在清单最前面，标着“从 zip 文件名读回”。旧款不能单独移除：移除了，存档里那些车会变成别的车。
4. 按步骤 1 到 4 做新的一款，点击 **下载外观包（.zip）**。解压覆盖 `Zomboid\mods\` 里的旧文件夹。你手动修改过的 `mod.info` 或 `README.txt` 会保留你的版本，工具会列出原本要添加的行；你另外放进外观包的文件也会原样保留。

## 接下来

- 让车自己刷新在世界里（例如警局停车场）：见作者指南“[4. 把車放進世界](README_ZH.md#4-把車放進世界)”。
- 发布到 Workshop 之前先读：“[5. 保護存檔的規則](README_ZH.md#5-保護存檔的規則)”和“[6. 授權](README_ZH.md#6-授權)”。
- 涂装没出现，或车不像特斯拉：在 `console.txt` 里搜索 `livery <id> refused`，原因列在作者指南第 2 节。
