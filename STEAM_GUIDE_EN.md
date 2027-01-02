<!-- 指南網址：https://steamcommunity.com/sharedfiles/filedetails/?id=3829449879 -->
<!-- Steam guide source (English). The full description lives in this guide; the Workshop page only has a summary. Format and sync: pz-family-docs/release.md "完整說明：Steam 指南" -->
<!-- 標題：📖 Minidoracat Tesla Collection Mod Guide: Cars, Charging, Keys and the App -->
<!-- 摘要：A picture guide to Minidoracat Tesla Collection: the Model Y and Model 3 Performance, the Model Y L (six seats), the Model S and Model X Plaid (falcon wing doors and six seats), the first-generation Roadster 2.5 Sport (soft top), the Roadster Rocket (one seat, a rear wing and thrusters: kickflip, backflip, boost and flight), the Cybertruck Cyberbeast (cargo bed, Powershare home backup and the bed outlets), the Cybercab (a two-seat robotaxi: doors that swing up, no steering wheel, the charge port at the back), the Tesla Semi (an electric semi truck: a centre driver's seat, 1,200 kW Supercharging and three trailers to hitch), the battery and towing, the Wall Connector, the Mobile Connector and the V4 Superchargers at gas stations, the Tesla-style dashboard, key cards and phone keys, the Tesla app and Summon, Sentry and Camp Mode, Bioweapon Defense Mode and Chill, drive unit parts, upgrades (the Car Fridge, protection kits and racks), and how it works with Vehicle Manager, the MiniMap, AutoDrive and Project Viewpoint, plus the sandbox options. -->
<!-- Screenshots: docs/screenshots/steam/en/, shot by guide-shots-sp in the family repo's e2e/MinidoracatTeslaFor42 (at 1920×1080 crop 04 to (656,477,1264,1080) and 14 to (450,210,1450,1080); use guide-mods-sp gm-map-3 (1078,463,1916,1050) for 21, gm-sum-3 (370,42,1560,992) for 22, and gc-outlet (80,48,1510,1000) for 26; 05, 29 and 49 now use controls-sp: wheel-summary, wheel-hepa and wheel-rocket (--define rocket=1 for 49). Crop 05 to (520,271,1400,1080) to include the dashboard. Crop 29 and 49 to WHEEL with 20 px padding and double 29. Save all three with guide-shots-sp/make_jpg.py save(). Chill only: --define part=feat; Cybertruck shots: guide-ct-sp; Model S / X: guide-sx-sp; Model Y L shots (33, 34): guide-yl-sp; Roadster shots (35, 36): guide-rd-sp (one CH run, same pictures as zh; 35 is four cars facing S at zoom 1.0 cropped (210,622,1710,967), 36 is one Radiant Red car with the soft top closed and stowed at zoom 0.5, each cropped (284,320,854,880), side by side with a 16 px gap); Cybercab shots (37, 38, 39): guide-cc-sp (one CH run, same pictures as zh; 37 is gcc-line-075, the left car facing S and the right one facing N at zoom 0.75 cropped (330,340,1590,710); 38 is one car facing S at zoom 0.5, gcc-doors-open-050 (both doors open by the app's Doors button) beside gcc-doors-trunk-050 (doors shut, trunk lid open), each cropped (220,260,935,820), side by side with a 16 px gap; 39 is gcc-charge-050, the car facing W with its tail plugged into a V4 Supercharger at zoom 0.5 cropped (150,320,1110,800)); Cybercab with two riders (40): seated2-mp with --clients 3 --define cam=1 (multiplayer, two accounts in one car, both doors open, a third client as the camera so no name or seat number is drawn), JPG made by the make_jpg.py in its folder (cam-seated2-open-SW beside cam-seated2-open-SE, each a 715x560 box around the car's screen position, 16 px gap, same picture as zh); Summon shots: phone-summon-sp; FSD: fsd-shot-sp (crop 01b from 1920×1080 at (240,40,1580,1080); 01c is 01b cropped (350,490,1090,1040), not used in the guide, referenced by the Workshop description: re-crop it when 01b is reshot and update the image URL in the description, see release.md); With other mods: guide-mods-sp; Project Viewpoint (31): vp-detail-sp run with --no-debug --define cars=Model3,ModelY,ModelS,ModelX,Cybertruck --define fast=1 (needs ZombieBuddy and Viewpoint), vd-first-ModelS-driver cropped (25,40,1605,1080), same picture as zh (the EN JPEG carries the comment Minidoracat Tesla guide (en): Steam refuses byte-identical zh and en files); V4 Supercharger (32): supercharger-sp's sc-EN-card / sc-CH-card, cropped (480,120,1480,990); Semi shots (41, 42, 43): guide-semi-sp, JPGs made by the make_jpg.py in its folder (41 is gsm-truck-side-125 from the CH run, the Semi with its trailer beside a Model Y for scale, zoom 1.25 cropped (400,0,1540,800), same picture as zh; 42 is gsm-hitch-075, the hitch radial opened with V from beside the fifth wheel, zoom 0.75 cropped (280,70,1350,790), one CH and one EN run; 43 needs its own run with --define only=charge, because charging after the whole run is already past the 1,200 kW stretch: gsm-charge-075, the tractor alone plugged into a V4 Supercharger, zoom 0.75 cropped (140,100,1230,970), one CH and one EN run); Upgrade shots (44, 45, 46): guide-upg-sp, one CH run and one EN run (EN with --define parts=a,c), hover.py running for both, JPGs made by the make_jpg.py in its folder (44 is gu-CH/EN-mech-armor, a Model Y with the Bull Bar Kit and the Car Fridge fitted, the mechanics window scrolled to the bottom with Protection selected, the window alone cropped (550,230,1370,850), one CH and one EN run; 45 is gu-CH-line3-075 from the CH run, a Model 3, Model X and Cybertruck facing S with the Bull Bar Kit, zoom 0.75 cropped (150,290,1770,700), same picture as zh; 46 is gu-CH/EN-fridge-100, standing at the back with the liftgate open, the loot pane on the fridge and the outside right-click menu's Car Fridge submenu open (Cool ticked); the passenger doors must be locked for Enable Sentry Mode to be white; zoom 1.0 cropped (586,0,1610,854), one CH and one EN run; to reshoot 46 alone, run both with --define parts=c and give make_jpg.py --only 46-upg-fridge); Roadster Rocket and thruster shots (47-52): r2ui-sp, its driver r2ui_drv.py run once for CH and once for EN (--lang CH / EN --font 1 --no-debug --define lang=ch / en --define parts=guide,radial,fly), JPGs made by the make_jpg.py in its folder (--run <collect> --lang ch / en, one CH and one EN run): 47 is g47-car-050, the car 4 tiles north of guide-shots-sp's yard wall connector facing E at zoom 0.5, the player screen-right, cropped (170,330,900,880); 48 is g48-wing-050 in the same spot, plugged in, both doors opened by the app, the wing up by itself, the same crop; 51 is g51-deny, a near-empty tank greying Kickflip with the reason, cropped (640,300,1280,780); 50 is g50-fly, flying over that street with both doors shut at zoom 0.75 cropped (560,330,1360,1080), altitude, air and remaining seconds on the dashboard; 52 is g52-flip-c, last in the guide part after unplugging (the kickflip slides the car out of the cable's reach): the empty car's kickflip from the app, shot about 1.7 s in with the car upside down and the app open, cropped (1080,128,1900,950); rack shots (53, 54): guide-upg-sp too (--define parts=d,e, one CH and one EN run, parts=e is enough for EN; no hover.py; make_jpg.py --only 53-racks 54-basket): 53 is the CH run's gu-CH-racks-mix-100, the Model X facing N, the Cybercab, Semi, Roadster and Roadster Rocket facing S, zoom 1.0 cropped (270,60,1740,870), same picture as zh; 54 is gu-CH/EN-basket-075, a Model Y with the Bull Bar Kit, its Roof Basket filled to 40, the player at the driver's door, zoom 0.75 cropped (660,0,1610,700), one CH and one EN run); 55, the three trailers side by side, is semi-look-sp's line-up cropped (150,0,1110,560), same picture as zh -->
=== 🚀 Quick start
[b]中文版：[/b] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3829449828]Minidoracat Tesla Collection 完整說明[/url]

Mod page (Steam Workshop):
https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237
[olist]
[*] [b]Find a car[/b]: in parking lots or upscale neighbourhoods; the table below shows where each one turns up.
[*] [b]Get the key[/b]: a Tesla's car key turns into that car's Key Card when you pick it up.
[*] [b]Start it[/b]: sit in the driver's seat and click the power button at the top left of the dashboard (or start it the vanilla way).
[*] [b]Charge it[/b]: with Electrical 3, make a Tesla Wall Connector (Gen 3) and mount it on a powered wall, or set a Tesla Mobile Connector (Gen 3) on the floor; right-click it to plug in the charge cable. The Tesla V4 Superchargers next to gas stations fast-charge as soon as you plug in.
[*] [b]Phone key[/b]: sit in the car with the key card, right-click a Smartphone and choose Tesla → Set Up as Phone Key; then right-click the phone key and choose Tesla → Open Tesla App. You can also bind Open Tesla App under Options → Mods → Minidoracat Tesla Collection (unbound by default). Carry a phone key to use it. Pressing it again keeps your current car and page.
[/olist]
[b]Where each car turns up (the Model Y's chance = 1)[/b]
[table]
[tr][th]Car[/th][th]Parking lots[/th][th]Upscale neighbourhoods[/th][/tr]
[tr][td]Model Y, Model Y L[/td][td]1[/td][td]1[/td][/tr]
[tr][td]Model 3[/td][td]1[/td][td]None[/td][/tr]
[tr][td]Cybercab[/td][td]1/3[/td][td]None[/td][/tr]
[tr][td]Model S, Model X, Roadster, Cybertruck[/td][td]1/150[/td][td]1/2[/td][/tr]
[tr][td]Roadster Rocket[/td][td]1/300[/td][td]1/4[/td][/tr]
[tr][td]Semi and its three trailers[/td][td]Long parking lots only[/td][td]None[/td][/tr]
[/table]
[list]
[*] [b]Optional mods[/b]:
[list]
[*] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3813972279]Minidoracat Vehicle Manager[/url]: vehicle claims; on a claimed Tesla the keys, the app and Sentry follow its permissions
[*] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3792675881]Minidoracat MiniMap - AutoDrive[/url]: self-driving, and Summon in the app; it needs MiniMap and Minidoracat UI Library too, and by default an Autopilot Module fitted in the car
[*] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3763913359]Minidoracat MiniMap[/url]: your Teslas on the minimap, navigate to your car
[*] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3789836701]Minidoracat UI Library[/url]: needed by the three mods above, not by the Teslas themselves
[*] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3809306528]Project Viewpoint[/url]: a 3D view; sitting in a Tesla shows the cabin details
[/list]
[*] [b]Singleplayer and multiplayer[/b]: both work; in multiplayer the server must enable this mod, and the server makes every decision.
[/list]
=== 🧰 The cars: Model Y and Model 3 Performance
{{img:01-cars-en.jpg}}
[list]
[*] [b]Performance[/b]: both are the Performance version; acceleration and top speed match the fastest vanilla sports car, grip and braking too; a full stop from 100 km/h takes about 27 tiles.
[*] [b]Paints[/b]: 8 per car, one picked at random.
[*] [b]Sound[/b]: much quieter than a vanilla car, so zombies only hear it from much closer.
[*] [b]Brakes[/b]: regenerative braking halves brake wear compared with a normal car.
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Model Y Performance[/td][td]Stealth Grey, Pearl White, Diamond Black, Quicksilver, Ultra Red, Glacier Blue, Marine Blue, Frost Blue[/td][td]12[/td][td]85[/td][/tr]
[tr][td]Model 3 Performance[/td][td]Stealth Grey, Pearl White, Diamond Black, Quicksilver, Ultra Red, Deep Blue, Marine Blue, Frost Blue[/td][td]7[/td][td]45[/td][/tr]
[/table]
[h3]Parts and the front trunk[/h3]
[list]
[*] [b]Part names in the mechanics window[/b]: High Voltage Battery, Drive Unit, Low Voltage Battery, Hood, Front Trunk, Rear Trunk.
[*] [b]Body parts[/b]: doors, the hood, liftgate, seats and windows take vanilla parts, and Standard, Heavy-Duty and Sports ones all fit.
[*] [b]Front Trunk[/b]: open the hood first to reach what is inside. With the hood open, press E at the front of the car to close it.
[*] [b]Extra storage[/b]: with the Bull Bar Kit fitted, the Roof Basket holds 40 (see Upgrades).
[/list]
[h3]The High Voltage Battery[/h3]
[list]
[*] [b]Taking it out[/b]: no need to drain it first; the charge stays in the battery, and it fits only the same model.
[*] [b]Capacity on a removed battery[/b]: that is its charge in kWh, not wear.
[*] [b]Condition sets the capacity[/b]: lower condition holds less (by default 50% condition keeps 75% capacity and 1% keeps about 50%).
[*] [b]Wear[/b]: the energy you use slowly wears condition down (by default 1% per full factory charge used, plus one extra full charge on hitting 0, stopping at 1%).
[*] [b]Condition 0%[/b]: crashes, gunfire or a failed removal/installation can drop it to 0%. It cannot start, charge or supply power, cannot be installed or repaired, and can only be dismantled.
[*] [b]Repair (condition 1% or more)[/b]: right-click Repair in Vehicle Mechanics, or in the inventory after removing it. It takes Scrap Electronics or Electrical Wire, at Electrical 4 and Mechanics 5 (each level short adds 30% failure chance). Each repair restores less than the last, and a failed one never drops 1% to 0%.
[*] [b]Live figures[/b]: see Part Info in Vehicle Mechanics.
[/list]
[h3]Crafting and dismantling a High Voltage Battery[/h3]
[list]
[*] [b]Learning it[/b]: Electrical 7 and Mechanics 7 teach the recipes for all ten batteries automatically.
[*] [b]Tools[/b]: a screwdriver, pliers and a wrench. You need a work surface, and the materials can lie on the floor.
[*] [b]Materials[/b]: see the table below; the Car Batteries can be charged or not.
[*] [b]Chance to fail[/b]: 25% at 7 in both skills, 5% less for each level above that across the two; a failure makes a 0% battery and the materials are used up.
[*] [b]Condition of a new one[/b]: 70% at 7 in both, 5% more per level, 100% at 10 in both. A new battery is empty.
[*] [b]Dismantling a 0% battery[/b]: Electrical 4 with a screwdriver and a wrench gives back half of each material, rounded down (no Screws, and the Car Batteries come back empty).
[/list]
[table]
[tr][th]Battery[/th][th]Car Battery[/th][th]Scrap Electronics[/th][th]Electrical Wire[/th][th]Copper Scrap[/th][th]Steel Sheet[/th][th]Screws[/th][/tr]
[tr][td]Cybercab, Roadster[/td][td]3[/td][td]12[/td][td]8[/td][td]2[/td][td]2[/td][td]8[/td][/tr]
[tr][td]Model Y, Model 3, Model Y L[/td][td]4[/td][td]18[/td][td]12[/td][td]3[/td][td]2[/td][td]10[/td][/tr]
[tr][td]Model S, Model X[/td][td]5[/td][td]24[/td][td]16[/td][td]4[/td][td]3[/td][td]12[/td][/tr]
[tr][td]Cybertruck, Roadster Rocket[/td][td]6[/td][td]30[/td][td]20[/td][td]5[/td][td]3[/td][td]14[/td][/tr]
[tr][td]Semi[/td][td]10[/td][td]50[/td][td]35[/td][td]10[/td][td]4[/td][td]20[/td][/tr]
[/table]
=== 🧰 Model S and Model X (Plaid)
{{img:27-sx-en.jpg}}
[list]
[*] [b]Performance[/b]: they pull harder than the Cybertruck, and the Model S has the quickest launch of them all after the Roadster Rocket; the heavier Model X launches a little slower than the Model S. Top speed, grip and braking match the other Teslas. The mechanics window shows 1,020 hp.
[*] [b]Paints[/b]: 8 per car, one picked at random.
[*] [b]Seats[/b]: 4 in the Model S (one per door), 6 in the Model X.
[*] [b]Extra storage[/b]: with the Bull Bar Kit fitted, the Model S has a Roof Basket that holds 40. The Model X takes a Hitch Rack that holds 40; while it is fitted, no trailer goes on the rear hitch (see Upgrades).
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Model S Plaid[/td][td]Stealth Grey, Lunar Silver, Pearl White, Ultra Red, Diamond Black, Frost Blue, Solid Black, Deep Blue[/td][td]6[/td][td]45[/td][/tr]
[tr][td]Model X Plaid[/td][td]Stealth Grey, Lunar Silver, Pearl White, Ultra Red, Diamond Black, Frost Blue, Solid Black, Deep Blue[/td][td]17[/td][td]85[/td][/tr]
[/table]
[h3]Model X falcon wing doors and six seats[/h3]
{{img:falcon-doors.gif}}
[i]The rear doors swing up; the second and third rows get in and out here.[/i]
[list]
[*] [b]Opening them[/b]: click the rear half of the car on the dashboard to open or close that side's falcon wing door; Falcon Wing Doors on the app's Controls page opens or closes both at once.
[*] [b]Height[/b]: fully open they still fit in a one-storey garage.
[*] [b]Close them before you leave[/b]: anyone can get in while they are open. Locking the car locks them too.
[*] [b]Six seats[/b]: 2 each in the front, second and third rows; you can still get into the third row when the second is full.
[*] [b]Interact key[/b]: at a falcon wing door the interact key (keyboard or controller) takes the second row first, the third once the second row is taken; to pick a seat, use the seat panel.
[/list]
=== 🧰 Model Y L
{{img:33-modelyl-en.jpg}}
[list]
[*] [b]One version only[/b]: a long-range, all-wheel-drive six-seater; there is no Performance.
[*] [b]Performance[/b]: a little heavier than the Model Y and with less thrust, it launches slower than the Model Y; top speed, grip and braking match the other Teslas. The mechanics window shows 502 hp.
[*] [b]Paints[/b]: 7, one picked at random; Cosmic Silver is exclusive to the Model Y L.
[*] [b]Extra storage[/b]: with the Bull Bar Kit fitted, the Roof Basket holds 40 (see Upgrades).
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Model Y L[/td][td]Stealth Grey, Pearl White, Diamond Black, Ultra Red, Cosmic Silver, Glacier Blue, Marine Blue[/td][td]12[/td][td]85[/td][/tr]
[/table]
[h3]Model Y L six seats[/h3]
{{img:34-modelyl-seats-en.jpg}}
[list]
[*] [b]Getting into the third row[/b]: through the rear doors, even when the second row is full.
[*] [b]Interact key[/b]: at a rear door the interact key (keyboard or controller) takes a free second-row seat first, the third row once the second row is taken; to pick a seat, use the seat panel, where you can click a third-row seat directly.
[/list]
=== 🧰 Roadster (2.5 Sport)
{{img:35-roadster-en.jpg}}
[list]
[*] [b]Performance[/b]: about 8 seconds to 100 km/h, a little behind the Model Y and ahead of the Model Y L; the least thrust of any Tesla here, and the lightest car too. The mechanics window shows 400 hp.
[*] [b]Charges at 16.8 kW at most[/b]: all three chargers work, but it takes no more than 16.8 kW from any of them, Superchargers included.
[*] [b]Paints[/b]: 17, one picked at random.
[*] [b]Seats[/b]: 2, no rear seats.
[*] [b]Extra storage[/b]: it takes a Luggage Rack on the rear deck that holds 20 (see Upgrades).
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Roadster 2.5 Sport[/td][td]Very Orange, Electric Blue, Arctic White, Thunder Gray, Jet Black, Lightning Green, Sterling Silver, Radiant Red, Glacier Blue, Twilight Blue, Brilliant Yellow, Obsidian Black, Fusion Red, Racing Green, Galactic Gray, Magma Orange, Cosmic Black[/td][td]2[/td][td]30[/td][/tr]
[/table]
[h3]The soft top: a convertible switch[/h3]
{{img:roadster-softtop.gif}}
[i]The soft top folds away behind the seats and you have a convertible.[/i]
[list]
[*] [b]Open or close[/b]: click the roof on the dashboard's car picture, or press Soft Top on the app's Controls page; it does not move while the car is driving.
[*] [b]Driving with the top down[/b]: a stowed soft top does not raise the dashboard's Close before driving reminder, and Sentry Mode works too.
[*] [b]Locking[/b]: closed, it locks with the car; stowed, locking the car and the walk-away lock still lock both doors, the hood and the trunk lid, and the soft top stays stowed.
[*] [b]Repairs[/b]: when damaged it can be repaired in the mechanics window, and taken off or fitted there too (the part it uses is a Trunk Lid).
[/list]
=== 🧰 Cybercab
{{img:37-cybercab-en.jpg}}
[list]
[*] [b]Performance[/b]: about 9 seconds to 100 km/h, slower than the Model Y (about 7) and on par with a vanilla sedan (about 10); top speed matches the other Teslas. The mechanics window shows 380 hp.
[*] [b]No steering wheel, still drivable[/b]: drive it from the left seat with the keyboard or a controller.
[*] [b]Self-driving is an add-on[/b]: like every other Tesla here, self-driving and Summon need AutoDrive, MiniMap and Minidoracat UI Library, and by default an Autopilot Module fitted in the car.
[*] [b]Extra storage[/b]: it takes a Roof Rack that holds 40 (see Upgrades).
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Cybercab[/td][td]Gold[/td][td]None[/td][td]45[/td][/tr]
[/table]
[h3]Up-swinging doors and no front trunk[/h3]
{{img:cybercab-doors.gif}}
[i]Both doors swing up and forward.[/i]
[list]
[*] [b]The app's Doors button[/b]: on the Controls page; it opens or closes both doors at once and does nothing while driving. Opening unlocks the car and turns Sentry Mode off.
[*] [b]Close and lock before you leave[/b]: anyone can get in while the doors are open, and closing them does not lock the car; use the app's lock button.
[*] [b]Height[/b]: fully open, the car still fits in a one-storey garage.
[*] [b]No front trunk[/b]: clicking the hood on the dashboard does nothing, and the app has no frunk either.
[*] [b]Repairs[/b]: press E at the front and the hood and the mechanics window open as on any car, so the drive unit is repaired as usual.
[/list]
[h3]Cybercab two seats[/h3]
{{img:40-cybercab-seats-en.jpg}}
[list]
[*] [b]Two riders[/b]: in multiplayer one player sits on each side and the one on the left drives.
[/list]
=== 🧰 Semi and its trailers
{{img:41-semi-en.jpg}}
[list]
[*] [b]Performance[/b]: it drives like a truck. About 18.5 seconds to 100 km/h on its own and about 25 with an empty trailer, topping out around 105 km/h. Multiplayer servers also cap it with SpeedLimit, see Battery and range.
[*] [b]Where they spawn[/b]: the Semi and its three trailers each park on clear ground in long parking lots, never hitched together.
[list]
[*] The 53 ft trailer has twice the Semi's chance, set by the sandbox option Semi and trailer spawn chance.
[*] The 28 ft trailer and the 40 ft container are each rolled on their own, set by Other Semi trailers spawn chance.
[*] When you add the mod mid-save, or update from an older version, parking lots you already explored get them too, once.
[/list]
[*] [b]Seats[/b]: 2: the driver's seat sits in the middle, with a folding seat behind it on the right.
[*] [b]Repairs[/b]: as on the vanilla pickup, fitting and removing doors, the hood, seats and windows needs the Laines Commercial Auto Manual read.
[*] [b]No trunk[/b]: no front trunk, rear trunk or glove box; the phone and Mobile Connector a new one may come with sit on the driver's seat and the folding seat.
[*] [b]Extra storage[/b]: it takes a Roof Rack that holds 60 (see Upgrades).
[*] [b]Charging[/b]: look for a Supercharger. The Wall Connector and Mobile Connector charge it too, but its battery is more than 10 times the Model Y's, so it takes a very long time.
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Storage[/th][/tr]
[tr][td]Tesla Semi[/td][td]White[/td][td]No trunk[/td][/tr]
[tr][td]53 ft Box Trailer[/td][td]White[/td][td]Trailer 1000[/td][/tr]
[tr][td]40 ft Container Trailer[/td][td]Red-brown[/td][td]Trailer 700[/td][/tr]
[tr][td]28 ft Box Trailer[/td][td]White[/td][td]Trailer 500[/td][/tr]
[/table]
{{img:55-semi-trailers-en.jpg}}
[i]Left to right: 53 ft, 40 ft container, 28 ft.[/i]
[h3]Hitching and unhitching the trailer[/h3]
{{img:42-semi-hitch-en.jpg}}
[list]
[*] [b]Semi only[/b]: all three trailers only hitch to a Semi, one at a time. The Semi cannot tow vanilla trailers or other vehicles, and no other vehicle can tow it.
[*] [b]From outside[/b]: back the Semi up to the trailer with the fifth wheel lined up under the trailer's front, stand beside the fifth wheel behind the cab and press V, then pick Attach … to … in the radial; your character walks over and hitches it.
[*] [b]From the driver's seat[/b]: when the truck is at a standstill, the driver's V radial menu has hitch and unhitch too; they do not show while moving.
[*] [b]Unhitching[/b]: from beside the fifth wheel or the driver's seat, pick Detach … in the radial.
[*] [b]Servers that turn towing off[/b]: when a multiplayer server turns on DisableTrailerTowing, neither shows, as with vanilla trailers.
[*] [b]Trailer storage[/b]: the 53 ft trailer's 1000 is ten times a vanilla trailer and the most the game allows a vehicle container. A character with the Organized trait fits 1300 in the 53 ft, 909 in the 40 ft container and 650 in the 28 ft. None of them is refrigerated, so food spoils as usual.
[*] [b]Turning[/b]: the shorter the trailer, the easier it is to turn and to back up, and the 28 ft is the nimblest. Keep full lock on and any of them folds to about 76° and stops there. Straighten up and drive forward to get going again.
[*] [b]Just hitched and it will not move[/b]: this happens now and then in multiplayer; it recovers by itself within a game minute. The same goes for any Tesla towing a trailer.
[/list]
[h3]Rear doors and cargo lock[/h3]
[list]
[*] [b]The doors work by themselves[/b]: open the cargo box and both rear doors fold all the way round to the sides; they close once the last person looking inside leaves. All three trailers do it. The doors are only for show and do not change how you take things.
[*] [b]Locking (multiplayer only)[/b]: at the back of the trailer, right-click it or press V for the vehicle radial, and pick Lock Cargo Box; Unlock Cargo Box undoes it. Trailers start out unlocked.
[*] [b]Locking it the first time[/b]: hitch the trailer to a Semi and carry that Semi's key. Once unhitched, the trailer still goes by the same key.
[*] [b]What counts as a key[/b]: the car key, the Key Card or a paired phone, in a bag you carry too.
[*] [b]While it is locked[/b]: with the key on you, take and store things as usual, no need to unlock it. Anyone without one does not see the cargo box, so teammates need a key too. Your last key will not go in, so you cannot lock it inside.
[*] [b]Lost the key[/b]: ask an admin to unlock it. Without a key, admins can unlock it but not lock it.
[*] [b]Trailer claimed in Vehicle Manager[/b]: the Trunk permission decides, and this lock cannot be added. If it was locked before the claim you need both, until someone unlocks it once.
[*] [b]Who it stops[/b]: like the vanilla car lock, it does not stop cheaters. With the vanilla sandbox option Easy Use on, there is no lock.
[/list]
=== 🧰 Roadster Rocket
{{img:47-roadster2-en.jpg}}
[list]
[*] [b]Performance[/b]: about 2.6 seconds to 100 km/h, the quickest launch of any Tesla here; top speed, grip and braking match the other Teslas. The mechanics window shows 1,340 hp.
[*] [b]It flips and flies[/b]: see the next chapter, Thrusters.
[*] [b]The wing rises for charging[/b]: the charge port sits behind the wing, so plugging in raises the wing by itself and unplugging lowers it again (if the wing was already up before you plugged in, it stays up).
[*] [b]One seat[/b]: only the driver's seat. The right door still opens: standing at it and pressing Interact only opens or closes the door, nobody gets in; locking the car locks both doors.
[*] [b]Storage[/b]: an 18 trunk behind the seat and a glove box; no front trunk. It also takes a Roof Box that holds 20 (see Upgrades).
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front trunk[/th][th]Rear trunk[/th][/tr]
[tr][td]Roadster Rocket[/td][td]Ano White[/td][td]None[/td][td]18[/td][/tr]
[/table]
[h3]Doors, trunk lid and rear wing[/h3]
{{img:48-roadster2-wing-en.jpg}}
[list]
[*] [b]Doors[/b]: Doors on the app's Controls page opens or closes both at once.
[*] [b]Trunk lid[/b]: the rear window behind the seat is the trunk lid.
[*] [b]Rear wing[/b]: with the car stopped, click the tail of the car picture on the dashboard (driver only) or tap Wing on the app's Controls page; it cannot be switched while moving. While the charge cable is plugged in, the app's Wing button is dimmed: unplug first.
[*] [b]Locking[/b]: locking the car locks both doors and the trunk lid, not the wing.
[/list]
=== 🧰 Thrusters (Roadster Rocket)
{{img:rocket-kickflip.gif}}
[i]Kickflip: leap up on the spot, roll over once and land on the thrusters.[/i]
{{img:49-thrust-radial-en.jpg}}
[list]
[*] [b]How to use them[/b]: sit in the driver's seat with the car started, press V, pick Thrusters, then a move; the Thrusters slice shows how much air the tank has left ("Air N%").
[*] [b]Keys[/b]: the four moves have no key by default; bind them under Thrusters on the Mods tab of the game's Options (the flight one is called Fly / land). Fly higher and Fly lower, which set the height while flying, default to Space and C.
[*] [b]Air[/b]: every move uses air from the tank, see the table below; by default a full tank flies for 8 seconds.
[*] [b]Refilling[/b]: the tank refills slowly by itself, empty to full in 30 game minutes by default, using 40 kWh of the High Voltage Battery (both can be changed in the sandbox). Refilling only uses the charge above 5%, even while plugged in; set its energy use to 0 in the sandbox and there is no such limit.
[*] [b]Loud[/b]: the jets carry as far as the horn and draw zombies; a flight sounds again every game minute.
[/list]
[table]
[tr][th]Move[/th][th]What it does[/th][th]Air[/th][th]Speed limit[/th][/tr]
[tr][td]Kickflip[/td][td]Leaps about 8 m up, rolls over once sideways and lands[/td][td]A full tank[/td][td]40 km/h[/td][/tr]
[tr][td]Backflip[/td][td]Leaps about 8 m up, flips over once backwards and lands[/td][td]A full tank[/td][td]15 km/h[/td][/tr]
[tr][td]Boost[/td][td]One hard push forward, to about 97 km/h in about 0.6 seconds[/td][td]A third[/td][td]60 km/h[/td][/tr]
[tr][td]Fly[/td][td]Hovers off the ground; the drive keys fly it[/td][td]An eighth a second by default[/td][td]None[/td][/tr]
[/table]
[h3]Flying[/h3]
{{img:50-thrust-fly-en.jpg}}
[list]
[*] [b]Taking off[/b]: pick Fly in the radial and the car rises to hover about 3 m off the ground; it cannot take off with a roof right above it.
[*] [b]Controls[/b]: the drive keys move it ahead, back and around, up to about 15 m a second; Space flies higher and C lower, between about 2.3 and 4.4 m off the ground. On a controller: RT / LT ahead and back, the left stick steers, the right stick sets the height.
[*] [b]Seconds left[/b]: watch the countdown on the dashboard; it turns to the warning colour in the last 3 seconds.
[*] [b]Landing[/b]: pick Land in the radial, press the Fly / land key, or press the get-out key (A on a controller); opening the mechanics window from inside the car counts as the get-out key too. It lands by itself when the air runs out.
[*] [b]It glides before coming down[/b]: with a fence, hedge or anything else under the car, it glides on the way it was flying and then lands.
[*] [b]Motor[/b]: it switches off once off the ground, starts again by itself as the car comes down, and takes about 1.5 seconds after touchdown to get going. Fences, hedges, trees and lamp posts do not slow the car as it flies over.
[*] [b]Zombies[/b]: while flying (about 2.3 m or more off the ground; C takes it no lower), zombies can neither hit nor bang on the car; in the last part of taking off and landing it still knocks down standing zombies and the windows take damage as usual. Zombies still follow the car and gather under it, so look before you land.
[*] [b]Stuck up high[/b]: if it comes to rest off the ground, such as on another car, a fence or an eave, you can pick Fly again and land somewhere open. If you press the get-out key there and the way out is blocked, the car lifts itself, moves about 3 metres to the side and lands (it uses a third of a tank if it has air, and still does it with none); press get out again once it is down.
[/list]
[h3]Checks before take-off and refusal messages[/h3]
{{img:51-thrust-deny-en.jpg}}
A move that can't be used is greyed out in the radial with the reason underneath; a key press, or a move refused after you pick it, shows the reason over your character's head.
[table]
[tr][th]Message[/th][th]Why, and what to do[/th][/tr]
[tr][td]Thrusters are turned off in this world's settings[/td][td]The sandbox option Roadster thrusters is off.[/td][/tr]
[tr][td]Start the car first[/td][td]The motor must be running (landing aside).[/td][/tr]
[tr][td]Only the driver can do this[/td][td]Sit in the driver's seat; with Vehicle Manager and a claimed car you need the Drive permission.[/td][/tr]
[tr][td]The car is towing or being towed[/td][td]Unhitch the trailer or the tow first.[/td][/tr]
[tr][td]The high voltage battery is missing[/td][td]Put the battery back.[/td][/tr]
[tr][td]Unplug the charge cable first[/td][td]Not while the charge cable is plugged in.[/td][/tr]
[tr][td]The thrusters are already working[/td][td]The last move hasn't finished, or AutoDrive is driving the car.[/td][/tr]
[tr][td]Not enough air in the thruster tank[/td][td]It says how many minutes until full; wait for the refill.[/td][/tr]
[tr][td]All four wheels must be on the ground[/td][td]The car hasn't settled yet, or it rests on something off the ground (only Fly works there).[/td][/tr]
[tr][td]Not while reversing[/td][td]Stop or drive forward.[/td][/tr]
[tr][td]Too fast for this: slow down first[/td][td]Above the speed limit in the table above.[/td][/tr]
[tr][td]Not enough room: something is in the way or overhead[/td][td]A parked car first rolls ahead a little before the jets fire, so the way ahead must be clear; trees, fences, walls or a floor overhead all block it. Move somewhere open.[/td][/tr]
[tr][td]The thrusters could not move the car: drive somewhere flat and open, then try again[/td][td]It gives up when the car hasn't moved within about 3 seconds of take-off.[/td][/tr]
[tr][td]The car is still syncing: try again in a moment[/td][td]In multiplayer, right after getting in or a change of driver; wait a moment.[/td][/tr]
[tr][td]Can't get out while the car is in the air[/td][td]No getting out during a stunt or a landing; while flying, the get-out key lands it.[/td][/tr]
[/table]
[h3]Automatic soft landing[/h3]
[list]
[*] [b]When it steps in[/b]: when a Roadster Rocket you are driving falls from high up (more than 1.5 m off the ground and dropping fast), or tips too far in the air, the thrusters take over and put it down on all four wheels.
[*] [b]It needs a third of a tank[/b]: with less than a third of a tank it does not step in; a landing you ask for is never refused for air, it uses what is left.
[/list]
[h3]Stunts from the phone app[/h3]
{{img:52-app-stunt-en.jpg}}
[list]
[*] [b]Empty car stunt[/b]: the app's Controls page has Kickflip and Backflip to have the empty car do one on the spot; you must be out of the car and within 30 tiles, nobody may be in it, the way ahead of it must be clear, and it must not be too close to a safehouse you can't enter. While the car is still rolling, the same speed limits as from the driver's seat apply (40 km/h for Kickflip, 15 km/h for Backflip).
[*] [b]Motor[/b]: the car starts itself for the stunt and switches off afterwards.
[*] [b]Permissions[/b]: with Vehicle Manager and a claimed car you need the Location and Drive permissions; Boost and Fly only work from the driver's seat.
[/list]
=== 🧰 Cybertruck (Cyberbeast)
{{img:23-cybertruck-en.jpg}}
[list]
[*] [b]Performance[/b]: it pulls harder than the Model Y and Model 3; top speed, grip and braking match those two. The mechanics window shows 845 hp.
[*] [b]Off road[/b]: on grass, dirt and other off-road ground it has more thrust and wears its tyres and suspension less, like the vanilla off-road vehicles.
[*] [b]Seats[/b]: 4, one per door.
[*] [b]Takes Heavy-Duty parts[/b]: tires, brakes, suspension, the Low Voltage Battery, the glove box and the cargo bed, like the vanilla pickup.
[*] [b]Read the book first[/b]: fitting and removing doors, the hood, tailgate, tonneau cover, seats and windows needs the Laines Commercial Auto Manual read.
[*] [b]Paints[/b]: half spawn in stainless, the other half evenly in 11 wraps.
[/list]
[table]
[tr][th]Car[/th][th]Paints[/th][th]Front Trunk[/th][th]Cargo Bed[/th][/tr]
[tr][td]Cybertruck Cyberbeast[/td][td]Stainless, Satin Stealth Black, Satin Ceramic White, Satin Rose Gold, Satin Tactical Green, Satin Dark Grey, Satin Forest Green, Satin Abyss Blue, Copper Tinted Clear, Satin Crimson Red, Satin Iridescent Purple, Slip Grey[/td][td]14[/td][td]130[/td][/tr]
[/table]
[h3]Cargo bed, tailgate and tonneau cover[/h3]
{{img:tonneau.gif}}
[i]The tonneau cover is a powered roll-up cover; it rolls away to open the bed.[/i]
[list]
[*] [b]Capacity[/b]: Cargo Bed 130 (the vanilla pickup has 110), Front Trunk 14, glove box 10. A Roof Rack (or Bed Rack) holding 60 more can go over the cabin or the bed (see Upgrades).
[*] [b]Tonneau Cover[/b]: click the bed on the dashboard's car picture, or Tonneau Cover on the app's Controls page.
[*] [b]Tailgate[/b]: use the interact key at the rear, click the rear of the car on the dashboard, or the tailgate icon on the app's home page.
[*] [b]Reaching the bed[/b]: from the rear the tailgate or the tonneau must be open, from the sides the tonneau; not from inside the truck. A removed tailgate or tonneau counts as open.
[*] [b]Locking[/b]: locking the truck locks the tailgate and the tonneau too; a tonneau left open stays open when locked.
[/list]
[h3]Bed lights and roof lights[/h3]
{{img:24-ct-bed-en.jpg}}
[list]
[*] [b]Bed lights[/b]: on by themselves while the tailgate or the tonneau is open, off when both are shut.
[*] [b]Roof lights[/b]: every Cybertruck has them. As the driver, press V and choose Tesla Controls → Turn on Roof Lights. They reach 54 tiles ahead of the lights, farther than the headlights, and also light a ring of ground around the truck that moves with it: from the seat, about 5-6 tiles on each side look clearly brighter. The ring lights the ground; it will not let you see zombies farther away. Parked by a wall, the light also reaches into the building. Gunfire can dim the forward beam and cut its range until the truck next loads.
[/list]
[h3]Armor Glass and the stainless body[/h3]
[list]
[*] [b]Windows[/b]: smashing a window from outside (Smash … in the V radial menu, or Smash Window in the mechanics window) takes 3 hits, with a heavy two-handed swing; a new window starts over, and bare hands still cut.
[*] [b]Sentry[/b]: with Sentry on, every hit sounds the alarm and notifies whoever armed it; see Sentry Mode.
[*] [b]Body[/b]: player weapons do less to the doors, hood, tailgate, tonneau and windshields than on a normal car; crashes and zombies do the usual damage.
[/list]
=== 🧰 Battery and range
[list]
[*] [b]Charge is fuel[/b]: the High Voltage Battery replaces petrol; driving uses charge and braking wins some back.
[*] [b]Range[/b]: a full battery goes as far as a full tank in a vanilla car of the same class; the sandbox option Range multiplier changes it, and it follows the vanilla sandbox option Gas Consumption too (2 = half as far, 0 = driving uses no charge and the dashboard shows ∞ range).
[*] [b]Out of charge[/b]: the motor stops and will not start until you charge.
[*] [b]Low Voltage Battery[/b]: the main battery tops it up while it holds 5% or more, so a car parked for a long time still starts.
[*] [b]Power in the car[/b]: climate, Bioweapon Defense Mode, Camp Mode and Sentry Mode use the main battery too; plugged into a powered charger, the charger supplies them instead, and on generator power that burns the generator's fuel.
[*] [b]Towing uses more[/b]: towing a trailer or another car, driving uses more charge for the weight behind you: about 1.5 times with a small trailer, about 3 times with an ordinary car (3 times at most), about 1.7 times for a Semi with an empty 53 ft trailer, more with cargo in the trailer; standing still uses the same as before. The range on the dashboard and in the app drops to match, and you cannot Summon while towing.
[*] [b]Multiplayer speed limit[/b]: the server setting SpeedLimit defaults to 70 km/h; neither vanilla cars nor Teslas go faster. A Semi with an empty trailer tops out at about 65 km/h.
[/list]
[h3]Battery and charging time of each car[/h3]
The Wall Connector and Mobile Connector columns run from empty to 90%, the Supercharger column from 10% to 90%, all in game time.
[table]
[tr][th]Car[/th][th]Battery[/th][th]Wall Connector[/th][th]Mobile Connector[/th][th]Supercharger (peak power)[/th][/tr]
[tr][td]Model Y, Model 3[/td][td]78.4 kWh[/td][td]About 6 hours[/td][td]About 9 hours[/td][td]About 36 min (250 kW)[/td][/tr]
[tr][td]Model Y L[/td][td]82 kWh[/td][td]About 6 hours[/td][td]About 10 hours[/td][td]About 38 min (250 kW)[/td][/tr]
[tr][td]Model S, Model X[/td][td]100 kWh[/td][td]About 8 hours[/td][td]About 12 hours[/td][td]About 46 min (250 kW)[/td][/tr]
[tr][td]Roadster[/td][td]56 kWh[/td][td]About 4 hours[/td][td]About 7 hours[/td][td]About 2 h 40 min (flat 16.8 kW)[/td][/tr]
[tr][td]Cybercab[/td][td]47.6 kWh[/td][td]About 4 hours[/td][td]About 6 hours[/td][td]About 36 min (152 kW)[/td][/tr]
[tr][td]Cybertruck[/td][td]123 kWh[/td][td]About 10 hours[/td][td]About 15 hours[/td][td]About 44 min (325 kW)[/td][/tr]
[tr][td]Roadster Rocket[/td][td]150 kWh[/td][td]About 12 hours[/td][td]About 18 hours[/td][td]About 35 min (500 kW)[/td][/tr]
[tr][td]Semi[/td][td]822 kWh[/td][td]A very long time[/td][td]A very long time[/td][td]About 80 min (1,200 kW)[/td][/tr]
[/table]
[list]
[*] [b]Faster or slower[/b]: the sandbox option Charging speed multiplier applies to all three chargers.
[*] [b]Generator fuel for a full charge[/b]: by default every 78.4 kWh burns one full tank of a vanilla generator (10 litres). From empty to full on a new battery, a Model Y takes about 1 tank, a Cybertruck about 1.6, a Roadster Rocket nearly 2 and a Semi about 10.5, scaled by the sandbox options Charging fuel multiplier and Generator Fuel Consumption. Grid power is free.
[/list]
=== 🧰 Charging: the Wall Connector, the Mobile Connector and the cable
[h3]Make a charger[/h3]
You learn the recipe automatically at Electrical 3; craft it next to a work surface such as a table.
[table]
[tr][th]Recipe[/th][th]Tools (kept)[/th][th]Materials[/th][th]Makes[/th][/tr]
[tr][td]Make Tesla Wall Connector[/td][td]Screwdriver, Pliers[/td][td]Electrical Wire 4, Scrap Electronics 3, Steel Sheet - Small 2, Screws 4[/td][td]Tesla Wall Connector (Gen 3) 1[/td][/tr]
[/table]
[list]
[*] [b]Mount it[/b]: place it like vanilla furniture, with Electrical 3 and a screwdriver in hand; picking it up needs the same. One charger a square (Wall Connector or Mobile Connector).
[*] [b]Grid power[/b]: the charger uses the grid when its square or a square next to it is inside a house (the same rule as a vanilla fridge); houses players build do not count.
[*] [b]Generator[/b]: after the power goes out it runs on a running generator nearby (the vanilla generator range) and burns its fuel.
[/list]
[h3]Mobile Connector[/h3]
A charger that works on the floor, no wall needed; slower than the Wall Connector.
{{img:15-mobile-gen-en.jpg}}
[table]
[tr][th]Recipe[/th][th]Tools (kept)[/th][th]Materials[/th][th]Result[/th][/tr]
[tr][td]Make Tesla Mobile Connector[/td][td]Screwdriver[/td][td]Car Battery Charger 1, Electrical Wire 3, Scrap Electronics 1[/td][td]Tesla Mobile Connector (Gen 3) 1[/td][/tr]
[/table]
[list]
[*] [b]Getting one[/b]: Electrical 2 learns the recipe (made next to a work surface); it also turns up on the shelves that stock car battery chargers (car supply stores, garages, gas stations and so on; not in other vehicles' trunks) at about half their chance (both are Mechanics loot); a newly spawned Tesla has a one-in-four chance of one in its Rear Trunk.
[*] [b]On the floor[/b]: place it like vanilla furniture; you place and pick it up with bare hands, no tool or skill needed.
[*] [b]Power indoors[/b]: like the Wall Connector, the grid first, then a generator in range after the power cut. A roofed player-built base counts as indoors, but player-built houses get no grid power: use a generator or a supported power mod.
[*] [b]Power outdoors[/b]: set it within 2 tiles of a running, fuelled generator (same floor, diagonals count) and it runs straight off that one, even when the server turns off the sandbox option Generator Working in Exterior.
[*] [b]Plugged in but not charging[/b]: outdoors with no generator within 2 tiles there is no power, even inside a generator's range; right-clicking the charger shows a red line saying so.
[*] [b]Fuel[/b]: a full charge burns as much as on the Wall Connector; it charges slower, so per hour it burns about 2/3 as much.
[/list]
[h3]Plug in and charge[/h3]
{{img:plug-in-en.gif}}
[i]Right-click the charger, pick Plug in charge cable, and your character runs the cable to the car.[/i]
[list]
[*] [b]Plug in[/b]: stand at the charger, right-click it and choose Plug in charge cable: <car>; every Tesla the cable reaches is listed (cable length: about 6 tiles for the Wall Connector, 5 for the Mobile Connector and the Supercharger).
[*] [b]Who can plug in or unplug[/b]: on an unclaimed car any one of these is enough: all doors are unlocked, you carry this car's key, the key is in the ignition, the car is hotwired, or the vanilla sandbox option Easy Use is on. A car claimed in Vehicle Manager goes by its Fuel permission alone. Otherwise the rows are grey (see the FAQ What can I do without the key?). A charger you placed yourself has an exception; see the FAQ Someone else's car is plugged into my charger. What now?
[*] [b]Motor on is fine[/b]: the car only has to stand still; you can also start it while plugged in, with the power button or the N key (the throttle does not start it).
[*] [b]No driving off plugged in[/b]: throttle or reverse says Unplug the charge cable first and the dashboard shows P; unplug and drive away.
[*] [b]Auto unplug[/b]: towed or pushed past the cable's reach, the car is unplugged and you are told.
[*] [b]Charging speed[/b]: 11.5 kW at the Wall Connector, 7.6 kW at the Mobile Connector; for how long each car takes, see the table in Battery and range.
[*] [b]Time skips count[/b]: charge is settled by the hours that passed, so sleeping or fast-forwarding loses nothing.
[*] [b]Where the charge port is[/b]: at the left rear corner on the Roadster Rocket, in the rear bumper (driver's side) on the Cybercab, low down behind the cab on the Semi's left side; the other Teslas have theirs on the left side toward the rear.
[*] [b]The option is grey and says The cable does not reach the car[/b]: turn the side with the charge port toward the charger and plug in again.
[/list]
{{img:04-charging-en.jpg}}
[h3]The charge card[/h3]
[list]
[*] [b]Open it[/b]: in the car press V and select Tesla Controls, then Charging Status, or right-click the charger and choose the same.
[*] [b]It shows what powers the charger[/b]: the grid, Live Wire, a generator, a solar battery bank (Plysken Solar Revolution or Immersive Solar Arrays [B42 MP]), Powershare or a Cybertruck bed outlet.
[*] [b]Target[/b]: − / + move it 10% at a time, 50–100%; Daily is 50–90%, Trip 90–100%.
[*] [b]Resume[/b]: If you pressed Stop Charging, changing the target won’t restart the charger. Press Start Charging when the battery is below the target. If the car stopped because it reached its target, raise the target with + to keep charging. Start Charging never raises it for you.
[*] [b]Grey buttons[/b]: most often you may not plug in or unplug this car (see Who can plug in or unplug above); the hover help says why. A controller works on the card too.
[/list]
=== 🧰 V4 Supercharger
{{img:32-supercharger-en.jpg}}
[list]
[*] [b]Where[/b]: gas stations with enough free space get 2 to 4 Tesla V4 Superchargers, each with its parking spot in front. Some stations have no suitable spot and get none; try another one or make your own. They only go on empty pavement, never on furniture or cars; on a multiplayer server none appear inside a safehouse.
[*] [b]Added mid-save[/b]: the gas stations you already visited follow the same rule the next time they load; each station gets them only once, and posts taken away do not come back.
[*] [b]Make one[/b]: Electrical 6 learns the recipe Make Tesla V4 Supercharger; craft it next to a work surface such as a table with a Screwdriver and Pliers (kept), Electrical Wire 12, Scrap Electronics 9, Steel Sheet - Small 6 and Screws 12.
[*] [b]Plug in[/b]: right-click it and plug in the charge cable like any charger, parked in the spot in front of the post. The Cybercab's charge port is at the back, so reverse it into the stall.
[*] [b]Slower as it fills[/b]: fastest at about 5–15% charge, then slower and slower, and slow above 80%. The Roadster is the exception, a flat 16.8 kW.
[*] [b]How long[/b]: for each car's time and peak power, see the table in Battery and range.
[*] [b]Power[/b]: the same rule as a gas pump: outdoors on the grid it just works. After the power cut it charges at full speed within a generator's range or with a running, fuelled generator within 2 tiles (same floor); when the server turns off Generator Working in Exterior, only a generator within 2 tiles counts. With no power, right-clicking it shows a red line saying so.
[*] [b]Fuel[/b]: each kWh burns the same fuel as on any charger, but at this power it goes much faster: at 250 kW a full vanilla generator runs dry in about 19 minutes.
[*] [b]Take one home[/b]: picking one up or placing it takes Electrical 6 and a screwdriver; it weighs as much as a vanilla generator (40) and takes both hands, so drop other gear if you cannot pick it up. Once placed, the power rule above applies. A gas station's posts belong to nobody, so only the car decides who may plug in or unplug; one you place yourself is yours (see the FAQ Someone else's car is plugged into my charger. What now?).
[*] [b]Destroy one[/b]: a vanilla sledgehammer's Destroy takes it down at any Electrical level; it is gone for good and drops nothing, and a car plugged into it is unplugged first. A server that allows sledgehammers only in safehouses applies that rule here too.
[*] [b]Solid[/b]: you cannot walk through it, and zombies do not break it.
[/list]
{{img:39-cybercab-charge-en.jpg}}
{{img:43-semi-charge-en.jpg}}
=== 🧰 Powershare and the bed outlets (Cybertruck)
[h3]Powershare home backup[/h3]
{{img:powershare-on.gif}}
[i]Plug a Cybertruck into a house with no power and the whole place lights up.[/i]
[list]
[*] [b]Turn it on[/b]: from inside the truck, choose V → Tesla Controls → Turn on Powershare. In the app, open Powershare on the Controls page and switch it on. The same people who may plug in the charge cable may switch it (see the FAQ "What can I do without the key?").
[*] [b]When it powers the home[/b]: with Powershare on and the truck plugged into a Wall Connector, once the power there is out and no other generator feeds it, it starts by itself; it reaches as far as a vanilla generator. When the grid or another generator takes over it goes back to standing by and charges as usual.
[*] [b]Wall Connector only[/b]: on a Mobile Connector or with no cable it does not power the home, and the app reminds you to plug into a Wall Connector.
[*] [b]What the house uses, the truck pays[/b]: the house's use comes out of the Cybertruck's battery; the app shows the kW it gives now and how long it can keep going (in game time). It burns no fuel and makes no generator noise.
[*] [b]Discharge limit[/b]: 20% by default; − / + on the app's Powershare page move it 5% at a time (5–90%). At the limit it stops and tells whoever turned it on.
[*] [b]Other Teslas charge too[/b]: in a blackout, Teslas plugged into chargers in the house charge from the Cybertruck's battery (the charge card says Power: Powershare). What they get, the Cybertruck loses, kWh for kWh; together at most 11.5 kW, and once one is full or stopped the others can take all of it.
[*] [b]The Cybertruck itself[/b]: while powering the home its own charge card shows no power; it never charges itself.
[*] [b]Parked indoors[/b]: works too; deep inside a large indoor garage, with no outdoor spot within 8 tiles, Powershare shows Stopped with the reason, tells whoever turned it on, and tries again later.
[*] [b]Turn Powershare off before removing this mod[/b]: for the reason and the other steps, see FAQ: charging, the app and removal.
[/list]
[table]
[tr][th]The app shows[/th][th]Meaning[/th][/tr]
[tr][td]Off[/td][td]Powershare is off[/td][/tr]
[tr][td]Standing by[/td][td]On; there is still power here, charging as usual[/td][/tr]
[tr][td]Powering the home[/td][td]Blackout; it is powering the home[/td][/tr]
[tr][td]Stopped[/td][td]The charge reached the discharge limit, or there is nowhere to supply from; the app says which[/td][/tr]
[/table]
[h3]Bed outlets: charge another Tesla[/h3]
{{img:26-ct-outlet-en.jpg}}
[olist]
[*] Turn on bed outlets under V → Tesla Controls, or on the app's Powershare page.
[*] Lower the tailgate (a removed one counts).
[*] Set a Mobile Connector within 2 tiles of the bed, on the same floor, away from other power; it uses the grid or a generator first if there is one.
[*] Plug another Tesla into that Mobile Connector; it is on the bed outlet once its charge card says Power: Cybertruck bed outlet.
[/olist]
[list]
[*] [b]Power[/b]: each car at the Mobile Connector's 7.6 kW, together at most 9.6 kW; once one is full or stopped the others can take all of it.
[*] [b]kWh[/b]: what the other car gets, the Cybertruck loses, down to the discharge limit (the same one as Powershare).
[*] [b]When it gives nothing[/b]: the tailgate is up, the Cybertruck has its own charge cable in, it is powering the home with Powershare, or the charge is at the limit; the app says why.
[/list]
=== 🧰 The Tesla-style dashboard
{{img:05-radial-en.jpg}}
[list]
[*] [b]Power button[/b]: top left; click to start, click again to power off; powering off needs the car stopped.
[*] [b]Padlock[/b]: top right, left of the charge. Click it to lock every door, click again to unlock them all; if any door is unlocked, one click locks them all. Clicking the charge still opens the charge card.
[*] [b]Click the car to open doors[/b]: click the top view of the car on the dashboard to open or close that door, the liftgate or the hood; a locked door unlocks first, and nothing opens while driving.
[*] [b]What to click on each car[/b]: on the Cybertruck the bed is the tonneau cover, on the Model X the rear half is the falcon wing doors, on the Roadster the roof is the soft top, on the Roadster Rocket the tail is the rear wing and the part behind the seat the trunk lid, and on the Semi only the two doors can be clicked.
[*] [b]Quick keys[/b]: along the bottom are headlights, climate controls, radio and Camp Mode. Hover over any button and it says what it does.
[*] [b]Tesla Controls[/b]: press V (D-pad up on a controller) and pick the Tesla logo for the second ring; Back to main menu returns. A blue underline means on, grey means unavailable; point to a switch for its state and the reason.
[*] [b]What's inside[/b]: Camp Mode, Charging Status and Chill (driver only), plus Bioweapon Defense Mode on cars with HEPA. The Cybertruck adds Powershare, bed outlets and roof lights (lights for the driver only). A fitted Car Fridge adds its own switch, with the same rules inside and outside the car: a car claimed in Vehicle Manager needs the Trunk permission; an unclaimed, locked one needs its key on you or in the ignition, a hotwired car, or the vanilla sandbox option Easy Use.
[*] [b]Main ring[/b]: drivers still get Thrusters on the Roadster Rocket and hitch or unhitch on a stopped Semi directly on the first ring.
[*] [b]With AutoDrive[/b]: AutoDrive's autopilot card sits above the Tesla dashboard, and above the charge card while that is open.
[*] [b]mph and miles[/b]: the Mods tab of the game's Options has Speed and distance units; on Imperial the dashboard shows the speed in mph and the range in mi, and the reminders, the charge card and the phone app use miles and feet. Metric is the default; it is set per computer (split-screen players share it), and it changes only what is shown: the car drives the same. AutoDrive's autopilot card has its own option of the same name.
[/list]
=== 🧰 Key card and phone key
[h3]Key Card[/h3]
{{img:06-car-menu-en.jpg}}
[list]
[*] [b]How you get one[/b]: a Tesla's car key turns into that car's Key Card by itself, named after the car. If the key is in the ignition, switch the car off and take it out first.
[*] [b]Lock and unlock[/b]: outside the car, right-click the Tesla and choose Tap Key Card: Lock / Unlock. Every door, the liftgate and the hood lock or unlock together.
[*] [b]Lights[/b]: locking flashes once with a short chirp, unlocking flashes twice. Zombies ignore the chirp, and Lock Sound on the app's Controls page turns it off.
[*] [b]Wallet is fine[/b]: the card taps and starts the car from a wallet or bag too.
[*] [b]Working on a locked car[/b]: a key card or phone key in a bag counts as the key for opening Vehicle Mechanics and for parts that need the key.
[*] [b]Starting[/b]: carried loose or on a key ring, the card goes into the ignition. In a wallet or bag it stays there.
[/list]
[h3]Phone Key[/h3]
{{img:app-autolock-en.gif}}
[i]Get out with the phone key and walk about 6 tiles away: the car locks itself and flashes once.[/i]
[list]
[*] [b]Where phones come from[/b]: the Smartphone is a new item you can only loot. It has no recipe and you never start with one.
[list]
[*] Most common in electronics stores
[*] Sometimes in mall electronics, store electronics shelves, office desks and bedside tables
[*] A newly spawned Tesla has a one-in-four chance of one in its glove box (on the driver's seat in the Semi)
[*] Vanilla cordless phones cannot be paired
[/list]
[*] [b]Set it up[/b]: sit in the Tesla with its key card on you (or in the ignition), right-click the phone and choose Tesla → Set Up as Phone Key. A phone in the glove box works too.
[*] [b]Set it up without a card[/b]: without Vehicle Manager, sitting in a hotwired car works too.
[*] [b]Walk up and it unlocks[/b]: pull a door handle from outside and the whole car unlocks as that door opens, even with the phone in a backpack or fanny pack. Broken locks are skipped.
[*] [b]Cars claimed in Vehicle Manager[/b]: pulling the handle unlocks only the doors and lids you have permission for.
[*] [b]Starting[/b]: sit in the driver's seat and start. The phone stays on you or in its bag, never in the ignition.
[*] [b]When it does not lock itself[/b]: someone is still inside, or a door or the trunk is open; you are told why. With only a key card it never locks by itself.
[/list]
{{img:07-pair-menu-en.jpg}}
[h3]One phone, several cars[/h3]
{{img:08-add-car-menu-en.jpg}}
[list]
[*] [b]Add a car[/b]: sit in another Tesla with that car's key card, right-click the phone key and choose Tesla → Add This Car (N Paired).
[*] [b]Remove a car[/b]: outside the car, right-click the phone key, choose Tesla → Remove from Phone ▸, pick the car by its pairing number and confirm. Remove the last car and it is a plain phone again.
[*] [b]Several phones[/b]: #2.1 means the first car on the second phone in your inventory.
[*] [b]The cars go with the phone[/b]: hand the phone to someone and the cars it opens go with it, like a vanilla key.
[/list]
=== 🧰 The Tesla app
{{img:app-control-en.gif}}
[i]A Model Y: the padlock unlocks the car, and the hood icon opens the frunk.[/i]
[list]
[*] [b]Open it[/b]: right-click the phone key and choose Tesla → Open Tesla App. An unpaired phone lists it in red, with hover help on how to pair.
[*] [b]Move it[/b]: hold any spot of the phone that is not a button and drag. It opens there next time, remembered for each split-screen player. If the app's saved position is corrupted, drag the phone again to reset it.
[*] [b]Four quick icons[/b]: lock / unlock, stop / start charging, frunk, liftgate or trunk. White when on, dim when not available.
[*] [b]Cars with fewer icons[/b]: the Cybercab and Roadster Rocket have no frunk, so they show three. The Semi shows only lock and charging.
[*] [b]Controller[/b]: D-pad moves, A presses, B goes back or closes.
[/list]
{{img:10-app-pages-en.jpg}}
[table]
[tr][th]Page[/th][th]What it does[/th][/tr]
[tr][td]Controls[/td][td]Tap the labels on the car picture for the frunk and liftgate, flash the lights to find the car, honk for a second (nearby zombies hear it), toggle Lock Sound (on by default; off mutes every kind of locking)[/td][/tr]
[tr][td]Location[/td][td]Arrow, distance, compass direction, Show on Map; Navigate to Car with the MiniMap[/td][/tr]
[tr][td]Summon[/td][td]Only with AutoDrive; see Summon[/td][/tr]
[tr][td]Security[/td][td]Turn Sentry Mode on / off, see this car's Sentry Alerts[/td][/tr]
[tr][td]Charging[/td][td]Status, power, time to the target, stop / start charging[/td][/tr]
[/table]
The Controls page differs by model:
[table]
[tr][th]Model[/th][th]What is different[/th][/tr]
[tr][td]Model X[/td][td]Adds the falcon wing doors (both at once)[/td][/tr]
[tr][td]Cybertruck[/td][td]Adds the tonneau cover and Powershare (see Powershare and the bed outlets)[/td][/tr]
[tr][td]Roadster[/td][td]Adds the soft top (parked only)[/td][/tr]
[tr][td]Cybercab[/td][td]Adds Doors (both at once); no frunk[/td][/tr]
[tr][td]Roadster Rocket[/td][td]Adds Doors (both at once), Wing (parked only), Kickflip and Backflip (see Thrusters); no frunk[/td][/tr]
[tr][td]Semi[/td][td]Only flash, honk and Lock Sound[/td][/tr]
[/table]
[h3]Connection[/h3]
[list]
[*] [b]While the grid is up[/b]: works at any distance. Generators and solar panels do not count as the grid.
[*] [b]After the power goes out[/b]: Bluetooth only, within 50 m of the car (sandbox App Bluetooth range after power cut (tiles); 1 tile = 1 m).
[*] [b]When it cannot reach the car[/b]: the buttons turn grey and it shows the last recorded location, charge and status. The distance shown is then to that old spot, not to where the car is now, so it cannot tell you whether you are too far away. Recording starts once you have looked at the car in the app.
[*] [b]Cars the game has not loaded[/b]: far away you only see the last record. Remote actions need the car in a loaded area (about 50 tiles around you in singleplayer).
[*] [b]Multiplayer, unclaimed car[/b]: only someone carrying this car's phone key sees where it is and controls it.
[*] [b]Multiplayer, car claimed in Vehicle Manager[/b]: seeing the car takes the Location permission. Remote control also takes the phone key on you and the permission for that action; see the table in With other mods.
[/list]
[h3]Switching cars[/h3]
[list]
[*] [b]Car list[/b]: tap ▾ next to the car name on Home and pick one. Each car shows its paint, charge and where it is (or how old the last record is).
[*] [b]Vehicle Manager cars[/b]: Teslas you claimed, or that are shared with you with the Location permission, are listed too, tagged Vehicle Manager. One not added to this phone shows its last known location only, with the remote buttons dim.
[/list]
=== 🧰 Summon (needs AutoDrive)
{{img:app-summon.gif}}
[i]Press Come to me in the app, or right-click the phone key and choose Tesla → Summon to Me, and the empty car drives itself to you.[/i]
[h3]What you need[/h3]
[list]
[*] Three mods installed: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3792675881]AutoDrive[/url], [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3763913359]MiniMap[/url] and [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3789836701]Minidoracat UI Library[/url]
[*] An Autopilot Module installed in the car (Teslas leave the factory without one; the AutoDrive sandbox can waive it)
[*] This car's phone key on you
[*] On a car claimed in Vehicle Manager, the Location and Drive permissions
[/list]
[h3]Calling the car[/h3]
{{img:11-summon-en.jpg}}
[list]
[*] [b]Come to me[/b]: the car drives to you. No need to open the app: right-click the phone key and choose Tesla → Summon to Me, then pick the car if several are paired. When a car cannot come, the option is grey; hover it to see why.
[*] [b]Pick a spot[/b]: tap a point inside the blue circle on the map, then press Go here.
[*] [b]Forward / Reverse[/b]: the car creeps straight ahead or back a short way, no steering.
[*] [b]Stopping[/b]: press the wide white Stop button below the map. It says Arrived at the end, or tells you why it stopped.
[*] [b]Closing the app is fine[/b]: reopen it and the summon is still running and can be stopped. That also works after a power cut when the car has left Bluetooth range.
[/list]
[h3]Range and limits[/h3]
[list]
[*] [b]Range[/b]: 64 m by default (AutoDrive sandbox Summon range (tiles), 0 turns it off). Below 1920×1080 the actual distance is shorter.
[*] [b]After a power cut[/b]: no further than the Bluetooth range (50 m by default), and the blue circle shrinks to match.
[*] [b]Grey button[/b]: the reason is written below it. You cannot summon when:
[list]
[*] You are still in a vehicle (any vehicle), or someone is in that car
[*] The car is still moving
[*] It is plugged in
[*] It is towing or being towed
[*] Its Low Voltage Battery is flat, or it will not start
[*] Someone is already summoning it, or you are summoning another car (one at a time)
[*] It is out of range, or has no Autopilot Module
[*] Pick a spot points inside a safehouse you cannot enter
[/list]
[*] [b]With Navigation requires a GPS Navigator on in the AutoDrive sandbox[/b]: Come to me and Pick a spot also need one of these. Forward and Reverse do not.
[list]
[*] A charged GPS Navigator on you
[*] A GPS Navigator fitted in that car, with charge in its Low Voltage Battery
[*] A powered Map Watch (another mod) on your wrist, fitted with a Positioning Module
[/list]
[*] [b]Sentry turns off[/b]: summoning switches Sentry Mode off.
[*] [b]It makes noise and uses charge[/b]: the drive uses charge as usual, and nearby players hear the motor and the pedestrian warning.
[/list]
=== 🧰 Sentry Mode
{{img:app-sentry-en.gif}}
[i]Someone smashes a window, the alarm goes off, and whoever armed Sentry is told which car and which window.[/i]
[h3]On and off[/h3]
[list]
[*] [b]Turn it on[/b]: lock the doors, motor off, nobody inside. Within 10 tiles outside, right-click the Tesla and choose Enable Sentry Mode, or use the app's Security page.
[*] [b]Carry the key[/b]: the car key, key card or phone key all work. A key left in the ignition or hotwiring alone does not count. A car claimed in Vehicle Manager needs the Ride permission instead.
[*] [b]Broken door locks[/b]: such a door only has to be shut. A reminder names it when you turn Sentry on.
[*] [b]Charge[/b]: needs 20% or more and uses about 0.25 kWh an hour. Below 20% it turns off and tells whoever armed it. On a powered charger there is no battery limit and no drain.
[*] [b]Turn it off[/b]: unlocking with the key card, the phone key or the app turns Sentry off too.
[/list]
{{img:13-app-security-en.jpg}}
[h3]What sets it off[/h3]
Whoever armed Sentry (not always the vehicle's owner) is told about everything below. If they are offline, the 20 most recent notices wait for their next login.
[table]
[tr][th]What happens[/th][th]What the car does[/th][/tr]
[tr][td]Someone pulls a door handle or tries to unlock[/td][td]Flashes the headlights 3 times[/td][/tr]
[tr][td]A smashed window, hotwiring, removed parts, or a stranger opening a cabin door whose lock is broken[/td][td]Sounds the vanilla alarm[/td][/tr]
[tr][td]Hitting a Cybertruck window (3 hits to break)[/td][td]Sounds the alarm on every hit; the first two notices say the window was struck[/td][/tr]
[tr][td]A window broken by zombies, a crash or a weapon[/td][td]Sounds the alarm within about a game minute; at once for a weapon hit in multiplayer[/td][/tr]
[tr][td]A stranger takes something off a roof rack, the Roof Basket or a rack at the back[/td][td]Sounds the alarm; the notice says which rack and who took it[/td][/tr]
[tr][td]Someone uses the vanilla tow hitch to hook the car to a trailer or behind another car[/td][td]Sounds the alarm; the notice says "car hooked up to a tow"[/td][/tr]
[tr][td]Someone unhitches or takes away the trailer the Tesla is towing[/td][td]Flashes the lights, no alarm; the notice names who did it[/td][/tr]
[tr][td]Someone takes a part off the trailer the Tesla is towing[/td][td]The truck sounds the alarm[/td][/tr]
[/table]
[list]
[*] [b]It does not repeat forever[/b]: while the alarm sounds (about 13 game minutes by default), hooking up, unhitching and taking things off a rack each set the same car off only once.
[*] [b]Smashing a window from the V radial menu, touching your trailer, or taking things off a rack[/b]: the notice gives the name if the game can verify it, otherwise it says "unverified player".
[*] [b]Weapon hits on a window[/b]: in multiplayer the player is named only when they are the only one at the car (same floor, no other player or zombie within about 4 tiles, not split screen, an identifiable login).
[*] [b]Zombies, crashes and anything else[/b]: no name is given, so nobody is blamed by mistake.
[*] [b]Racks[/b]: crafting or building that uses up a whole item lying on the rack counts as taking it. Using only part of one, putting things in or just looking does not set it off.
[*] [b]What does not set it off[/b]: a trailer that comes loose by itself, fitting a new window in worse condition, and another car hitting your parked one in multiplayer (a parked car takes no damage).
[/list]
[h3]Who counts as the owner[/h3]
[list]
[*] [b]Owners[/b]: whoever turned it on, and anyone carrying this car's key, key card or phone key.
[*] [b]An owner hooks it up[/b]: Sentry simply turns off, no alarm.
[*] [b]An owner unhitches the trailer or uses a rack[/b]: nothing goes off and Sentry stays on.
[*] [b]Cars claimed in Vehicle Manager[/b]: only the Ride permission counts as an owner. Players with only Trunk (racks included), Repair, Salvage or Tow can use what is shared with them without turning Sentry off, flashing the lights, sounding the alarm or sending a notice.
[/list]
=== 🧰 Camp Mode
{{img:app-camp.gif}}
[i]Turn on Camp Mode at night and a warm white cabin light comes on; others can see from afar that someone is inside.[/i]
[list]
[*] [b]Turn it on[/b]: sitting in the stopped car, press the dashboard's camp key, or press V and pick Tesla Controls → Turn on Camp Mode.
[*] [b]Who can[/b]: anyone with the key on them, or anyone in the car while the key is in the ignition, the car is hotwired or the vanilla sandbox option Easy Use is on. A car claimed in Vehicle Manager needs the Ride permission instead.
[*] [b]With the motor running[/b]: it stops the motor and keeps the climate going; only the driver can do this. Not while a Roadster Rocket's thrusters are at work.
[*] [b]Automatic climate[/b]: it heats or cools by the outside temperature to keep the cabin comfortable. Turn the temperature knob and it follows yours.
[*] [b]Sleep[/b]: the seat counts as an Average bed, or Average, with Pillow if you have a pillow. Both are better than sleeping in a vanilla car seat. Multiplayer servers must allow sleep.
[*] [b]Screen entertainment[/b]: boredom of everyone awake in the car slowly goes down, about half as fast as watching TV.
[*] [b]Car outlet[/b]: right-click a Battery or a Car Battery in your inventory and choose Charge from car outlet. A Battery takes about 2 hours and a Car Battery about 5 (in-game), using the main battery.
[*] [b]Turns off[/b]: when you start or drive off, nobody is inside, or the charge drops below the Camp Mode battery limit (20% by default). Only a low battery sends a notice, to whoever turned it on.
[*] [b]On a powered charger[/b]: the battery limit does not apply.
[/list]
=== 🧰 Bioweapon Defense Mode and Chill
[h3]Bioweapon Defense Mode (HEPA filter)[/h3]
{{img:29-bdm-en.jpg}}
[list]
[*] [b]What it does[/b]: when enough corpses lie outside to give you corpse sickness, nobody in the car gets any sicker.
[*] [b]Climate on is enough[/b]: sitting in the car with the climate on already filters the air. With Bioweapon Defense Mode on, it filters even with the climate knob at 0.
[*] [b]On and off[/b]: in the car, press V and pick Tesla Controls → Turn on Bioweapon Defense Mode. Anyone inside can; pick it again to turn it off.
[*] [b]Which cars[/b]: Model Y, Model Y L, Model S, Model X and Cybertruck. The others have no HEPA filter, so their radial menu has no such slice.
[*] [b]Needs power[/b]: it works only while the motor runs or in Camp Mode.
[*] [b]Charge[/b]: the same as running the climate; with the climate already on it uses nothing extra.
[*] [b]The stench moodle stays[/b]: it still shows for the corpses outside, but the sickness does not get worse. Masks and clothing protect as in vanilla.
[/list]
[h3]Chill[/h3]
{{img:30-chill-en.jpg}}
Acceleration gets gentle, top speed stays the same.
[table]
[tr][th]0 to 100 km/h[/th][th]Normal[/th][th]Chill[/th][/tr]
[tr][td]Model Y[/td][td]about 7 s[/td][td]about 16 s[/td][/tr]
[tr][td]Cybertruck[/td][td]about 5 s[/td][td]about 16 s[/td][/tr]
[tr][td]Roadster[/td][td]about 8 s[/td][td]about 16 s[/td][/tr]
[tr][td]Roadster Rocket[/td][td]about 2.6 s[/td][td]about 16 s[/td][/tr]
[tr][td]Cybercab[/td][td]about 9 s[/td][td]about 20 s[/td][/tr]
[tr][td]Semi on its own[/td][td]about 18.5 s[/td][td]about 37 s[/td][/tr]
[tr][td]Semi with an empty trailer[/td][td]about 25 s[/td][td]about 50 s[/td][/tr]
[/table]
[list]
[*] [b]Switching[/b]: the driver presses V and picks Tesla Controls → Turn on Chill; pick it again to go back. It works while driving too.
[*] [b]How to tell it is on[/b]: Chill shows next to the speed on the dashboard, and the horsepower in the mechanics window drops.
[*] [b]Stays with the car[/b]: still on when you get out and back in, or someone else drives.
[*] [b]Does not save charge[/b]: charge use depends on how you drive, not on Chill.
[/list]
=== 🧰 Drive unit parts
[list]
[*] [b]Repair[/b]: right-click the Drive Unit in the mechanics window and choose Repair Drive Unit; it takes Drive Unit Parts. Mechanics level, wrench, time and repair per part match vanilla engine repair.
[*] [b]Take parts[/b]: choose Take Drive Unit Parts and confirm. You get some parts and the drive unit's condition drops to 0.
[*] [b]Stalls below 50[/b]: the car can stall at random while running, more often the lower it gets. Repair it to 50 or more and it stops.
[*] [b]No vanilla Spare Engine Parts[/b]: Teslas only take Drive Unit Parts.
[*] [b]Getting them[/b]: take them from another Tesla or craft them; you cannot loot them.
[/list]
[table]
[tr][th]Recipe[/th][th]Tools (kept)[/th][th]Materials[/th][th]Makes[/th][/tr]
[tr][td]Make Drive Unit Parts (learned automatically at Electrical 4)[/td][td]Screwdriver, Pliers[/td][td]Scrap Electronics 2, Electrical Wire 2, Copper Scrap 1[/td][td]Drive Unit Parts 2[/td][/tr]
[/table]
=== 🧰 Upgrades: the Car Fridge and protection
{{img:44-upg-mech-en.jpg}}
[list]
[*] [b]Slots[/b]: all ten Teslas have an Upgrades category at the bottom of the mechanics window with two slots, Protection and Fridge. The Cybertruck, Cybercab, Semi, Model X and both Roadsters have one more for a rack; see the next chapter. The Semi's trailers have none.
[*] [b]Where they come from[/b]: the slots are empty on a new car. Craft the upgrades or loot them; see Getting them below.
[*] [b]Fitting and removing[/b]: right-click the slot in the mechanics window and choose Install or Uninstall. Any Mechanics level works and it never fails.
[*] [b]Tools[/b]: Protection and racks need a Wrench or Ratchet Wrench. The Car Fridge needs none.
[*] [b]Empty it before removing[/b]: Uninstall is grey while anything is inside the Car Fridge, a rack or the Bull Bar Kit's Roof Basket.
[*] [b]Theft[/b]: with every door locked and every window shut and intact, only this car's key lets you take an upgrade off. With a door unlocked, or a window open or broken, anyone can.
[*] [b]Cars claimed in Vehicle Manager[/b]: Salvage permission is needed on top of that rule, not instead of it.
[*] [b]Overall condition[/b]: until fitted, empty slots lower the mechanics window's overall condition by about 4-6 (a bit more on a car with three slots, all empty). Driving is unaffected.
[/list]
[h3]Car Fridge[/h3]
{{img:46-upg-fridge-en.jpg}}
[list]
[*] [b]Where it goes[/b]: it holds 12 and sits in the Rear Trunk. To fit, remove or reach it, stand at the back of the car with the liftgate open.
[*] [b]Cybertruck[/b]: it goes in the Cargo Bed and follows the bed's rules.
[*] [b]Semi[/b]: it goes in the cab. Reach it from either seat, or from outside at the right door with that door open.
[*] [b]Off, Cool or Freeze[/b]: right-click the car and choose Car Fridge, or press V inside and pick Tesla Controls.
[*] [b]Who can switch it[/b]: the same inside and outside. A locked car needs its key on you or in the ignition, hotwiring, or the vanilla sandbox option Easy Use. A claimed car needs Vehicle Manager's Trunk permission instead.
[*] [b]Cool[/b]: food spoils more slowly, as in a powered fridge at home (sandbox fridge setting). Put food straight in: food inside a bag or box does not count.
[*] [b]Freeze[/b]: food freezes in about 4 to 4.5 hours and does not spoil once frozen. Switching off or back to Cool thaws it. Food that never spoils or cannot be frozen stays unfrozen.
[*] [b]Do not freeze eggs you want to hatch[/b]: once freezing starts they can no longer hatch, even after thawing.
[*] [b]How much[/b]: up to 400 perishable foods at a time. Any beyond that spoil at room rate. Food that never spoils does not count.
[*] [b]Power[/b]: 0.06 kW from the high voltage battery, about 1.4 kWh a game day. On a powered charger it uses none of the car's charge and has no battery limit.
[*] [b]Below 20% charge[/b]: the fridge switches off, tells whoever turned it on, and cannot be switched on. Switch it back on yourself after charging.
[*] [b]With Sentry Mode on as well[/b]: together they run the battery down to 20%, then both switch off.
[*] [b]While you are away[/b]: it keeps running, and the time is made up when you come back.
[/list]
[h3]Protection[/h3]
{{img:45-upg-bullbar-en.jpg}}
The Protection slot takes one of these two. To change, take the fitted one off first.
[table]
[tr][th]Item[/th][th]Reinforcement Kit[/th][th]Bull Bar Kit[/th][/tr]
[tr][td]Looks[/td][td]Nothing shows[/td][td]A tubular steel bull bar shows[/td][/tr]
[tr][td]Damage it soaks up[/td][td]About 600 points (about 6 crashes into a wall at 40 km/h)[/td][td]About 1200 points (about 11 such crashes)[/td][/tr]
[tr][td]Each 1% of its condition[/td][td]Gives back 6 points of damage[/td][td]Gives back 12 points of damage[/td][/tr]
[tr][td]Weight[/td][td]10[/td][td]20, which is heavy[/td][/tr]
[tr][td]Repair[/td][td]Welding Torch and Steel Sheets (Welding 3)[/td][td]Welding Torch and Iron Pipes (Welding 5)[/td][/tr]
[/table]
[list]
[*] [b]What it protects[/b]: doors, the hood and liftgate, windows and windshields, lights, the Drive Unit and the High Voltage Battery. Tires, brakes, suspension and seats are not covered.
[*] [b]How it works[/b]: damage lands as usual, then the kit gives it back: usually at once in a crash, otherwise within a game minute.
[*] [b]Broken windows and lights[/b]: put back as the kit last left them, only if the kit can pay for the whole pane.
[*] [b]Not put back[/b]: a window you break with the Smash action, or parts you take off yourself. One broken with a weapon is put back.
[*] [b]Zombies[/b]: the kit takes the damage zombies do too. With Sentry on, knocking notices keep coming until the kit runs out.
[*] [b]The infected from Project Crossed[/b]: in single-player their hits on a window use up the kit first; see With other mods.
[*] [b]Running short[/b]: the last part is only partly restored. At 0% it stops protecting but stays on the car.
[*] [b]Repairing it[/b]: its condition in the mechanics window is what it has left. Take it off and right-click it in the inventory. Each repair gives back less than the last.
[*] [b]Looks by car[/b]: on the Model Y, Model Y L, Model 3 and Model S the Bull Bar Kit includes a Roof Basket you can load (see the next chapter); the other cars get no basket. The Semi only has the bar at the front.
[/list]
[h3]Getting them[/h3]
You learn each recipe automatically at its level; craft next to a work surface such as a table.
[table]
[tr][th]Recipe[/th][th]Tools (kept)[/th][th]Materials[/th][th]Makes[/th][/tr]
[tr][td]Make Reinforcement Kit (Welding 3)[/td][td]Welder Mask, Screwdriver[/td][td]Welding Torch 4 uses, Steel Sheet 2, Steel Sheet - Small 2, Screws 8[/td][td]Reinforcement Kit 1[/td][/tr]
[tr][td]Make Bull Bar Kit (Welding 5)[/td][td]Welder Mask, Wrench, Sheet Metal Snips or Hacksaw[/td][td]Welding Torch 10 uses, Iron Pipe 6, Steel Rod 4, Steel Sheet - Small 2, Nuts and Bolts 6[/td][td]Bull Bar Kit 1[/td][/tr]
[tr][td]Make Car Fridge (Electrical 4)[/td][td]Screwdriver, Pliers[/td][td]an empty Cooler 1 (any of the five kinds), Scrap Electronics 4, Electrical Wire 4, Screws 4[/td][td]Car Fridge 1[/td][/tr]
[/table]
[list]
[*] [b]Looting Reinforcement and Bull Bar Kits[/b]: mechanic shop shelves, the metalwork aisle of tool stores, garages, and mechanics and metalwork crates.
[*] [b]Looting Car Fridges[/b]: camping stores, car supply stores and electronics stores, now and then mechanic shops and garages.
[/list]
=== 🧰 Upgrades: roof racks, Roof Baskets and the Hitch Rack
Each rack fits its own car only, and new cars come without one. Tools, theft and emptying it before removal work as in the chapter above.
{{img:53-racks-en.jpg}}
[table]
[tr][th]Car[/th][th]Rack[/th][th]Holds[/th][th]Weight[/th][th]Where to stand to reach it[/th][/tr]
[tr][td]Cybertruck[/td][td]Roof Rack (one of three, see below)[/td][td]60[/td][td]15[/td][td]Depends on the type[/td][/tr]
[tr][td]Semi[/td][td]Roof Rack[/td][td]60[/td][td]15[/td][td]Either door[/td][/tr]
[tr][td]Cybercab[/td][td]Roof Rack[/td][td]40[/td][td]12[/td][td]Either door[/td][/tr]
[tr][td]Model X[/td][td]Hitch Rack[/td][td]40[/td][td]12[/td][td]The back of the car, beside or behind the rack[/td][/tr]
[tr][td]Roadster[/td][td]Luggage Rack[/td][td]20[/td][td]8[/td][td]The back of the car[/td][/tr]
[tr][td]Roadster Rocket[/td][td]Roof Box[/td][td]20[/td][td]8[/td][td]Either door[/td][/tr]
[tr][td]Model 3, Model Y, Model Y L, Model S[/td][td]The Bull Bar Kit's Roof Basket[/td][td]40[/td][td]Part of the kit[/td][td]Any door[/td][/tr]
[/table]
{{img:54-basket-en.jpg}}
[list]
[*] [b]Roof Basket[/b]: it comes with the Bull Bar Kit, and a car that already wore the kit before the update has it without refitting. The Reinforcement Kit has no basket.
[*] [b]From inside the car[/b]: you cannot reach a rack or the Roof Basket; get out first.
[*] [b]No lock[/b]: anyone can take things from them, even on a locked car. With Sentry Mode on, a stranger who does sets off the alarm, and whoever armed it is told.
[*] [b]Cars claimed in Vehicle Manager[/b]: taking things out or putting them in follows the Trunk permission, but do not count on it as theft protection. Removing one needs Salvage.
[*] [b]Fitting and removing a rack[/b]: stand at the back of a Model X or Roadster, and at the front left door of the others.
[*] [b]Model X Hitch Rack[/b]: while it is fitted, the rear hitch takes no trailer and the car cannot be towed by its rear. It cannot be fitted while something is on the rear hitch. Being towed by the front still works.
[*] [b]Roadster Rocket Roof Box[/b]: it stays shut during thruster moves, flight and the empty-car shows.
[/list]
[h3]The Cybertruck's three Roof Racks[/h3]
They hold and weigh the same, and only one fits at a time:
[table]
[tr][th]Type[/th][th]Looks[/th][th]Where to stand to reach it[/th][/tr]
[tr][td]Basket[/td][td]Railed tube basket over the cabin[/td][td]Any door[/td][/tr]
[tr][td]Platform[/td][td]Flat slatted deck over the cabin with a front fairing[/td][td]Any door[/td][/tr]
[tr][td]Bed Rack[/td][td]Trapezoidal rack from the rear doors to the tailgate with T-slotted steel sides (its rear lamp pod does not light up)[/td][td]Rear doors or bed sides, not the front doors or the tailgate[/td][/tr]
[/table]
[h3]Getting a rack[/h3]
You learn each recipe automatically at its level; craft next to a work surface such as a table. All of them need a Welder Mask, a Wrench, and Sheet Metal Snips or a Hacksaw (kept), and make one rack.
[table]
[tr][th]Recipe[/th][th]Materials[/th][/tr]
[tr][td]Make Cybertruck Roof Rack (Basket), Make Cybertruck Roof Rack (Platform), Make Cybertruck Roof Rack (Bed Rack), Make Semi Roof Rack (Welding 4)[/td][td]Welding Torch 6 uses, Iron Pipe 4, Steel Rod 6, Nuts and Bolts 4[/td][/tr]
[tr][td]Make Model X Hitch Rack, Make Cybercab Roof Rack (Welding 4)[/td][td]Welding Torch 5 uses, Iron Pipe 3, Steel Rod 5, Nuts and Bolts 3[/td][/tr]
[tr][td]Make Roadster Luggage Rack (Welding 3)[/td][td]Welding Torch 3 uses, Iron Pipe 2, Steel Rod 3, Nuts and Bolts 2[/td][/tr]
[tr][td]Make Roadster Rocket Roof Box (Welding 3)[/td][td]Welding Torch 3 uses, Steel Sheet - Small 4, Steel Rod 2, Nuts and Bolts 2[/td][/tr]
[/table]
[list]
[*] [b]Looting racks[/b]: car supply stores, now and then mechanic shops, camping stores, garages, and mechanics and camping crates.
[*] [b]Cybertruck Roof Racks[/b]: all three types are equally likely; loot respawn adds Baskets only.
[*] [b]The other five racks[/b]: all five are equally likely; loot respawn adds Model X Hitch Racks only.
[/list]
=== 🧰 With other mods
[h3]Vehicle Manager[/h3]
{{img:19-vm-menu-en.jpg}}
[list]
[*] [b]Claimed car[/b]: only Vehicle Manager's permissions count (table below). Someone who picks up the key, key card or phone key cannot unlock it or turn Sentry off.
[*] [b]Unclaimed car[/b]: this mod's rules apply; carry the key and you can use it.
[*] [b]Exception[/b]: walking away with the phone key locks the car whatever your permissions are.
[*] [b]Vehicle Manager menu[/b]: while you carry a phone key paired with the Tesla, its Vehicle Manager menu adds Open Tesla App.
[*] [b]Cars in the app[/b]: cars you claimed or that are shared with you are listed in the app too; see The Tesla app.
[/list]
{{img:20-vm-app-en.jpg}}
[table]
[tr][th]Action[/th][th]Vehicle Manager permission[/th][/tr]
[tr][td]Key card tap, app lock / unlock / Lock Sound, flash, honk, Sentry on / off, app falcon wing doors, the Cybercab's doors and the soft top, the Roadster Rocket's app Wing, dashboard doors other than your own / soft top / rear wing, Camp Mode, Bioweapon Defense Mode[/td][td]Ride[/td][/tr]
[tr][td]App or dashboard liftgate / trunk / tonneau cover, and unlocking them together from inside or via phone key[/td][td]Trunk[/td][/tr]
[tr][td]Switching the Car Fridge (right-click outside the car, or V → Tesla Controls); taking things from or putting things in a Roof Rack, Roof Basket, Roof Box, Hitch Rack or Luggage Rack, or the cargo box of a Semi trailer[/td][td]Trunk[/td][/tr]
[tr][td]App or dashboard frunk / hood, and unlocking the hood together from inside or via phone key[/td][td]Repair or Salvage[/td][/tr]
[tr][td]Taking off Protection, the Car Fridge or a rack[/td][td]Salvage[/td][/tr]
[tr][td]Plugging in or unplugging, the charge card, picking up or rotating a charger with the car plugged in; charging, Powershare, bed outlets and the discharge limit in the app[/td][td]Fuel (charger owners have exceptions; see the FAQ Someone else's car is plugged into my charger. What now?)[/td][/tr]
[tr][td]App location and status, and Summon (without it no app button works, and the right-click Summon is off)[/td][td]Location[/td][/tr]
[tr][td]App Summon, Chill, thrusters (the four moves from the driver's seat and the app stunts)[/td][td]Drive[/td][/tr]
[tr][td]Setting up a new phone key without the key card[/td][td]Owner (cannot be shared; Virtual key for owners must be on)[/td][/tr]
[/table]
[h3]Minidoracat MiniMap[/h3]
{{img:21-minimap-nav-en.jpg}}
[list]
[*] [b]Car markers[/b]: the minimap and its world map show every Tesla on your phone (where the app last saw it); a marker fades after 10 minutes without a look in the app.
[*] [b]Navigate to Car[/b]: on the app's Location page, sets the minimap's destination to your car.
[*] [b]No double markers[/b]: a car Vehicle Manager already draws is not drawn again.
[/list]
[h3]Minidoracat MiniMap - AutoDrive[/h3]
{{img:01c-fsd-hud-en.jpg}}
[list]
[*] [b]Summon[/b]: the empty car drives itself to you; see Summon.
[*] [b]FSD view[/b]: while the car drives itself, the card draws its route and the cars and zombies around it. When you drive, it still shows what is ahead.
[*] [b]Dashboard spot[/b]: AutoDrive's cards sit above the Tesla dashboard by themselves.
[/list]
[h3]Project Viewpoint (3D view)[/h3]
{{img:31-viewpoint-en.jpg}}
[list]
[*] [b]Cabin details[/b]: all ten cars and every seat have them, with seats, a steering wheel, the centre screen, air vents and the rear-view mirror to look at (the Cybercab has no steering wheel).
[*] [b]Only the car you sit in[/b]: other cars show a dark grey cabin.
[*] [b]Nothing changes without it[/b]: players without Project Viewpoint get the same picture and performance.
[*] [b]Can vanish for a moment in multiplayer[/b]: when a part on the car you sit in is installed, removed or repaired, the details disappear and come back within one game minute.
[*] [b]No charge cable[/b]: the 3D view does not draw the charge cable. Switch back to the vanilla view to see it.
[/list]
[h3]Project Crossed[/h3]
[list]
[*] [b]The kit takes the hits first[/b]: when the infected smash a car window, the kit's condition goes first and the glass breaks once it is used up. Single-player only; multiplayer is as before.
[*] [b]How much longer you last[/b]: with three armed infected around a locked Model Y, you are dragged out after about 6.5 seconds with no kit, about 18 with the Reinforcement Kit and about 27 with the Bull Bar Kit.
[*] [b]Lock the doors when you get in[/b]: they simply open an unlocked door, and no kit stops that. The padlock at the top right of the dashboard locks them all.
[/list]
=== 🧰 Power mods and livery packs
[h3]Plysken Solar Revolution (solar)[/h3]
[list]
[*] [b]A battery bank works like a generator[/b]: a bank that is on and still has charge powers Wall Connectors and Superchargers in its range (wherever lamps light up).
[*] [b]Plugged straight in[/b]: a Mobile Connector or Supercharger within 2 tiles of the bank, on the same floor, has power.
[*] [b]It takes the bank's charge, not fuel[/b]: about 83 Ah per kWh, for charging and for the car's own loads while plugged in. PSR's consumption multiplier and this mod's Charging fuel multiplier scale it (0 = free), and banks on one network share the cost.
[*] [b]A plugged-in car can drain the bank[/b]: charging keeps nothing back for the house, so it goes dark at night. To keep power for the house, lower the target or unplug.
[*] [b]Bank empty[/b]: leave the car plugged in. Once the bank has power again, open the charging card to resume, or wait: it resumes by itself (up to one in-game hour while both the car and charger are loaded). The time without power is not billed.
[*] [b]While its backup generator runs[/b]: that bank powers no charger, and chargers within range of the generator run on its fuel instead. Ones farther away have no power, even with the house lit.
[*] [b]Another bank on the same network[/b]: a charger powered by it still shares the cost across the whole network.
[/list]
[h3]Immersive Solar Arrays [B42 MP] (solar)[/h3]
[list]
[*] [b]Same rules as PSR above[/b]: the same range, the same 2 tiles, the same draining, the same pause when empty and resuming by itself, and the same switch to the generator's fuel while its backup generator runs.
[*] [b]What differs[/b]: about 83 Ah per kWh, scaled only by this mod's Charging fuel multiplier (0 = free), and each bank pays for itself.
[*] [b]Only this version[/b]: the other ISA versions on the Workshop fail to load or cannot make batteries on the current game version. Their banks still run chargers on generator fuel.
[/list]
[h3]Live Wire (off-grid power)[/h3]
[list]
[*] [b]Charge inside an inverter's area[/b]: while an inverter is on and has power, Wall Connectors and Superchargers on the house wiring in its area, and Mobile Connectors indoors, have power.
[*] [b]Outdoor chargers[/b]: wire them straight to the inverter with Live Wire's own wiring (Electrical 3 and electric wire).
[*] [b]It uses Live Wire's power, not fuel[/b]: it comes out of its batteries and production, and this mod's Charging fuel multiplier applies too (0 = free).
[*] [b]Which power comes first[/b]: the grid when it is on, else Live Wire, then a generator.
[*] [b]Live Wire's backup generator[/b]: chargers never burn its fuel directly. While Live Wire has no power (say the backup is set to manual and off), chargers next to that generator have none either.
[*] [b]Slower than the grid[/b]: up to 80% of the network's capacity, less what your other appliances draw. About 1.2 kW on one inverter, 3.6 kW on an inverter cabinet.
[*] [b]Turning on another appliance[/b]: charging slows down within 10 in-game minutes. A big load all at once (more than the roughly 20% left over, water pumps included) can still trip the inverter.
[*] [b]After a trip[/b]: switch the extra load off before you reset it. Charging resumes within one in-game hour.
[*] [b]Several cars at once[/b]: the first plugged in comes first, the next gets what is left. With nothing left it waits until the first is full or unplugged.
[*] [b]Not enough power[/b]: with the batteries empty or no headroom left, charging pauses and the charging card says there is no power. It resumes by itself within 10 in-game minutes once there is.
[*] [b]Unplug or press Stop before a long trip away[/b]: once the area is unloaded, Live Wire keeps drawing the last power level, even after the car is full, until you come back and it settles.
[/list]
[h3]Livery packs[/h3]
[list]
[*] [b]What they are[/b]: separate mods that add special looks to these cars (police, taxi, camouflage, a company fleet). The author's own pack: [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3853850244]Minidoracat Tesla Liveries[/url].
[*] [b]They drive like the factory cars[/b]: each livery is its own car, with the same driving, charging, locking and Tesla app. The app shows the livery's name.
[*] [b]⚠️ Do not remove a pack from a running save[/b]: that pack's cars turn into other random cars and what was in the front trunk is lost. Putting the pack back does not bring them back.
[*] [b]Light bar[/b]: every car but the two Roadsters can carry one on the roof, red and blue, all red or all blue. Its lights and siren work from the V radial menu like a vanilla police car's. With a Bull Bar Kit that has a Roof Basket, or the Cybercab Roof Rack, the bar moves up on top of it.
[*] [b]Push bar[/b]: a Cybertruck, Model 3, Model Y or Model X livery can carry one on the front, for looks only. The Bull Bar Kit replaces it while fitted.
[*] [b]Taxi sign[/b]: a Model 3 livery can carry a yellow TAXI sign on the roof that lights with the headlights, instead of the light bar.
[*] [b]The pack's own parts[/b]: a pack can also bring parts it made itself (a rear wing, a roof LED bar); lamp faces on them light up with the headlights. If the pack supports it, parts that overlap the Bull Bar Kit or a rack hide themselves while it is fitted.
[*] [b]Semi and trailer liveries[/b]: they park in long parking lots alongside the factory ones, at the share the pack sets.
[*] [b]Make your own[/b]: draw five flat pictures of the car and the web tool builds the mod. [url=https://github.com/Minidoracat/MinidoracatTeslaFor42/blob/main/docs/livery/README.md]How to make one[/url]
[/list]
=== ⚙️ Sandbox options and defaults
On the Tesla Collection page of the sandbox settings.
[table]
[tr][th]Option[/th][th]Default[/th][th]Range[/th][th]What it does[/th][/tr]
[tr][td]Range multiplier[/td][td]1.0[/td][td]0.25–10.0[/td][td]How far a full battery drives; 1.0 = as far as a full tank in a vanilla car of the same class; vanilla Gas Consumption scales it too[/td][/tr]
[tr][td]Battery wear multiplier[/td][td]1.0[/td][td]0–10.0[/td][td]How fast energy use wears High Voltage Battery condition; 1.0 = 1% per full factory charge used plus one extra on hitting 0, stopping at 1%; 0 = no electrical wear[/td][/tr]
[tr][td]Battery condition capacity loss[/td][td]0.5[/td][td]0–1.0[/td][td]Share of capacity lost at 1% condition; 0.5 = 75% capacity at 50% condition and about 50% at 1%; 1 = direct 1:1 scaling; 0 = condition does not affect capacity (0% still cannot be used)[/td][/tr]
[tr][td]Charging speed multiplier[/td][td]1.0[/td][td]0.1–10.0[/td][td]1.0 = official charger power (Wall Connector 11.5 kW, Mobile Connector 7.6 kW, Supercharger up to 250 kW, 325 kW for the Cybertruck, 152 kW for the Cybercab, 500 kW for the Roadster Rocket and 1,200 kW for the Semi; the Roadster at most 16.8 kW from any charger); the Cybertruck's Powershare 11.5 kW and bed outlet 9.6 kW limits and the Roadster's 16.8 kW scale with it too[/td][/tr]
[tr][td]Charging fuel multiplier[/td][td]1.0[/td][td]0–10.0[/td][td]Generator fuel a Tesla burns, charging and the car's own loads while plugged in; 1.0 = about one full tank (10 litres) per 78.4 kWh, a Model Y from empty to full, at the default Generator Fuel Consumption; 0 = no fuel[/td][/tr]
[tr][td]Camp Mode battery limit[/td][td]20[/td][td]10–20 (%)[/td][td]Below this charge Camp Mode cannot turn on, and while camping it turns off; no limit on a powered charger[/td][/tr]
[tr][td]App Bluetooth range after power cut (tiles)[/td][td]50[/td][td]0–64[/td][td]After the power goes out the app reaches the car within this many tiles only (1 tile = 1 m), Summon included; no limit while the grid is up; 0 = no link after the power cut[/td][/tr]
[tr][td]Semi and trailer spawn chance[/td][td]1.5[/td][td]0–100 (%)[/td][td]Rolled once per long parking lot: the chance of a parked Semi; the 53 ft trailer is rolled separately at twice this chance, and the two are never hitched; 0 = no Semi and no trailers of any kind[/td][/tr]
[tr][td]Other Semi trailers spawn chance[/td][td]1.5[/td][td]0–100 (%)[/td][td]The 28 ft trailer and the 40 ft container are each rolled once per long parking lot; 0 = neither[/td][/tr]
[tr][td]Roadster thrusters[/td][td]On[/td][td]On / off[/td][td]The Roadster Rocket's kickflip, backflip, boost, flight and the automatic soft landing; off, none of them work (neither from the driver's seat nor the app), and the car still drives[/td][/tr]
[tr][td]Thruster flight time (seconds)[/td][td]8[/td][td]2–120[/td][td]A full air tank lasts this many seconds of flight[/td][/tr]
[tr][td]Unlimited flight[/td][td]Off[/td][td]On / off[/td][td]On, flying uses no air and lasts until you land; kickflip, backflip, boost and the soft landing still use air[/td][/tr]
[tr][td]Thruster tank refill time (game minutes)[/td][td]30[/td][td]1–1440[/td][td]How long an empty air tank takes to fill[/td][/tr]
[tr][td]Thruster tank refill energy (kWh)[/td][td]40[/td][td]0–150[/td][td]Energy a full refill takes from the High Voltage Battery; it uses only the charge above 5%, even while plugged in; 0 = refilling is free and ignores the charge[/td][/tr]
[/table]
Options elsewhere that also affect Teslas:
[table]
[tr][th]Option[/th][th]Where[/th][th]Effect[/th][/tr]
[tr][td]Summon range (tiles), default 64[/td][td]AutoDrive sandbox[/td][td]How far the app's Summon reaches; 0 turns Summon off[/td][/tr]
[tr][td]Auto-drive requires an Autopilot Module, default on[/td][td]AutoDrive sandbox[/td][td]Off: self-driving and Summon work without the module[/td][/tr]
[tr][td]Navigation requires a GPS Navigator, default off[/td][td]AutoDrive sandbox[/td][td]On: Summon's Come to me and Pick a spot need GPS; see Summon[/td][/tr]
[tr][td]Virtual key for owners, default on[/td][td]Vehicle Manager sandbox[/td][td]Off: claimed cars unlock and start by the vanilla key rules, and an owner without the key card cannot set up a new phone key[/td][/tr]
[tr][td]Gas Consumption[/td][td]Vanilla sandbox[/td][td]Multiplies the charge driving and Summon use (Range multiplier divides it): 2 = half the range, 0 = driving uses no charge; climate, Camp Mode and Sentry use the same as before[/td][/tr]
[tr][td]Generator Fuel Consumption[/td][td]Vanilla sandbox[/td][td]Multiplies with Charging fuel multiplier: how much generator fuel charging and the car's own loads burn[/td][/tr]
[tr][td]Electricity Shutoff[/td][td]Vanilla sandbox[/td][td]Once the grid is down, the app works over Bluetooth only (App Bluetooth range after power cut, 50 m by default)[/td][/tr]
[tr][td]SpeedLimit, default 70[/td][td]Multiplayer server settings[/td][td]Teslas, like vanilla cars, cannot go faster[/td][/tr]
[/table]
=== ⚠️ Known limitations
[list]
[*] [b]No grid in player-built houses[/b]: they do not count as rooms, so a Wall Connector or Mobile Connector inside needs a generator or a supported power mod (see Power mods and livery packs).
[*] [b]Sentry only sees the vanilla tow hitch[/b]: other mods' ways of hauling a car off (lifting it onto a flatbed, for one) do not set it off.
[*] [b]The Cybertruck's roof lights[/b]: the strip itself does not glow; what lights up is the ground ahead of and around the truck. At high speed the ring trails slightly behind the truck.
[*] [b]Model X Hitch Rack[/b]: parked with its back against a wall, the rack pokes into the wall. It is only a visual thing.
[*] [b]Powershare's reach[/b]: it follows the vanilla generator sandbox settings and cannot be set apart for the Cybertruck.
[*] [b]Double notices[/b]: with Vehicle Manager, one event may bring both its parking guard notice and a Sentry notice.
[*] [b]Summon[/b]:
[list]
[*] The pick page has a fixed zoom; a pin close to the car overlaps the car and player markers
[*] In split screen on a multiplayer server, only the first player can summon
[*] Players who come within 120 tiles after a summon started do not hear that summon
[/list]
[*] [b]Multiplayer accounts[/b]:
[list]
[*] Before upgrading an older server, stop it and back up the world and private records
[*] Sentry, Camp and offline alerts go by the main player's login name (case-sensitive), not the Steam account
[*] Split-screen players 2–4 do not get the main player's owner alerts, and have no charger ownership or admin rights. Physical keys, pairing with a key card and moving an unplugged charger still work
[*] On a claimed car, only the main player with the corresponding Vehicle Manager permission can use app controls, Sentry, Camp, plug in or pair without a key card
[*] Changing the login name on the same character suspends its account privileges until a respawn or reconnect checks again
[*] Keep the original login name and do not give it to anyone else: the mod cannot tell a recreated account with the same name apart, nor identify the original user in every respawn or player-hosted game
[/list]
[*] [b]The Semi and its trailers[/b]:
[list]
[*] With cargo in the 53 ft trailer, braking hard from about 105 km/h now and then swings the trailer out, but it does not come loose or roll over. A full stop from 60 km/h sways it 2° at most
[*] A loaded 53 ft trailer or 40 ft container left on a slope with its front end pointing downhill creeps down, about half a tile a minute. Leave it on level ground if it will stay a while
[*] Parked on a slope with the Semi and its trailer at an angle, the Semi slowly turns once you get out, a few degrees a minute. Straighten the two before you stop and get out
[*] Hitting something like a roadblock while towing can unhitch the trailer at that moment; hitch it again
[*] Sentry does not report anyone taking things from the towed trailer's storage
[*] With the view under a gas station canopy, the part of the trailer under the canopy is not drawn
[*] Pressing V on the other side of a wall, near the fifth wheel of a Semi with its trailer hitched, opens the Semi's radial menu
[/list]
[*] [b]Thrusters (Roadster Rocket)[/b]:
[list]
[*] Holding Space all through take-off sometimes keeps it from taking off (no air is used); let go and try again
[*] A pay phone and the like stops a flying car and slows it right down
[*] Flying into the edge of a building's roof can push the car up
[*] Landing on something low beside a house can leave the car resting at a tilt
[*] With less than a third of a tank, a fall from high up gets no automatic soft landing
[*] Multiplayer: when the player at the controls (the driver, or whoever called an app stunt) drops out mid-air, the car first hangs in the air (how long depends on the move; about 22 seconds in tests of an app stunt), then the nearest player within 70 tiles lands it. With nobody near, it stays up until someone comes close
[*] Multiplayer: an app stunt called just after someone else started the car remotely may switch the motor off when the stunt ends
[/list]
[*] [b]One console line[/b]: in multiplayer the driver's console gets a container already has id line on each start. It is vanilla (normal cars too), and no key is duplicated or lost.
[/list]
=== ❓ FAQ: keys, summon and permissions
[h3]Where do I find a phone?[/h3]
[list]
[*] Electronics stores are the best place, and a newly spawned Tesla may have one in its glove box. For the rest, see Key card and phone key.
[/list]
[h3]I lost my key card. What now?[/h3]
{{img:18-hotwire-pair-en.jpg}}
[list]
[*] [b]You have a phone key[/b]: it is your spare key. Unlocking, starting and the app all still work.
[*] [b]Without Vehicle Manager[/b]: hotwire it like a vanilla car. Sit in the hotwired car and set up a new phone as the phone key, and the app and Summon work again.
[*] [b]The car is claimed in Vehicle Manager[/b]: no key needed. The Ride permission opens the doors and Drive starts the car. The owner can also sit in it and set up a new phone; shared players still need the card.
[*] [b]Virtual key for owners is off in the sandbox[/b]: the line above does not apply. Unlocking and starting follow the vanilla key rules, and even the owner needs the card to set up a new phone.
[*] [b]Vehicle Manager installed, car not claimed[/b]: with both the card and the phone lost, you cannot pair a new phone, not even by hotwiring.
[*] [b]Admins[/b]: get a key from the mechanics window's cheat options.
[/list]
[h3]Does the key card protect my car?[/h3]
[list]
[*] No. Key cards and phone keys work like vanilla keys: whoever holds them can drive. To protect the car, claim it with Vehicle Manager.
[/list]
[h3]What can I do without the key?[/h3]
{{img:17-locked-menu-en.jpg}}
Without Vehicle Manager, or with it on a car nobody has claimed:
[list]
[*] [b]Car unlocked[/b]: plug in or unplug the charge cable, set the target or stop charging on the charge card, and pick up or rotate a charger the car is plugged into.
[*] [b]Car locked[/b]: all of that is grey and says The car is locked: you need this car's key. Any one of these is enough: the key on you, the key in the ignition, a hotwired car, or the vanilla sandbox option Easy Use.
[*] [b]Vehicle Mechanics on a locked car[/b]: it does not open. Your character walks to the front, stops, and The hood is locked shows overhead.
[*] [b]After hotwiring[/b]: it counts as the key in the ignition, so you can plug in, unplug and use the charge card whether it is locked or not, and turn on Camp Mode while sitting in it. Without Vehicle Manager you can also set up a phone as its phone key.
[*] [b]Hotwiring does not turn Sentry off[/b]: a stranger's hotwire still sounds the alarm and tells whoever armed it. Without Vehicle Manager, though, they can set up a phone key in the hotwired car, which is like carrying its key and can turn Sentry off. For real theft protection use Vehicle Manager.
[/list]
On a car claimed in Vehicle Manager: only its permissions count, locked or not, hotwired or not. All the charging actions above need Fuel.
[h3]Someone else's car is plugged into my charger. What now?[/h3]
[list]
[*] [b]Who owns a charger[/b]: whoever placed it, and the owner and members of the safehouse it stands in.
[*] [b]Chargers nobody owns[/b]: a gas station's posts and any charger with no record of who placed it go by the car's permissions alone.
[*] [b]The owner can[/b]: unplug the cable, press Stop on the charge card, and pick up or rotate the charger, whether that car is locked or not, with or without Vehicle Manager.
[*] [b]The owner cannot[/b]: plug in a car they have no right to, change that car's target, resume its charging, or control it in the app.
[/list]
[h3]What does Summon need?[/h3]
[list]
[*] AutoDrive, MiniMap and Minidoracat UI Library, an Autopilot Module in the car (required by default), and this car's phone key on you. For the range and when it does not work, see Summon.
[/list]
[h3]With Vehicle Manager, who decides permissions?[/h3]
[list]
[*] A claimed car goes by Vehicle Manager alone; for the permission each action needs, see the table in With other mods. For an unclaimed one, see What can I do without the key? above.
[/list]
=== ❓ FAQ: charging, the app and removal
[h3]Why does the charger have no power?[/h3]
{{img:16-mobile-nopower-en.jpg}}
[list]
[*] [b]Check the charge card first[/b]: it shows the current source. Right-clicking a Mobile Connector or Supercharger without power shows a red line saying so.
[*] [b]Wall Connector, grid still up[/b]: its square or one next to it must be inside a house.
[*] [b]Wall Connector, after the power cut[/b]: a running, fuelled generator nearby (the vanilla generator range).
[*] [b]Mobile Connector[/b]: indoors where there is power, or within 2 tiles of a running, fuelled generator (also when the server turns off Generator Working in Exterior). Outdoors, being in a generator's range alone is not enough.
[*] [b]Supercharger[/b]: it has power outdoors while the grid is up. After the power cut it needs to be within a generator's range. If the server turns off Generator Working in Exterior, it needs a running, fuelled generator within 2 tiles on the same floor.
[*] [b]With Live Wire or a solar mod[/b]: see Power mods and livery packs.
[/list]
[h3]Why won't it drive while plugged in?[/h3]
[list]
[*] It stays in P while the cable is in. Unplug it and drive away.
[/list]
[h3]The Cybercab won't plug in at a Supercharger?[/h3]
[list]
[*] Its charge port is at the back, so parked nose-in the menu says The cable does not reach the car. Reverse into the stall with the tail to the post and it plugs in.
[/list]
[h3]The app buttons are grey, or it only shows the last record?[/h3]
[list]
[*] After the power cut you must be within 50 m of the car. While the grid is up, it means the car is too far away for the game to load. See Connection under The Tesla app.
[*] On a car claimed in Vehicle Manager, no button works without the Location permission, and buttons you have no permission for do not work either.
[/list]
[h3]Why won't the thrusters work?[/h3]
[list]
[*] Only the Roadster Rocket has them.
[*] From the driver's seat: the car must be started, except for landing.
[*] App stunts: get out first, and the car starts itself.
[*] The most common reasons are not enough air (wait for the refill), something in the way ahead or overhead (move somewhere open) and the charge cable plugged in.
[*] A greyed-out move in the radial has the reason underneath; see the refusal table in the Thrusters section.
[*] The server may have turned off Roadster thrusters in the sandbox.
[/list]
[h3]I added the mod mid-save and see no Teslas, phones or Superchargers?[/h3]
[list]
[*] [b]Teslas[/b]: they appear only in areas loaded for the first time after you added the mod, so go somewhere new.
[*] [b]Phones[/b]: only in containers nobody has searched yet.
[*] [b]The Semi and its trailers[/b]: parking lots you already visited get them too, once. After you update an existing save, the 28 ft trailer and the 40 ft container are added to the lots you already visited; the Semi and the 53 ft trailer are not added again.
[*] [b]Gas station Superchargers[/b]: only stations with enough clear space beside them get any, and stations you already visited get theirs the next time they load. Some stations have none, so try another one, or make your own at Electrical 6.
[/list]
[h3]What should I do before removing this mod?[/h3]
Do these three things first, in singleplayer and multiplayer alike:
[olist]
[*] Turn off every Cybertruck's Powershare.
[*] Unplug the cables and pick up the chargers.
[*] Move everything you want to keep out of the vehicles: Front and Rear Trunks, Cargo Beds, seats, glove boxes, Car Fridges, Roof Racks, Roof Baskets, Roof Boxes, Hitch Racks, Luggage Racks and the Semi trailers' cargo compartments.
[/olist]
[list]
[*] [b]Single player[/b]: back up the save, remove this mod from that save's mod list, then load it.
[*] [b]Server admins[/b]:
[olist]
[*] Tell players to do the three things above first. The picked-up chargers vanish later too, but no blank object is left on the square.
[*] Shut the server down and back up the whole save folder Zomboid/Saves/Multiplayer/<server name>/.
[*] In the server settings file Zomboid/Server/<server name>.ini, remove MinidoracatTeslaFor42 from Mods= and this mod's Workshop ID from WorkshopItems=.
[*] Start the server. The server console shows extra lines such as cannot create item and item == null, skipped bytes for the dropped Tesla items, which are not errors.
[/olist]
[/list]
What happens after removal:
[list]
[*] [b]There is no undo[/b]: once the save is loaded without this mod and saved, the changes below stay in it, even if you add the mod back.
[*] [b]Items vanish[/b]: key cards, phones, phone keys, drive unit parts, chargers not yet placed and upgrades not yet fitted, in inventories, containers and cars alike. An offline player loses theirs the next time they log in.
[*] [b]Vanilla items[/b]: not removed in their own right, but those stored in a Tesla or trailer can still be lost, as the lines below explain.
[*] [b]Teslas become other vehicles[/b]: each car stays on its spot facing the same way, but its type is picked at random from every vehicle with wheels, vanilla, wrecked or from other mods. The Semi and its trailers each become a separate vehicle and are no longer hitched.
[*] [b]The replacement car has no gas tank, no fuel and no key[/b]: treat it like a car whose key was lost.
[*] [b]The replacement car keeps the Tesla's pulling power[/b]: not its own type's, though its top speed is. An admin's full vehicle repair sets it back to the new type's.
[*] [b]Things in the Front Trunk and the Semi trailers' cargo compartments[/b]: always lost.
[*] [b]Things in the Rear Trunk, seats and glove box[/b]: kept if somebody opened that slot before and the new type has the same one. A slot nobody ever opened is emptied and refilled with the new type's random loot, and one the new type lacks is lost.
[*] [b]Upgrades fitted to the car[/b]: lost, together with the food in the Car Fridge and whatever is on a rack or in the Roof Basket.
[*] [b]Placed chargers[/b]: all three kinds (the gas stations' too) turn into invisible objects that cannot be picked up and stay on that square without blocking it. A plugged cable disappears too.
[*] [b]A Cybertruck's Powershare[/b]: one left on stays as a vanilla generator (it makes noise and draws zombies) until its fuel runs out, 30 days at most.
[*] [b]The server's Tesla data[/b]: gos_MinidoracatTeslaApp.bin and gos_MinidoracatTeslaCharger.bin in the save folder are harmless to leave there.
[/list]
=== 💬 Reporting issues
[list]
[*] [b][url=https://github.com/Minidoracat/MinidoracatTeslaFor42/issues]GitHub Issues[/url][/b]
[*] [b][url=https://discord.gg/Gur2V67]Discord[/url][/b]: please include
[list]
[*] Game mode (singleplayer / multiplayer)
[*] What happened and the steps to reproduce it
[*] Error messages (if any)
[/list]
[*] [b]Translation issues[/b]: please report them the same way.
[/list]
