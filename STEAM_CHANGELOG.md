[h1]Minidoracat Tesla Collection for B42 42.22.2-0.20.0[/h1]
[i]2026-12-09[/i]

[b]English summary[/b]
[list]
[*] High Voltage Battery condition now limits usable capacity: by default 50% condition keeps 75% capacity and 1% keeps about 50%, so range drops with it. Adjust it with the Battery condition capacity loss sandbox option.
[*] Energy drawn from the High Voltage Battery while driving or parked wears its condition, by default about 1% per 75 km, stopping at 1%. Plugged into a powered charger there is no wear. Set the rate with Battery wear multiplier.
[*] A battery at 0% condition, reachable only through crashes, gunfire or failed removal or installation, cannot start, charge or supply power, and cannot be repaired or installed; replace it.
[*] At 1% or above, right-click Repair in Vehicle Mechanics with Scrap Electronics or Electrical Wire, at Electrical 4 and Mechanics 5; each repair restores less than the last.
[*] Existing saves: batteries already at 0% are raised to 1% once and keep their charge.
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]高電壓電池的耐久越低，能存的電越少[/b]：預設下耐久 75% 剩 87.5% 容量、50% 剩 75%、1% 剩約 50%，續航跟著縮短；沙盒「電池耐久對容量的影響」（0～1，預設 0.5）可調。
[*] [b]用電會慢慢磨損高電壓電池[/b]：開車和停車（哨兵、露營、冰箱、車斗插座）從高電壓電池用掉的電都會磨損耐久。預設每用掉一次全新電池的滿電少 1%，照預設續航約每 75 公里少 1%。
[list]
[*] 把電從有用到 0，會再多算一次滿電的磨損；充回 10% 以上才會再算。
[*] 插著有電的充電設備時，車上用電不算磨損，充電本身也不算。
[*] 用電磨損最低停在 1%；沙盒「電池磨損倍率」（0～10，預設 1，0＝關閉）可調。
[/list]
[*] [b]耐久 0% 的高電壓電池完全不能用[/b]：只有撞擊、槍擊或拆裝失敗會讓電池降到 0%。降到 0% 後不能發動、充電、供電，也不能開哨兵、露營、冰箱或推進器；修不好也裝不回車上，只能換一顆。
[list]
[*] 裝著車身補強套件或防撞桿套件時，撞擊和槍擊的損傷照舊先由套件吸收；用電磨損不經套件。
[/list]
[*] [b]耐久 1% 以上的高電壓電池可以修理[/b]：在維修視窗右鍵高電壓電池選「修理」，不用先拆下來（拆下來也能在物品欄修）。材料是電子零件或電線，需電工 4 級、機工 5 級（每差一級，失敗機率多 30%）。
[list]
[*] 每修一次補得比上次少；修理失敗最低停在 1%，不會修到 0%。
[/list]
[*] [b]既有存檔相容[/b]：舊存檔載入時，已經 0% 的高電壓電池會一次性抬回 1% 並保留殘電，不會一更新就動彈不得。
[*] 儀表、手機 App 首頁、維修視窗的零件資訊與容量行、電池物品說明，都會顯示損壞狀態與有效容量。
[/list]
