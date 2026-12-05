[h1]Minidoracat Tesla Collection for B42 42.22.2-0.15.1[/h1]
[i]2026-12-05[/i]

[b]English summary[/b]
[list]
[*] A parked Semi with its motor running no longer keeps bumping players and zombies who walk up to it. It now settles within a second or two, also after being pushed, hit or entered.
[*] Old saves need no respawn. On a server, an old Semi may look about 10 cm above the road until someone gets in, drives it or hitches a trailer.
[*] The Semi's centre of mass is a little lower and the light drag off the throttle is gone: full braking is slightly shorter, and it coasts about 20% further (14% with a trailer).
[*] A Semi with all four brakes removed and nobody at the wheel keeps rolling slowly after a push on flat ground.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]停著的 Semi 馬達沒關時，會一直撞到走近車頭的人[/b]：停好下車後，車頭在物理上一直沒有靜止，走近的玩家與殭屍會被撞得一直踉蹌。現在停好後一兩秒內就會靜止，被推、被撞、有人上下車後也一樣；停在坡上也不再撞人。影響 0.10.0（Semi 加入）以來的所有版本。
[list]
[*] 卸下拖車後，車頭可能被拖車頂著再慢慢動幾十秒才停（不會撞人）。單獨停著的拖車也不會再被車頭推著慢慢移走。
[*] 舊存檔裡的 Semi 不用重生：單機載入後會往下沉一點再停穩。多人伺服器上，這種舊車在有人上車、開動或掛拖車之前，看起來會比地面高約 10 公分，之後就落地，存檔也是正確高度。
[*] 為了讓車停得住，Semi 的重心降低了一點，也拿掉了放開油門時的輕微阻力：全力煞車的距離比以前短一點；放開油門滑行會滑得比較遠（從時速 60 公里放開油門，單車多滑約 20%、拖著拖車約 14%）。加速、極速、變換車道與拖車的折角上限都不變。
[*] 同一個改動的副作用：四顆煞車都拆掉、駕駛座沒人的 Semi，在平地被推動後會一直慢慢滑，不會自己停下（停在坡上本來就會滑下去，原版車也一樣）。
[/list]
[/list]
