[h1]Minidoracat Tesla Collection for B42 42.22.2-0.20.1[/h1]
[i]2026-12-09[/i]

[b]English summary[/b]
[list]
[*] A 0%-condition High Voltage Battery could still pull away on a gamepad trigger; however the car is started, its leftover charge is now cleared and it stalls within about a second.
[*] Roadster Rocket: air refilled while plugged in that is not charged back before you unplug, drive away or run the battery flat now counts as battery wear like normal energy use.
[*] With a Reinforcement Kit installed, Sentry Mode no longer misses a window alarm in the minute battery wear takes 1%.
[*] With VehicleManager damage guard, plugging in, unplugging and phone app actions no longer mark fresh door or window damage as normal; battery wear now updates only the battery, which needs VehicleManager 0.17.3 or later.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]耐久 0% 的高電壓電池用手把扳機還能起步一陣子[/b]：單人用手把扳機起步時，0% 電池裡剩下的電要等最多 1 遊戲分鐘才清掉，這段時間車開得動。現在不管用鍵盤、手把或 VehicleManager 的虛擬鑰匙發動，約 1 秒內就清掉殘電並熄火，之後發不動。
[*] [b]Roadster Rocket 插著充電線補氣，沒充回就拔線時不算電池磨損[/b]：插著線補氣用掉的電暫不算磨損，但如果還沒充回來就拔線、把車開離充電設備，或電池用到沒電，那段電之前永遠不算磨損。現在沒充回的部分照一般用電算磨損，充回來的照舊不算。
[*] [b]裝著車身補強套件開哨兵時，偶爾漏響一次車窗警報[/b]：電池用電磨損剛好扣掉 1% 的那一分鐘，如果另一片車窗被打破，套件會先把它補回，哨兵就不響。現在照常響警報。
[*] [b]裝 VehicleManager 防破壞時，部分被打壞的零件沒有補回[/b]：電池用電磨損、插拔充電線、用手機 App 鎖車或開關功能時，VehicleManager 會把整台車當下的狀態記成正常，剛被打壞、還沒補回的車門、車窗就不補了。
[list]
[*] 插拔線和 App 操作不再通知 VehicleManager。
[*] 用電磨損只更新電池那一格；這部分需要 VehicleManager 0.17.3 以上，舊版的磨損照舊整台重記。
[/list]
[/list]
