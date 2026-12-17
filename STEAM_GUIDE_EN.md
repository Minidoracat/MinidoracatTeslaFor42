<!-- 指南網址：https://steamcommunity.com/sharedfiles/filedetails/?id=3829449879 -->
<!-- Steam guide source (English). The full description lives in this guide; the Workshop page only has a summary. Format and sync: pz-family-docs/release.md "完整說明：Steam 指南" -->
<!-- 標題：📖 Minidoracat Tesla Collection Mod Guide: Cars, Charging, Keys and the App -->
<!-- 摘要：A picture guide to Minidoracat Tesla Collection: the Model Y and Model 3 Performance, the Model Y L (six seats), the Model S and Model X Plaid (falcon wing doors and six seats), the first-generation Roadster 2.5 Sport (soft top), the Roadster Rocket (one seat, a rear wing and thrusters: kickflip, backflip, boost and flight), the Cybertruck Cyberbeast (cargo bed, Powershare home backup and the bed outlets), the Cybercab (a two-seat robotaxi: doors that swing up, no steering wheel, the charge port at the back), the Tesla Semi (an electric semi truck: a centre driver's seat, 1,200 kW Supercharging and a 53 ft box trailer to hitch), the battery and towing, the Wall Connector, the Mobile Connector and the V4 Superchargers at gas stations, the Tesla-style dashboard, key cards and phone keys, the Tesla app and Summon, Sentry and Camp Mode, Bioweapon Defense Mode and Chill, drive unit parts, upgrades (the Car Fridge and protection kits), and how it works with Vehicle Manager, the MiniMap, AutoDrive and Project Viewpoint, plus the sandbox options. -->
<!-- Screenshots: docs/screenshots/steam/en/, shot by guide-shots-sp in the family repo's e2e/MinidoracatTeslaFor42 (at 1920×1080 crop 04 to (656,477,1264,1080) and 14 to (450,210,1450,1080); use guide-mods-sp gm-map-3 (1078,463,1916,1050) for 21, gm-sum-3 (370,42,1560,992) for 22, and gc-outlet (80,48,1510,1000) for 26; 05, 29 and 49 now use controls-sp: wheel-summary, wheel-hepa and wheel-rocket (--define rocket=1 for 49). Crop 05 to (520,271,1400,1080) to include the dashboard. Crop 29 and 49 to WHEEL with 20 px padding and double 29. Save all three with guide-shots-sp/make_jpg.py save(). Chill only: --define part=feat; Cybertruck shots: guide-ct-sp; Model S / X: guide-sx-sp; Model Y L shots (33, 34): guide-yl-sp; Roadster shots (35, 36): guide-rd-sp (one CH run, same pictures as zh; 35 is four cars facing S at zoom 1.0 cropped (210,622,1710,967), 36 is one Radiant Red car with the soft top closed and stowed at zoom 0.5, each cropped (284,320,854,880), side by side with a 16 px gap); Cybercab shots (37, 38, 39): guide-cc-sp (one CH run, same pictures as zh; 37 is gcc-line-075, the left car facing S and the right one facing N at zoom 0.75 cropped (330,340,1590,710); 38 is one car facing S at zoom 0.5, gcc-doors-open-050 (both doors open by the app's Doors button) beside gcc-doors-trunk-050 (doors shut, trunk lid open), each cropped (220,260,935,820), side by side with a 16 px gap; 39 is gcc-charge-050, the car facing W with its tail plugged into a V4 Supercharger at zoom 0.5 cropped (150,320,1110,800)); Cybercab with two riders (40): seated2-mp with --clients 3 --define cam=1 (multiplayer, two accounts in one car, both doors open, a third client as the camera so no name or seat number is drawn), JPG made by the make_jpg.py in its folder (cam-seated2-open-SW beside cam-seated2-open-SE, each a 715x560 box around the car's screen position, 16 px gap, same picture as zh); Summon shots: phone-summon-sp; FSD: fsd-shot-sp (crop 01b from 1920×1080 at (240,40,1580,1080); 01c is 01b cropped (350,490,1090,1040), not used in the guide, referenced by the Workshop description: re-crop it when 01b is reshot and update the image URL in the description, see release.md); With other mods: guide-mods-sp; Project Viewpoint (31): vp-detail-sp run with --no-debug --define cars=Model3,ModelY,ModelS,ModelX,Cybertruck --define fast=1 (needs ZombieBuddy and Viewpoint), vd-first-ModelS-driver cropped (25,40,1605,1080), same picture as zh (the EN JPEG carries the comment Minidoracat Tesla guide (en): Steam refuses byte-identical zh and en files); V4 Supercharger (32): supercharger-sp's sc-EN-card / sc-CH-card, cropped (480,120,1480,990); Semi shots (41, 42, 43): guide-semi-sp, JPGs made by the make_jpg.py in its folder (41 is gsm-truck-side-125 from the CH run, the Semi with its trailer beside a Model Y for scale, zoom 1.25 cropped (400,0,1540,800), same picture as zh; 42 is gsm-hitch-075, the hitch radial opened with V from beside the fifth wheel, zoom 0.75 cropped (280,70,1350,790), one CH and one EN run; 43 needs its own run with --define only=charge, because charging after the whole run is already past the 1,200 kW stretch: gsm-charge-075, the tractor alone plugged into a V4 Supercharger, zoom 0.75 cropped (140,100,1230,970), one CH and one EN run); Upgrade shots (44, 45, 46): guide-upg-sp, one CH run and one EN run (EN with --define parts=a,c), hover.py running for both, JPGs made by the make_jpg.py in its folder (44 is gu-CH/EN-mech-armor, a Model Y with the Bull Bar Kit and the Car Fridge fitted, the mechanics window scrolled to the bottom with Protection selected, the window alone cropped (550,230,1370,850), one CH and one EN run; 45 is gu-CH-line3-075 from the CH run, a Model 3, Model X and Cybertruck facing S with the Bull Bar Kit, zoom 0.75 cropped (150,290,1770,700), same picture as zh; 46 is gu-CH/EN-fridge-100, standing at the back with the liftgate open, the loot pane on the fridge and the outside right-click menu's Car Fridge submenu open (Cool ticked); the passenger doors must be locked for Enable Sentry Mode to be white; zoom 1.0 cropped (586,0,1610,854), one CH and one EN run; to reshoot 46 alone, run both with --define parts=c and give make_jpg.py --only 46-upg-fridge); Roadster Rocket and thruster shots (47-52): r2ui-sp, its driver r2ui_drv.py run once for CH and once for EN (--lang CH / EN --font 1 --no-debug --define lang=ch / en --define parts=guide,radial,fly), JPGs made by the make_jpg.py in its folder (--run <collect> --lang ch / en, one CH and one EN run): 47 is g47-car-050, the car 4 tiles north of guide-shots-sp's yard wall connector facing E at zoom 0.5, the player screen-right, cropped (170,330,900,880); 48 is g48-wing-050 in the same spot, plugged in, both doors opened by the app, the wing up by itself, the same crop; 51 is g51-deny, a near-empty tank greying Kickflip with the reason, cropped (640,300,1280,780); 50 is g50-fly, flying over that street with both doors shut at zoom 0.75 cropped (560,330,1360,1080), altitude, air and remaining seconds on the dashboard; 52 is g52-flip-c, last in the guide part after unplugging (the kickflip slides the car out of the cable's reach): the empty car's kickflip from the app, shot about 1.7 s in with the car upside down and the app open, cropped (1080,128,1900,950)) -->
=== 🚀 Quick start
[b]中文版：[/b] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3829449828]Minidoracat Tesla Collection 完整說明[/url]

Mod page (Steam Workshop):
https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237
[olist]
[*] [b]Find a car[/b]: the Model Y and Model 3 park in parking lots, and the Model Y also turns up in upscale neighbourhoods; the Model Y L turns up in both, at the Model Y's chance; the Model S, Model X, Roadster, Roadster Rocket and Cybertruck mostly turn up in upscale neighbourhoods, with a tiny chance in parking lots; the Cybercab only in parking lots; the Semi and the 53 ft trailer only in long parking lots, each parked on its own, never hitched together.
[*] [b]Get the key[/b]: a Tesla's car key turns into that car's Key Card when you pick it up.
[*] [b]Start it[/b]: sit in the driver's seat and click the power button at the top left of the dashboard (or start it the vanilla way).
[*] [b]Charge it[/b]: with Electrical 3, make a Tesla Wall Connector (Gen 3) and mount it on a powered wall, or set a Tesla Mobile Connector (Gen 3) on the floor; right-click it to plug in the charge cable. The Tesla V4 Superchargers next to gas stations fast-charge as soon as you plug in.
[*] [b]Phone key[/b]: sit in the car with the key card, right-click a Smartphone and choose Set Up as Phone Key; then right-click the phone key and choose Open Tesla App. You can also bind Open Tesla App under Options → Mods → Minidoracat Tesla Collection (unbound by default). Carry a phone key to use it. Pressing it again keeps your current car and page.
[/olist]
[list]
[*] [b]Optional mods[/b]:
[list]
[*] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3813972279]Minidoracat Vehicle Manager[/url]: vehicle claims; the Tesla keys, the app and Sentry follow its permissions
[*] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3792675881]Minidoracat MiniMap - AutoDrive[/url]: Summon in the app
[*] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3763913359]Minidoracat MiniMap[/url]: your Teslas on the minimap, navigate to your car
[*] [url=https://steamcommunity.com/sharedfiles/filedetails/?id=3809306528]Project Viewpoint[/url]: a 3D view; sitting in a Tesla shows the cabin details
[/list]
[*] [b]Singleplayer and multiplayer[/b]: both work; in multiplayer the server must enable this mod, and the server makes every decision.
[/list]
=== 🧰 The cars: Model Y and Model 3 Performance
{{img:01-cars-en.jpg}}
[list]
[*] [b]Top trims only[/b]: both are the Performance version; power, battery, badges and looks follow Tesla's own data.
[*] [b]Where they spawn[/b]: parking lots, both at the same chance; upscale neighbourhoods have the Model Y but not the Model 3.
[*] [b]Factory paints[/b]: 8 per car, one picked at random; the app's picture of the car follows the paint.
[*] [b]Performance[/b]: acceleration and top speed match the fastest vanilla sports car, grip and braking too; a full stop from 100 km/h takes about 27 tiles.
[*] [b]Real opening doors[/b]: the four doors, the liftgate (the trunk lid on the Model 3) and the hood open the way the real car's do, and other players see it.
[*] [b]See inside[/b]: the windows are clear glass: seats, dashboard and the people inside show; the glass still cracks and breaks.
[*] [b]Sound[/b]: Tesla's own recordings of the motor, the low-speed pedestrian warning and the reverse chime; much quieter than a vanilla car, so zombies hear it from much closer.
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Model Y Performance[/td][td]Stealth Grey, Pearl White, Diamond Black, Quicksilver, Ultra Red, Glacier Blue, Marine Blue, Frost Blue[/td][td]12[/td][td]85[/td][/tr]
[tr][td]Model 3 Performance[/td][td]Stealth Grey, Pearl White, Diamond Black, Quicksilver, Ultra Red, Deep Blue, Marine Blue, Frost Blue[/td][td]7[/td][td]45[/td][/tr]
[/table]
[list]
[*] [b]EV parts[/b]: the mechanics window uses Tesla's part names: High Voltage Battery, Drive Unit, Low Voltage Battery, Hood, Front Trunk, Rear Trunk. Doors, the hood, liftgate, seats and windows take vanilla parts, and Standard, Heavy-Duty and Sports ones all fit.
[*] [b]Front Trunk[/b]: open the hood first to reach what is inside. With the hood open, press E at the front of the car to close it.
[*] [b]High Voltage Battery[/b]: comes out without draining it first; the charge stays in the battery, and the Capacity shown on a removed battery is that charge in kWh, not wear. You can take one from a Tesla or craft one (next item), and it fits only the same model. Lower condition means less usable capacity (by default 50% condition keeps 75% capacity and 1% keeps about 50%), and energy drawn from the battery while driving or parked gradually wears condition down (by default 1% per full factory charge used, plus one extra full charge on hitting 0, stopping at 1%). Only crashes, gunfire or failed removal/installation can drop it to 0%; at 0% it cannot start, charge or supply power, cannot be installed or repaired, and can only be dismantled. At 1% or above you can right-click Repair in Vehicle Mechanics (or in the inventory after removing it) with Scrap Electronics or Electrical Wire, at Electrical 4 and Mechanics 5 (each level short adds 30% failure chance); each repair restores less than the last, and a failed repair never drops 1% to 0%. See Part Info in Vehicle Mechanics for live figures.
[*] [b]Crafting a High Voltage Battery[/b]: Electrical 7 and Mechanics 7 teach the recipes for all ten batteries automatically. They take vanilla Car Batteries (charged or not), Scrap Electronics, Electrical Wire, Copper Scrap, Steel Sheets and Screws, with a screwdriver, pliers and a wrench; bigger batteries take more, see the table below. You need a work surface, and the materials can lie on the floor. At 7 in both skills a craft fails 25% of the time, 5% less for each level above that across the two; a failure makes a damaged 0% battery and the materials are used up. A successful battery comes out at 70% condition at 7 in both, 5% more per level, 100% at 10 in both. A new battery is empty. A 0% battery (failed or wrecked) can be dismantled at Electrical 4 with a screwdriver and a wrench, giving back half of each material, rounded down (no Screws, and the Car Batteries come back empty).
[*] [b]Brakes[/b]: regenerative braking halves brake wear compared with a normal car.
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
[*] [b]Top trim before the end of production[/b]: both are the Plaid, built to Tesla's last official specs and owner's manuals; the mechanics window shows 1,020 hp.
[*] [b]Where they spawn[/b]: mostly in upscale neighbourhoods, at the Cybertruck's chance there (half the Model Y's); a tiny chance in parking lots too (1/150 of the Model Y's).
[*] [b]Performance[/b]: they pull harder than the Cybertruck, and the Model S has the quickest launch of them all after the Roadster Rocket; the heavier Model X launches a little slower than the Model S. Top speed, grip and braking match the other Teslas.
[*] [b]Battery[/b]: a 100 kWh High Voltage Battery; a full charge still goes as far as a full tank in a vanilla car of the same class. Empty to 90% takes about 8 hours on a Wall Connector and about 12 on a Mobile Connector (game time).
[*] [b]Paints[/b]: 8 per car, one picked at random: the last 6 US paints, plus Solid Black and Deep Blue from the Chinese market before the refresh; the app's picture of the car follows the paint.
[*] [b]Model S doors[/b]: the four doors, the powered liftgate that lifts with the rear glass (about 4 seconds) and the hood open the way the real car's do.
[*] [b]Seats[/b]: 4 in the Model S (the real car has 5; like every Tesla here, one per door); 6 in the Model X, see below.
[*] [b]Dashboard[/b]: each has its own top view, and clicking the car still opens its doors.
[*] [b]Towing[/b]: like every Tesla here, they tow trailers or other cars with the vanilla tow hitch (for the charge it uses, see Battery and range).
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Model S Plaid[/td][td]Stealth Grey, Lunar Silver, Pearl White, Ultra Red, Diamond Black, Frost Blue, Solid Black, Deep Blue[/td][td]6[/td][td]45[/td][/tr]
[tr][td]Model X Plaid[/td][td]Stealth Grey, Lunar Silver, Pearl White, Ultra Red, Diamond Black, Frost Blue, Solid Black, Deep Blue[/td][td]17[/td][td]85[/td][/tr]
[/table]
[h3]Model X falcon wing doors and six seats[/h3]
{{img:28-mx-falcon-en.jpg}}
[list]
[*] [b]Falcon wing doors[/b]: the rear doors lift up: the upper half swings up from the roof and the lower half folds out at the elbow; fully open they still fit in a one-storey garage.
[*] [b]Opening them[/b]: click the rear half of the car on the dashboard to open or close that side's falcon wing door; Falcon Wing Doors on the app's Controls page opens or closes both at once.
[*] [b]Open means open[/b]: anyone can get in while they are open, so close them before you leave.
[*] [b]Locking[/b]: locking the car locks the falcon wing doors too.
[*] [b]Six seats[/b]: 2 in front, 2 captain's chairs in the second row, 2 in the third; both rear rows get in and out through the falcon wing doors.
[*] [b]Third row[/b]: it has its own boarding spot, so you can still get in when the second row is full.
[*] [b]Interact key[/b]: at a falcon wing door the interact key (keyboard or controller) takes the second row first, the third once the second row is taken; to pick a seat, use the seat panel.
[*] [b]Waiting for the door[/b]: a falcon wing door takes a moment to rise, and your character waits for it before climbing in.
[*] [b]Part names[/b]: the mechanics window uses the owner's manual names Left Falcon Wing Door and Right Falcon Wing Door.
[/list]
=== 🧰 Model Y L
{{img:33-modelyl-en.jpg}}
[list]
[*] [b]One version only[/b]: every Model Y L in the world is the same long-range, all-wheel-drive six-seater, built to the current China version (after the October 2026 refresh); there is no Performance. The mechanics window shows 502 hp (176 kW front plus 198 kW rear).
[*] [b]Where it spawns[/b]: parking lots and upscale neighbourhoods, at the same chance as the Model Y.
[*] [b]Performance[/b]: a little heavier than the Model Y and with less thrust, it launches slower than the Model Y; top speed, grip and braking match the other Teslas.
[*] [b]Battery[/b]: an 82 kWh High Voltage Battery (Tesla does not publish it; the figure comes from China's MIIT filing); a full charge still goes as far as a full tank in a vanilla car of the same class. Empty to 90% takes about 6 hours on a Wall Connector and about 10 on a Mobile Connector (game time); a Supercharger gives up to 250 kW and takes about 38 minutes from 10% to 90%.
[*] [b]Paints[/b]: 7, one picked at random; Cosmic Silver is exclusive to the Model Y L. The app's picture of the car follows the paint, and the app calls it Model Y L.
[*] [b]Doors[/b]: four ordinary doors (no falcon wing doors), the powered liftgate and the hood open the way the real car's do.
[*] [b]Looks[/b]: about 18 cm longer than the Model Y with a wheelbase 15 cm longer and a higher rear roofline; 19" Machina 2.0 wheels (wider tyres at the rear, as on the real car), a black extended rear spoiler, a red light bar between the tail lamps, and two lines on the tailgate as on the China car: 特斯拉 above MODEL Y with three slashes.
[*] [b]Charge port[/b]: in the left tail lamp, like the Model Y.
[*] [b]Bioweapon Defense Mode[/b]: it has a HEPA filter; see Bioweapon Defense Mode and Chill.
[*] [b]Dashboard[/b]: it has its own top view, and clicking the car still opens its doors.
[*] [b]Towing[/b]: like every Tesla here, it tows trailers or other cars with the vanilla tow hitch (for the charge it uses, see Battery and range).
[*] [b]Everything else[/b]: key card, phone key, the app, Sentry, Camp Mode, Chill and Summon work as on the other Teslas.
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Model Y L[/td][td]Stealth Grey, Pearl White, Diamond Black, Ultra Red, Cosmic Silver, Glacier Blue, Marine Blue[/td][td]12[/td][td]85[/td][/tr]
[/table]
[h3]Model Y L six seats[/h3]
{{img:34-modelyl-seats-en.jpg}}
[list]
[*] [b]Six seats[/b]: 2 in front, 2 captain's chairs in the second row (with an aisle between them), 2 in the third.
[*] [b]Getting into the third row[/b]: through the rear doors; it has its own boarding spot, so you can still get in when the second row is full.
[*] [b]Interact key[/b]: at a rear door the interact key (keyboard or controller) takes a free second-row seat first, the third row once the second row is taken; to pick a seat, use the seat panel, where you can click a third-row seat directly.
[/list]
=== 🧰 Roadster (2.5 Sport)
{{img:35-roadster-en.jpg}}
[list]
[*] [b]The top first-generation car[/b]: the 2.5 Sport is the last and highest version of the first-generation Roadster (2010–2012 model years), built to the 2.5 owner's manual and the 2013 tesla.com site.
[*] [b]Where it spawns[/b]: mostly in upscale neighbourhoods, at the same chance there as the Model S, Model X and Cybertruck (half the Model Y's); a tiny chance in parking lots too (1/150 of the Model Y's).
[*] [b]Performance[/b]: about 8 seconds to 100 km/h, a little behind the Model Y and ahead of the Model Y L, the same order as the real cars; the least thrust of any Tesla here, and the lightest car too. The mechanics window shows 400 hp: the thrust is tuned for that acceleration, not taken from the manual's 288 hp.
[*] [b]Battery[/b]: a 56 kWh High Voltage Battery; a full charge still goes as far as a full tank in a vanilla car of the same class.
[*] [b]16.8 kW charging limit[/b]: the real car only charges on AC, at up to 16.8 kW; all three chargers work, but it takes no more than 16.8 kW from any of them.
[*] [b]Charging times[/b]: empty to 90% takes about 4 hours on a Wall Connector and about 7 on a Mobile Connector; a Supercharger gives a flat 16.8 kW that does not slow down as it fills, about 2 hours 40 minutes from 10% to 90% (game time). The charging card still says Supercharging, and the power stays the same.
[*] [b]Charge port[/b]: on the left rear fender (behind the door); the charge cable's plug is the Roadster's own round connector.
[*] [b]Paints[/b]: 17, from the 2013 tesla.com colour chart, one picked at random; the app's picture of the car follows the paint.
[*] [b]Looks[/b]: length, width, height, wheelbase and track from the 2.5 owner's manual; the 2.5's wide black front intake and a rear diffuser; the Sport's black forged wheels, a different size front and rear (195/50 R16 front, 225/45 R17 rear).
[*] [b]Doors[/b]: the two doors, the trunk lid and the hood open the way the real car's do.
[*] [b]Seats[/b]: 2, no rear seats.
[*] [b]Storage[/b]: the trunk holds 30; the front trunk is kept but tiny (2), since the real car has no storage under the hood.
[*] [b]No Bioweapon Defense Mode[/b]: the real car has no HEPA filter, so, like the Model 3, this switch is absent from Tesla Controls.
[*] [b]Dashboard[/b]: it has its own top view; click the car to open its doors, hood, trunk lid and soft top.
[*] [b]Everything else[/b]: key card, phone key, the app, Sentry, Camp Mode, Chill, Summon, towing and the Project Viewpoint cabin details work as on the other Teslas.
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Roadster 2.5 Sport[/td][td]Very Orange, Electric Blue, Arctic White, Thunder Gray, Jet Black, Lightning Green, Sterling Silver, Radiant Red, Glacier Blue, Twilight Blue, Brilliant Yellow, Obsidian Black, Fusion Red, Racing Green, Galactic Gray, Magma Orange, Cosmic Black[/td][td]2[/td][td]30[/td][/tr]
[/table]
[h3]The soft top: a convertible switch[/h3]
{{img:36-roadster-softtop-en.jpg}}
[list]
[*] [b]No taking it off[/b]: the soft top is a switch; stowed, it folds away behind the seats, so there is no lifting it off and into the trunk as on the real car.
[*] [b]Repairs[/b]: when damaged it can be repaired in the mechanics window, and taken off or fitted there too (the part it uses is a Trunk Lid).
[*] [b]Open or close[/b]: click the roof on the dashboard's car picture, or press Soft Top on the app's Controls page; it stows or closes in about 4 seconds.
[*] [b]Parked only[/b]: it does not open or close while the car is moving (nor does the real one).
[*] [b]Drive with the top down[/b]: a stowed soft top does not raise the dashboard's Close before driving reminder; the top view draws the roof in blue, not in the open-door warning colour.
[*] [b]Locking[/b]: closed, it locks with the car; stowed, locking the car and the walk-away lock still lock both doors, the hood and the trunk lid, and the soft top stays stowed.
[*] [b]Sentry[/b]: Sentry Mode works with the top down too.
[*] [b]Tall hats[/b]: with the top down, tall hats on seated players stay visible; with it closed, a hat that pokes through the roof is hidden as in the other Teslas.
[*] [b]Part names[/b]: the mechanics window calls them Soft Top and Trunk Lid.
[/list]
=== 🧰 Cybercab
{{img:37-cybercab-en.jpg}}
[list]
[*] [b]Tesla's robotaxi[/b]: the production Cybercab of 2026, built to Tesla's rider guide, emergency response guide and EPA data; there is only this one version.
[*] [b]Performance[/b]: about 9 seconds to 100 km/h, slower than the Model Y (about 7) and on par with a vanilla sedan (about 10); top speed matches the other Teslas. Tesla publishes no acceleration figure, so this is a feel set for the game: the mechanics window shows 380 hp, not the EPA's 219 hp.
[*] [b]Where it spawns[/b]: parking lots only, at a third of the Model Y's chance; never in upscale neighbourhoods (the real car is a fleet car, not sold to people).
[*] [b]No steering wheel[/b]: there is no steering wheel and no pedals, just a wide centre screen; you still drive it from the left seat with the keyboard or a controller.
[*] [b]Self-driving needs the module[/b]: the real car drives itself, but in the game, like every other Tesla, it needs AutoDrive's Autopilot Module installed to drive itself or be summoned.
[*] [b]Battery[/b]: a 47.6 kWh High Voltage Battery, the smallest of any Tesla here; a full charge still goes as far as a full tank in a vanilla car of the same class.
[*] [b]Charging times[/b]: empty to 90% takes about 4 hours on a Wall Connector and about 6 on a Mobile Connector; a Supercharger peaks at 152 kW (Tesla publishes no figure, so it is the Model Y's 250 kW scaled to the battery size) and slows down as it fills like the others, about 36 minutes from 10% to 90%, the same as the Model Y (game time).
[*] [b]Charge port at the back[/b]: in the rear bumper under the trunk, on the driver's side (left). Nose-in to a charger, the cable may not reach: the menu option is grey and says The cable does not reach the car. Turn the tail toward the charger.
[*] [b]Paint[/b]: gold only, with the black Cybercab wordmark low on both doors and on the trunk lid, as on the cars in service.
[*] [b]Seats and storage[/b]: 2 seats; the trunk holds 45, like the Model 3's; no front trunk.
[*] [b]No Bioweapon Defense Mode[/b]: Tesla's documents mention no HEPA filter, so this switch is absent from Tesla Controls.
[*] [b]Everything else[/b]: key card, phone key, the app, Summon, Sentry, Camp Mode, Chill, towing and the Project Viewpoint cabin details work as on the other Teslas; a new one may also come with a phone in the glove box and a Mobile Connector in the trunk.
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front Trunk[/th][th]Rear Trunk[/th][/tr]
[tr][td]Cybercab[/td][td]Gold[/td][td]None[/td][td]45[/td][/tr]
[/table]
[h3]Up-swinging doors and no front trunk[/h3]
{{img:38-cybercab-doors-en.jpg}}
[list]
[*] [b]Doors that swing up[/b]: the two doors swing up and forward; fully open, the car still fits in a one-storey garage. Your character waits for the door to swing up before climbing in.
[*] [b]The app's Doors button[/b]: the Controls page has a Doors button that opens or closes both doors at once. Opening unlocks the car and turns Sentry Mode off; closing does not lock it (as when you close a door by hand), so lock it with the app's lock button. It does nothing while driving.
[*] [b]Anyone can get in while they are open[/b]: close them before you leave.
[*] [b]Dashboard[/b]: it has its own top view; click the car to open or close the two doors and the trunk lid. Clicking the hood does nothing.
[*] [b]No front trunk[/b]: the real car's hood does not open (rider guide); the app's home page has three quick icons, and its Controls page has no frunk.
[*] [b]Repairs[/b]: press E at the front and the hood and the mechanics window open as on any car, so the drive unit is repaired as usual; the mechanics window calls the parts Hood and Trunk Lid. Taking the hood off does not leave a hole (the front is one piece with the body).
[/list]
[h3]Cybercab two seats[/h3]
{{img:40-cybercab-seats-en.jpg}}
[list]
[*] [b]Cabin[/b]: two seats and a wide centre screen; riders rest their hands on their laps.
[*] [b]Two riders[/b]: in multiplayer one player sits on each side and the one on the left drives; from outside you can see the riders through the glass or the open doors.
[/list]
=== 🧰 Semi and the 53 ft trailer
{{img:41-semi-en.jpg}}
[list]
[*] [b]Tesla's electric semi truck[/b]: the production Semi Long Range of 2026, built to Tesla's website, emergency response guide and the California Air Resources Board filing; only this version.
[*] [b]Performance[/b]: it drives like a truck. About 18.5 seconds to 100 km/h on its own and about 25 with an empty trailer, topping out around 105 km/h; Tesla publishes no top speed, so this is a feel set for the game. Multiplayer servers also cap it with SpeedLimit, see Battery and range.
[*] [b]Where it spawns[/b]: the Semi and the 53 ft trailer each park in long parking lots, never hitched together, the trailer at twice the Semi's chance; only on clear ground. The sandbox option Semi and trailer spawn chance changes it, and when you add the mod mid-save, places you already explored get them too, once.
[*] [b]Seats[/b]: 2 seats and two doors: the driver's seat sits in the middle, with a folding seat behind it on the right.
[*] [b]Repairs[/b]: as on the vanilla pickup, fitting and removing doors, the hood, seats and windows needs the Laines Commercial Auto Manual read.
[*] [b]No trunk[/b]: no front trunk, rear trunk or glove box; the phone and Mobile Connector a new one may come with sit on the driver's seat and the folding seat.
[*] [b]Battery[/b]: an 822 kWh High Voltage Battery, the biggest of any Tesla here; a full charge still goes as far as a full tank in a vanilla car of the same class. Towing the trailer uses more for the weight, see Battery and range.
[*] [b]Charging times[/b]: a Supercharger peaks at 1,200 kW (Tesla's 1.2 MW), about 80 minutes from 10% to 90% (game time). The Wall Connector and Mobile Connector charge it too, at the same power as for the other cars, but its battery is more than 10 times the Model Y's, so it takes a very long time; a full charge on generator power burns about ten tanks.
[*] [b]Charge port[/b]: on the left side, low down behind the cab.
[*] [b]Paint[/b]: white only (the real truck is white only for now).
[*] [b]The 53 ft trailer's look[/b]: a white dry van made after the one in Tesla's Semi hero photo: aero side skirts, riveted side panels, an aluminum lower rail with spaced red and white reflective tape, rounded nose corners with a vent, white steel wheels; no maker's badge.
[*] [b]No Bioweapon Defense Mode[/b]: it has no HEPA filter, so this switch is absent from Tesla Controls.
[*] [b]Everything else[/b]: key card, phone key, the app, Sentry, Camp Mode, Chill and the Project Viewpoint cabin details work as on the other Teslas; the dashboard has the Semi's own top view, where only the two doors can be clicked.
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Storage[/th][/tr]
[tr][td]Tesla Semi[/td][td]White[/td][td]No trunk[/td][/tr]
[tr][td]53 ft Box Trailer[/td][td]White[/td][td]Trailer 1000[/td][/tr]
[/table]
[h3]Hitching and unhitching the trailer[/h3]
{{img:42-semi-hitch-en.jpg}}
[list]
[*] [b]Semi only[/b]: the 53 ft trailer only hitches to a Semi. The Semi cannot tow vanilla trailers or other vehicles, and no other vehicle can tow it.
[*] [b]From outside[/b]: back the Semi up to the trailer with the fifth wheel lined up under the trailer's front, stand beside the fifth wheel behind the cab and press V, then pick Attach … to … in the radial; your character walks over and hitches it.
[*] [b]From the driver's seat[/b]: when the truck is at a standstill, the driver's V radial menu has hitch and unhitch too; they do not show while moving.
[*] [b]Unhitching[/b]: from beside the fifth wheel or the driver's seat, pick Detach … in the radial.
[*] [b]Servers that turn towing off[/b]: when a multiplayer server turns on DisableTrailerTowing, neither shows, as with vanilla trailers.
[*] [b]Trailer storage[/b]: 1000, ten times a vanilla trailer and the most the game allows a vehicle container; a character with the Organized trait fits 1300.
[*] [b]Turning[/b]: the trailer is far longer than the truck; keep full lock on and it folds to about 76° and stops there. Straighten up and you can drive off.
[*] [b]Dashboard[/b]: with the trailer hitched, the dashboard draws it behind the car picture (the middle cut short).
[*] [b]Multiplayer: driving off right after hitching[/b]: get in and start the motor right after hitching and now and then the truck starts but will not move; it now recovers by itself within a game minute. The same goes for any Tesla towing a trailer.
[/list]
=== 🧰 Roadster Rocket
{{img:47-roadster2-en.jpg}}
[list]
[*] [b]The flying new Roadster[/b]: of the new-generation Roadster Tesla unveiled in 2026, the Rocket is the one with thrusters and a single seat (Tesla: "Air ready with seating for one"); Tesla says production starts in 2028. Built to what Tesla has published and shown in its demo videos; what it has not published (such as the dimensions) is estimated from its official pictures.
[*] [b]Where it spawns[/b]: mostly in upscale neighbourhoods, at half the Roadster 2.5's chance there (a quarter of the Model Y's), the rarest Tesla in those neighbourhoods; a tiny chance in parking lots too (half the Roadster 2.5's, 1/300 of the Model Y's).
[*] [b]Performance[/b]: about 2.6 seconds to 100 km/h, the quickest launch of any Tesla here; top speed, grip and braking match the other Teslas. The mechanics window shows 1,340 hp.
[*] [b]Battery[/b]: a 150 kWh High Voltage Battery (Tesla has not published it; the figure is from third-party reporting); a full charge still goes as far as a full tank in a vanilla car of the same class. Refilling the thrusters' air also runs on this battery, see Thrusters.
[*] [b]Charging times[/b]: empty to 90% takes about 12 hours on a Wall Connector and about 18 on a Mobile Connector; a Supercharger peaks at 500 kW (Tesla has not published it; the figure is a Tesla engineering lead's word as reported by third parties), about 35 minutes from 10% to 90% (game time).
[*] [b]Charge port behind the wing[/b]: at the left rear corner; plugging in raises the wing by itself, and unplugging lowers it again (if the wing was already up before you plugged in, it stays up).
[*] [b]Paint[/b]: Ano White only.
[*] [b]One seat[/b]: only the driver's seat; the thrusters' air tank sits where the passenger would. The right door still opens: standing at it and pressing Interact only opens or closes the door, nobody gets in; locking the car locks both doors.
[*] [b]Storage[/b]: an 18 trunk behind the seat and a glove box; no front trunk (neither the app nor the dashboard has one).
[*] [b]No Bioweapon Defense Mode[/b]: it has no HEPA filter, so this switch is absent from Tesla Controls.
[*] [b]Everything else[/b]: key card, phone key, the app, Summon, Sentry, Camp Mode, Chill, damage looks and the Project Viewpoint cabin details work as on the other Teslas; a tall hat on someone in the car is hidden first where it would poke through the roof.
[/list]
[table]
[tr][th]Car[/th][th]Factory paints[/th][th]Front trunk[/th][th]Rear trunk[/th][/tr]
[tr][td]Roadster Rocket[/td][td]Ano White[/td][td]None[/td][td]18[/td][/tr]
[/table]
[h3]Doors, trunk lid and rear wing[/h3]
{{img:48-roadster2-wing-en.jpg}}
[list]
[*] [b]Doors[/b]: the two doors swing up and out; Doors on the app's Controls page opens or closes both at once.
[*] [b]Trunk lid[/b]: the rear window behind the seat is the trunk lid.
[*] [b]Rear wing[/b]: with the car stopped, click the tail of the car picture on the dashboard (driver only) or tap Wing on the app's Controls page; it rises or folds away in about 1.5 seconds, and cannot be switched while moving. While the charge cable is plugged in, the app's Wing button is dimmed: unplug first.
[*] [b]Locking[/b]: locking the car locks both doors and the trunk lid, not the wing.
[*] [b]Dashboard[/b]: it has its own top view; click the car to open both doors, the trunk lid and the wing; clicking the nose does nothing.
[*] [b]Part names[/b]: the mechanics window calls them Rear Wing and Trunk Lid.
[/list]
=== 🧰 Thrusters (Roadster Rocket)
{{img:49-thrust-radial-en.jpg}}
[list]
[*] [b]Roadster Rocket only[/b]: modelled on the cold-gas thrusters Tesla showed (Cold-Gas Thrusters), with four moves: Kickflip, Backflip, Boost and Fly; a fall from high up is also caught with an automatic soft landing.
[*] [b]How to use them[/b]: sit in the driver's seat with the car started, press V, pick Thrusters, then a move; the Thrusters slice shows how much air the tank has left ("Air N%").
[*] [b]Keys[/b]: the four moves have no key by default; bind them under Thrusters on the Mods tab of the game's Options (the flight one is called Fly / land). Fly higher and Fly lower, which set the height while flying, default to Space and C.
[*] [b]Air[/b]: every move uses air from the tank: Kickflip and Backflip each need a full tank, Boost and the soft landing each use a third, and by default a full tank flies for 8 seconds. Hovering over the air gauge of the dashboard shows "Thruster air N% · Full again in M min".
[*] [b]Refilling[/b]: the tank refills slowly by itself, empty to full in 30 game minutes by default, using 40 kWh of the High Voltage Battery (both can be changed in the sandbox). Off a charger, it stops refilling once the battery is below 5%.
[*] [b]Loud[/b]: the jets carry as far as the horn and draw zombies; a flight sounds again every game minute.
[*] [b]Camera[/b]: the camera zooms out as the car takes off and back in when it lands.
[/list]
[table]
[tr][th]Move[/th][th]What it does[/th][th]Air[/th][th]Speed limit[/th][/tr]
[tr][td]Kickflip[/td][td]Leaps about 8 m up (as high as Tesla's demo), rolls over once sideways and lands[/td][td]A full tank[/td][td]40 km/h[/td][/tr]
[tr][td]Backflip[/td][td]Leaps about 8 m up, flips over once backwards and lands[/td][td]A full tank[/td][td]15 km/h[/td][/tr]
[tr][td]Boost[/td][td]One hard push forward, to about 97 km/h in about 0.6 seconds[/td][td]A third[/td][td]60 km/h[/td][/tr]
[tr][td]Fly[/td][td]Hovers off the ground; the drive keys fly it[/td][td]An eighth a second by default[/td][td]None[/td][/tr]
[/table]
[h3]Flying[/h3]
{{img:50-thrust-fly-en.jpg}}
[list]
[*] [b]Taking off[/b]: pick Fly in the radial and the car rises to hover about 3 m off the ground; it cannot take off with a roof right above it.
[*] [b]Controls[/b]: the drive keys move it ahead, back and around, up to about 15 m a second; Space flies higher and C lower, between about 2.3 and 4.4 m off the ground. On a controller: RT / LT ahead and back, the left stick steers, the right stick sets the height.
[*] [b]Dashboard[/b]: while flying, the dashboard's reminder pill shows "Flying · N s left" with the keys, turning to the warning colour in the last 3 seconds; only the driver who is flying sees it.
[*] [b]Landing[/b]: pick Land in the radial (while flying, the Thrusters slice turns straight into Land), press the Fly / land key, or press the get-out key (A on a controller); it also lands by itself when the air runs out. Opening the mechanics window from inside the car counts as the get-out key, so the car lands first. It first slows down at its height; with a fence, hedge or anything else under the car, it glides on a little the way it was flying before coming down.
[*] [b]Flying with the motor off[/b]: once off the ground the motor switches off, so fences, hedges, trees and lamp posts do not slow it; it starts again by itself as the car begins to come down, and takes about 1.5 seconds after touchdown to get going.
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
[*] [b]Permissions[/b]: with Vehicle Manager and a claimed car you need the car's Drive permission; Boost and Fly only work from the driver's seat.
[/list]
=== 🧰 Cybertruck (Cyberbeast)
{{img:23-cybertruck-en.jpg}}
[list]
[*] [b]Where it spawns[/b]: mostly in upscale neighbourhoods, at half the Model Y's chance there; a tiny chance in parking lots too (1/150 of the Model Y's).
[*] [b]Top trim Cyberbeast[/b]: the mechanics window shows 845 hp, and it pulls harder than the Model Y and Model 3; top speed, grip and braking match the two cars.
[*] [b]Off road[/b]: on grass, dirt and other off-road ground it has more thrust and wears its tyres and suspension less, like the vanilla off-road vehicles.
[*] [b]Battery[/b]: a 123 kWh High Voltage Battery; a full charge still goes as far as a full tank in a vanilla car of the same class. Empty to 90% takes about 10 hours on a Wall Connector and about 15 on a Mobile Connector (game time); filling it on generator power burns about 1.6 times the Model Y's fuel.
[*] [b]Seats[/b]: 4 (the real truck has 5; like every Tesla here, one per door).
[*] [b]Heavy-Duty[/b]: a Heavy-Duty vehicle like the vanilla pickup: tires, brakes, suspension, the Low Voltage Battery, the glove box and the cargo bed take Heavy-Duty parts, and fitting and removing doors, the hood, tailgate, tonneau cover, seats and windows needs the Laines Commercial Auto Manual read.
[*] [b]Charge port[/b]: above the left rear wheel; the charge cable runs there.
[*] [b]Paints[/b]: half spawn in factory stainless, the other half evenly in 11 wraps Tesla once sold; stainless and the satin wraps each have their own sheen, and the app's picture follows the paint.
[/list]
[table]
[tr][th]Car[/th][th]Paints[/th][th]Front Trunk[/th][th]Cargo Bed[/th][/tr]
[tr][td]Cybertruck Cyberbeast[/td][td]Stainless, Satin Stealth Black, Satin Ceramic White, Satin Rose Gold, Satin Tactical Green, Satin Dark Grey, Satin Forest Green, Satin Abyss Blue, Copper Tinted Clear, Satin Crimson Red, Satin Iridescent Purple, Slip Grey[/td][td]14[/td][td]130[/td][/tr]
[/table]
[h3]Cargo bed, tailgate and tonneau cover[/h3]
{{img:24-ct-bed-en.jpg}}
[list]
[*] [b]Capacity[/b]: Cargo Bed 130 (the vanilla pickup has 110), Front Trunk 14, glove box 10. A Roof Rack (or Bed Rack) holding 60 more can go over the cabin or the bed (see Upgrades).
[*] [b]Front Trunk[/b]: open or remove the hood to see the storage bin behind the light strip.
[*] [b]Tailgate[/b]: folds down; use the interact key at the rear, click the rear of the car on the dashboard, or the tailgate icon on the app's home page.
[*] [b]Tonneau Cover[/b]: a powered roll-up cover, about 4 seconds to open or close; click the bed on the dashboard's car picture, or Tonneau Cover on the app's Controls page.
[*] [b]Reaching the bed[/b]: from the rear the tailgate or the tonneau must be open, from the sides the tonneau; not from inside the truck. A removed tailgate or tonneau counts as open.
[*] [b]Locking[/b]: locking the truck locks the tailgate and the tonneau too; a tonneau left open stays open when locked (like the real truck).
[*] [b]Part names[/b]: the mechanics window uses the owner's manual names Tailgate, Cargo Bed and Tonneau Cover.
[/list]
[h3]Bed lights and roof lights[/h3]
[list]
[*] [b]Bed lights[/b]: on by themselves while the tailgate or the tonneau is open, off when both are shut.
[*] [b]Roof lights[/b]: every Cybertruck has them. As the driver, press V and choose Tesla Controls → Turn on Roof Lights. In perfect condition they reach 54 tiles ahead of the lights, farther than the headlights. Damage affects brightness and range.
[/list]
[h3]Armor Glass and the stainless body[/h3]
[list]
[*] [b]Windows[/b]: smashing a window from outside (Smash … in the V radial menu, or Smash Window in the mechanics window) takes 3 hits, with a heavy two-handed swing; a new window starts over, and bare hands still cut.
[*] [b]Sentry[/b]: with Sentry on, every hit sounds the alarm and tells the owner; see Sentry Mode.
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
=== 🧰 Charging: the Wall Connector, the Mobile Connector and the cable
{{img:02-cable-en.jpg}}
[h3]Make a charger[/h3]
You learn the recipe automatically at Electrical 3; craft it next to a work surface such as a table.
[table]
[tr][th]Recipe[/th][th]Tools (kept)[/th][th]Materials[/th][th]Makes[/th][/tr]
[tr][td]Make Tesla Wall Connector[/td][td]Screwdriver, Pliers[/td][td]Electrical Wire 4, Scrap Electronics 3, Steel Sheet - Small 2, Screws 4[/td][td]Tesla Wall Connector (Gen 3) 1[/td][/tr]
[/table]
[list]
[*] [b]Mount it[/b]: place it like vanilla furniture, with Electrical 3 and a screwdriver in hand; picking it up needs the same. One charger a square (Wall Connector or Mobile Connector).
[*] [b]Grid power[/b]: the charger uses the grid when its square or a square next to it is inside a house (the same rule as a vanilla fridge); houses players build do not count.
[*] [b]Generator[/b]: after the power goes out it runs on a running generator nearby (the vanilla generator range). Generator power always burns that generator's fuel, the car's climate and Camp Mode while plugged in included: by default about one tank for a full charge, scaled by the sandbox options Charging fuel multiplier and Generator Fuel Consumption. Grid power is free.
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
[*] [b]Power[/b]: indoors where there is power (the grid, or a building in a generator's range; a roofed player-built base counts as indoors, though player-built houses get no grid) it works like the Wall Connector: grid first, then after the power cut the fuel of the generator powering it. Anywhere else it must sit within 2 tiles of a running, fuelled generator (same floor, diagonals count): it is plugged straight into that generator and burns its fuel, even when the server turns off the sandbox option Generator Working in Exterior. Outdoors in a generator's range with no generator next to it there is no power: the cable still plugs in but nothing charges, and right-clicking the charger shows a grey line saying so. Generator power burns fuel the same way indoors or plugged straight in: a full charge takes about one tank; it charges slower, so per hour it burns about 2/3 of what the Wall Connector does.
[/list]
{{img:03-charger-menu-en.jpg}}
[h3]Plug in and charge[/h3]
[list]
[*] [b]Plug in[/b]: stand at the charger, right-click it and choose Plug in charge cable: <car>; every Tesla the cable reaches is listed (cable length: about 6 tiles for the Wall Connector, 5 for the Mobile Connector and the Supercharger).
[*] [b]Who can plug in or unplug[/b]: anyone with this car's key, anyone once the car is hotwired, or anyone while the car is unlocked; locked and no key, the rows are grey (see the FAQ What can I do without the key?).
[*] [b]Motor on is fine[/b]: the car only has to stand still; you can also start it while plugged in.
[*] [b]No driving off plugged in[/b]: throttle or reverse says Unplug the charge cable first and the dashboard shows P; unplug and drive away.
[*] [b]Auto unplug[/b]: towed or pushed past the cable's reach, the car is unplugged and you are told.
[*] [b]Charging speed[/b]: 11.5 kW at the Wall Connector, 7.6 kW at the Mobile Connector; a Model Y or Model 3 takes about 6 and 9 in-game hours from empty to 90%, cars with a bigger battery take longer in proportion and smaller ones less (about 4 and 7 hours for the Roadster, about 4 and 6 for the Cybercab, about 12 and 18 for the Roadster Rocket; the Semi's battery is more than 10 times the Model Y's, so it takes a very long time); the sandbox option Charging speed multiplier changes it. A Supercharger is far faster, see V4 Supercharger.
[*] [b]Time skips count[/b]: charge is settled by the hours that passed, so sleeping or fast-forwarding loses nothing.
[*] [b]Other players see the cable[/b]: it hangs from the Wall Connector or the Supercharger to the ground (it leaves the Mobile Connector right on the ground) and runs to the car's charge port.
[*] [b]Where the charge port is[/b]: the other Teslas have theirs on the left side toward the rear; the Roadster Rocket's is at the left rear corner behind the wing, which rises by itself when you plug in; the Cybercab's is in the rear bumper (driver's side), so park with the tail toward the charger; the Semi's is on the left side, low down behind the cab. The Supercharger's cable is the shortest, see V4 Supercharger.
[*] [b]The holster[/b]: with no car plugged in, the Wall Connector's and the Supercharger's connector sits in its holster with the cable hung up; once a car is plugged in, the holster is empty. Other players see the same.
[/list]
{{img:04-charging-en.jpg}}
[h3]The charge card[/h3]
[list]
[*] [b]Open it[/b]: in the car press V and select Tesla Controls, then Charging Status, or right-click the charger and choose the same.
[*] [b]Shows[/b]: power, what this session added (km, kWh), time to the target, and what powers it: the grid, Live Wire, a generator, a solar battery bank (Plysken Solar Revolution or Immersive Solar Arrays [B42 MP]), Powershare or a Cybertruck bed outlet. At a Supercharger the title says Supercharging and the power keeps changing with the charge (a flat 16.8 kW for the Roadster).
[*] [b]Target[/b]: − / + move it 10% at a time, 50–100%; Daily is 50–90%, Trip 90–100%.
[*] [b]Resume[/b]: If you pressed Stop Charging, changing the target won’t restart the charger. Press Start Charging when the battery is below the target. If the car stopped because it reached its target, raise the target with + to keep charging. Start Charging never raises it for you.
[*] [b]Buttons[/b]: stop / start charging, unplug, close; a controller works too. Without the right (car locked, no key) the target and these buttons are grey and the hover help says why.
[/list]
=== 🧰 V4 Supercharger
{{img:32-supercharger-en.jpg}}
[list]
[*] [b]Where[/b]: 2 to 4 Tesla V4 Superchargers stand next to gas stations, each with its parking spot in front. If you add the mod mid-save, the gas stations you already visited get theirs the next time they load; each station gets them only once, and posts taken away do not come back. They only go on empty pavement (gravel floors players lay count too), never on furniture or cars; on a multiplayer server none appear inside a safehouse.
[*] [b]Make one[/b]: Electrical 6 learns the recipe Make Tesla V4 Supercharger; craft it next to a work surface such as a table with a Screwdriver and Pliers (kept), Electrical Wire 12, Scrap Electronics 9, Steel Sheet - Small 6 and Screws 12.
[*] [b]Plug in[/b]: right-click it and plug in the charge cable like any charger. The cable reaches about 5 tiles, so park in the spot in front of the post.
[*] [b]Slower as it fills[/b]: it follows the real cars' DC fast-charging curve: fastest at a low charge, slowing down past half, and slow above 80%. Peak power follows Tesla's numbers: 1,200 kW for the Semi, 325 kW for the Cybertruck, 250 kW for the other Teslas; Tesla publishes none for the Cybercab, so it takes 152 kW, the Model Y's scaled to its battery size; Tesla publishes none for the Roadster Rocket either, so it takes the 500 kW reported by third parties. The Roadster is the exception: the real car has no DC fast charging, so a Supercharger gives it a flat 16.8 kW that does not slow down.
[*] [b]How long[/b]: 10% to 90% (game time) takes about 36 minutes for the Model Y, Model 3 and Cybercab, about 35 for the Roadster Rocket, about 38 for the Model Y L, about 46 for the Model S and Model X, about 44 for the Cybertruck, about 80 for the Semi (30 minutes take it from 10% to about 59%; Tesla says up to 60% in 30 minutes), and about 2 hours 40 minutes for the Roadster; the sandbox option Charging speed multiplier still applies.
[*] [b]Power[/b]: the same rule as a gas pump: outdoors on the grid it just works. After the power cut it charges at full speed within a generator's range or with a running, fuelled generator within 2 tiles (same floor); when the server turns off Generator Working in Exterior, only a generator within 2 tiles counts. With no power, right-clicking it shows a grey line saying so.
[*] [b]Fuel[/b]: each kWh burns the same fuel as on any charger, so a full charge still takes about one tank (about ten for the Semi); but at this power it burns fuel much faster per hour: at 250 kW a full vanilla generator runs dry in about 19 minutes.
[*] [b]Take one home[/b]: picking one up or placing it takes Electrical 6 and a screwdriver; it weighs as much as a vanilla generator (40) and takes both hands, so drop other gear if you cannot pick it up. Once placed, the power rule above applies. A gas station's posts belong to nobody, so the car's key rules alone decide who may plug in or unplug; one you place yourself is yours (see the FAQ Someone else's car is plugged into my charger. What now?).
[*] [b]Destroy one[/b]: a vanilla sledgehammer's Destroy takes it down at any Electrical level; it is gone for good and drops nothing, and a car plugged into it is unplugged first. A server that allows sledgehammers only in safehouses applies that rule here too.
[*] [b]Solid[/b]: you cannot walk through it, and zombies do not break it.
[*] [b]Reverse the Cybercab in[/b]: its charge port is at the back, so nose-in the cable does not reach (the option is grey and says The cable does not reach the car); reverse into the stall with the tail to the post and it plugs in.
[/list]
{{img:39-cybercab-charge-en.jpg}}
{{img:43-semi-charge-en.jpg}}
=== 🧰 Powershare and the bed outlets (Cybertruck)
{{img:25-ct-powershare-en.jpg}}
[h3]Powershare home backup[/h3]
[list]
[*] [b]What it is[/b]: in a blackout the Cybertruck powers your home, like the real Powershare home backup.
[*] [b]Turn it on[/b]: from inside the truck, choose V → Tesla Controls → Turn on Powershare. In the app, open Powershare on the Controls page and switch it on. The same people who may plug in the charge cable may switch it (see the FAQ "What can I do without the key?").
[*] [b]When it powers the home[/b]: with Powershare on and the truck plugged into a Wall Connector, once the power there is out and no other generator feeds it, it starts by itself; it reaches as far as a vanilla generator. When the grid or another generator takes over it goes back to standing by and charges as usual.
[*] [b]Wall Connector only[/b]: on a Mobile Connector or with no cable it does not power the home, and the app reminds you to plug into a Wall Connector.
[*] [b]What the house uses, the truck pays[/b]: the house's use comes out of the Cybertruck's battery; the app shows the kW it gives now and how long it can keep going (in game time). It burns no fuel and makes no generator noise.
[*] [b]Discharge limit[/b]: 20% by default; − / + on the app's Powershare page move it 5% at a time (5–90%). At the limit it stops and tells whoever turned it on.
[*] [b]Other Teslas charge too[/b]: in a blackout, Teslas plugged into chargers in the house charge from the Cybertruck's battery (the charge card says Power: Powershare). What they get, the Cybertruck loses, kWh for kWh; together at most 11.5 kW, and once one is full or stopped the others can take all of it.
[*] [b]The Cybertruck itself[/b]: while powering the home its own charge card shows no power; it never charges itself.
[*] [b]Parked indoors[/b]: works too; deep inside a large indoor garage, with no outdoor spot within 8 tiles, Powershare shows Stopped with the reason, tells whoever turned it on, and tries again later.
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
[*] Set a Mobile Connector within 2 tiles of the bed, on the same floor.
[*] Plug another Tesla into that Mobile Connector; its charge card says Power: Cybertruck bed outlet.
[/olist]
[list]
[*] [b]Power[/b]: each car at the Mobile Connector's 7.6 kW, together at most 9.6 kW; once one is full or stopped the others can take all of it.
[*] [b]kWh[/b]: what the other car gets, the Cybertruck loses, down to the discharge limit (the same one as Powershare).
[*] [b]When it gives nothing[/b]: the tailgate is up, the Cybertruck has its own charge cable in, it is powering the home with Powershare, or the charge is at the limit; the app says why.
[/list]
[h3]Before removing this mod[/h3]
[list]
[*] [b]Turn Powershare off first[/b]: a Cybertruck powering the home when the game is saved leaves a vanilla generator behind after the mod is removed; it makes the vanilla noise, draws zombies, and only stops when its fuel runs out (30 days at most).
[/list]
=== 🧰 The Tesla-style dashboard
{{img:05-radial-en.jpg}}
[list]
[*] [b]Replaces the vanilla dashboard[/b]: in a Tesla you get the gear, speed, charge, range and live use / regen.
[*] [b]Power button[/b]: top left; click to start, click again to power off; powering off needs the car stopped.
[*] [b]Click the car to open doors[/b]: click the top view of the car on the dashboard to open or close that door, the liftgate or the hood (on the Cybertruck the bed is the tonneau cover, on the Model X the rear half is the falcon wing doors, on the Roadster the roof is the soft top, on the Roadster Rocket the tail is the rear wing and the part behind the seat the trunk lid, the Cybercab's and Roadster Rocket's hood does nothing, as they have no front trunk, and on the Semi only the two doors can be clicked; the Model Y L, Roadster, Roadster Rocket, Cybercab and Semi have their own top views, and a Semi with its trailer hitched has the trailer drawn behind it); a locked door unlocks first, and nothing opens while driving.
[*] [b]Quick keys[/b]: the black strip along the bottom has headlights, climate controls, radio and Camp Mode. An underline shows what is on.
[*] [b]Reminders[/b]: look above the shortcuts for open doors, charging status, low battery, Camp and Sentry. In flight the Roadster Rocket shows flight status instead of a selected gear, plus altitude, air remaining, the countdown and controls (see Thrusters).
[*] [b]Hover help[/b]: every button and every area of the car picture says what it does when the mouse is over it.
[*] [b]Tesla Controls[/b]: press V (D-pad up on a controller) and point to the Tesla logo to see what's on. Select Tesla Controls for the second ring. Choose Back to main menu to return. Active switches have a blue underline. Unavailable switches are grey. Point to a switch for its state and what it does, or why power is paused.
[*] [b]What's inside[/b]: Camp Mode, Charging Status and Chill (driver only), plus Bioweapon Defense Mode on cars with HEPA. The Cybertruck adds Powershare, bed outlets and roof lights (lights for the driver only). Anyone inside can use a fitted Car Fridge. If Vehicle Manager is installed and the car is claimed, you need Trunk permission.
[*] [b]Main ring[/b]: drivers still get Thrusters on the Roadster Rocket and hitch or unhitch on a stopped Semi directly on the first ring.
[*] [b]With AutoDrive[/b]: AutoDrive's autopilot card sits above the Tesla dashboard, and above the charge card while that is open.
[*] [b]mph and miles[/b]: the Mods tab of the game's Options has Speed and distance units; on Imperial the dashboard shows the speed in mph and the range in mi, and the reminders, the charge card and the phone app use miles and feet. Metric is the default; it is set per computer (split-screen players share it), and it changes only what is shown: the car drives the same. AutoDrive's autopilot card has its own option of the same name.
[/list]
=== 🧰 Key card and phone key
{{img:06-car-menu-en.jpg}}
[h3]Key Card[/h3]
[list]
[*] [b]How you get one[/b]: a Tesla's car key becomes that car's Key Card, named after the car, even while you sit in it. A key in the ignition changes once you switch the car off and it comes back to you.
[*] [b]Tap to lock or unlock[/b]: outside the car, right-click the Tesla and choose Tap Key Card: Lock / Unlock; your character walks to the driver's door and taps it, and every door, the liftgate and the hood lock or unlock together.
[*] [b]Lights and sound[/b]: locking flashes once with a short horn chirp (zombies ignore it; Lock Sound can be switched off on the app's Controls page); unlocking flashes twice.
[*] [b]Wallet is fine[/b]: the card taps and starts the car from a wallet or bag too. On a locked car, a key card or phone key in a bag also counts as the key for opening Vehicle Mechanics and for fitting or removing parts that need the key.
[*] [b]Starting[/b]: carried loose or on a key ring, the card goes into the ignition (the console's card reader) like a vanilla key; in a wallet or bag it stays there.
[/list]
{{img:07-pair-menu-en.jpg}}
[h3]Phone Key[/h3]
[list]
[*] [b]Where phones come from[/b]: the Smartphone is a new item, most common in electronics stores; sometimes in mall electronics, office desks and bedside tables. A newly spawned Tesla has a one-in-four chance of an unpaired one in its glove box (the Semi has no glove box, so on the driver's seat).
[*] [b]Set it up[/b]: sit in the Tesla with its key card on you (or in the ignition), right-click the phone and choose Set Up as Phone Key; a phone in the glove box works too, it is taken out first. Without Vehicle Manager, sitting in a hotwired car works too, no card needed.
[*] [b]Walk up and it unlocks[/b]: pull a door handle outside with the phone key on you and the whole car unlocks (skipping broken locks; on a car claimed in Vehicle Manager, only doors and lids you have permission for) once the pulled door opens; a backpack or fanny pack is fine.
[*] [b]Starting[/b]: sit in the driver's seat and start; the phone can stay in a bag. It stays on you once the car has started, never in the ignition.
[*] [b]Walk-away lock[/b]: get out and walk about 6 tiles away with the phone; the doors lock, the lights flash once and the horn chirps.
[*] [b]When it does not lock[/b]: someone still inside, or a door or the trunk open; you are told why. The key card never locks by itself (nor does the real one).
[/list]
{{img:08-add-car-menu-en.jpg}}
[h3]One phone, several cars[/h3]
[list]
[*] [b]Add a car[/b]: sit in another Tesla with that car's key card, right-click the phone key and choose Add This Car (N Paired).
[*] [b]Remove a car[/b]: outside the car, right-click the phone key, choose Remove from Phone ▸, pick the car by its pairing number and confirm. With multiple phone keys, #2.1 means the first car on the second phone in your current inventory. Remove the last car to turn the key back into a plain phone.
[*] [b]The cars go with the phone[/b]: hand the phone to someone and the cars it opens go with it, like a vanilla key.
[/list]
=== 🧰 The Tesla app
{{img:09-app-home-en.jpg}}
[list]
[*] [b]Open it[/b]: right-click the phone key and choose Open Tesla App; the phone appears on the right of the screen. An unpaired phone lists the option in red, with hover help on how to pair it.
[*] [b]Move it[/b]: hold any spot of the phone that is not a button and drag it elsewhere on the screen; it stays there and opens there next time (remembered on this computer, for each split-screen player).
[*] [b]After upgrading[/b]: for example, player one’s position in 42.22.2 is in Zomboid/Lua/MinidoracatTesla_phone0.txt. In 42.23 the app only reads that file if there’s no file of the same name in Zomboid/mod_storage/minidoracatteslafor42/. Dragging the phone in 42.23 updates only the new file. Back up both before downgrading. If you upgrade again, the 42.23 file still takes priority, even if you moved the phone in the older version. If the record is damaged, drag the phone to reset it.
[*] [b]Home[/b]: car name, battery and range, a status such as Parked · Locked, and a picture of the car in its paint.
[*] [b]Four quick icons[/b]: lock / unlock, stop / start charging, open / close the frunk, open / close the liftgate (the trunk on the Model 3, Roadster, Roadster Rocket and Cybercab); the Cybercab and Roadster Rocket have no frunk, so they have three; the Semi has neither trunk, so it has just lock and charging. White when on, dim when not available.
[*] [b]Controller[/b]: D-pad moves, A presses, B goes back home from a page and closes the app from home.
[/list]
[table]
[tr][th]Page[/th][th]What it does[/th][/tr]
[tr][td]Controls[/td][td]Tap the labels on the car picture to operate it. Below it you can flash the lights to find the car, honk for a second (like the car's horn: nearby zombies hear it), toggle Lock Sound (on by default; off mutes key card tap, app lock and walk-away lock), open / close the frunk and the liftgate; the Model X adds the falcon wing doors (both at once); the Cybertruck adds the tonneau cover and Powershare (see Powershare and the bed outlets); the Roadster adds the soft top (parked only); the Cybercab has no frunk and adds Doors (both at once); the Roadster Rocket has no frunk and adds Doors (both at once), Wing (parked only), Kickflip and Backflip (see Thrusters); the Semi has flash, honk and Lock Sound[/td][/tr]
[tr][td]Location[/td][td]Arrow, distance, compass direction; Show on Map opens the world map; Navigate to Car with the MiniMap[/td][/tr]
[tr][td]Summon[/td][td]Only with AutoDrive; see Summon[/td][/tr]
[tr][td]Security[/td][td]Turn Sentry Mode on / off, see this car's Sentry Alerts[/td][/tr]
[tr][td]Charging[/td][td]Status, power, time to the target, stop / start charging[/td][/tr]
[/table]
{{img:10-app-pages-en.jpg}}
[h3]Connection[/h3]
[list]
[*] [b]While the grid is up[/b]: works at any distance. Generators and solar panels do not count as the grid.
[*] [b]After the power goes out[/b]: Bluetooth only, within 50 m of the car (sandbox App Bluetooth range after power cut (tiles); 1 tile = 1 m).
[*] [b]When it cannot reach the car[/b]: it shows the last recorded location, charge and status, with the buttons grey; after a power cut it also says how close to the car you need to be. Recording starts once you have looked at the car in the app.
[*] [b]Cars the game has not loaded[/b]: remote actions need the car in a loaded area (in singleplayer about 50 tiles around you); further away you see the last record only.
[*] [b]Multiplayer[/b]: only someone carrying this car's phone key sees where it is and controls it; the server checks every command again.
[/list]
[h3]Switching cars[/h3]
[list]
[*] [b]Car list[/b]: tap ▾ next to the car name on Home; each car shows its paint, charge and where it is (or how old the last record is); pick one to switch.
[*] [b]Vehicle Manager cars[/b]: with Vehicle Manager, Teslas you claimed or that are shared with you are listed too (tagged Vehicle Manager); one not added to this phone shows its location only, with the remote buttons dim.
[/list]
=== 🧰 Summon (needs AutoDrive)
{{img:11-summon-en.jpg}}
[list]
[*] [b]What you need[/b]:
[list]
[*] Minidoracat MiniMap - AutoDrive installed (it needs the MiniMap)
[*] AutoDrive's Autopilot Module installed in the car (Teslas leave the factory without one)
[*] This car's phone key on you
[/list]
[*] [b]Three kinds[/b]:
[list]
[*] Come to me: the car drives to you
[*] Pick a spot: tap a point inside the blue circle on the map, then press Go here
[*] Forward / Reverse: the car creeps straight ahead or back a short way, no steering
[/list]
[*] [b]Start and stop[/b]: choose a summon action to start. Press the wide white Stop button below the map to stop the car.
[*] [b]Screen[/b]: the map shows you and the car. Use + / − to zoom. Watch the status, distance and speed during Summon. It says Arrived at the end, or tells you why it stopped.
[*] [b]Range[/b]: 64 m by default (AutoDrive sandbox Summon range (tiles), 0 turns it off); below 1920×1080 the game computes car physics over a shorter distance, and the smaller of the two applies. After a power cut it is no further than the Bluetooth range (50 m by default), and the blue circle shrinks to match.
[*] [b]When you cannot summon[/b]: you are in the car, someone is in it, it is plugged in, towing or towed, its Low Voltage Battery is flat, it will not start, someone else is summoning it, it is out of range, or it has no Autopilot Module; the button turns grey with the reason.
[*] [b]While summoning[/b]: Sentry Mode turns off, the drive uses charge, and nearby players hear the motor and the pedestrian warning.
[*] [b]Closing the app is fine[/b]: reopen it and a running summon is still there and can be stopped; after a power cut you can still stop your own summon after the car leaves Bluetooth range.
[/list]
=== 🧰 Sentry Mode
{{img:12-sentry-alert-en.jpg}}
[list]
[*] [b]Turn it on[/b]: all unbroken doors locked (doors with a broken lock may be left shut, with an overhead reminder naming the door), motor off, nobody inside; within 10 tiles outside, right-click the Tesla and choose Enable Sentry Mode, or use the app's Security page.
[*] [b]Charge[/b]: needs 20% or more; it uses about 0.25 kWh an hour and turns off below 20% with a notice (plugged into a powered charger it neither drains nor turns off).
[*] [b]Touch[/b]: someone pulls a door handle or tries to unlock: the headlights flash 3 times and the owner is told.
[*] [b]Damage[/b]: a smashed window, hotwiring, removed parts, or a stranger pulling open a cabin door whose lock is broken sound the vanilla alarm and the owner is told. A Cybertruck window takes 3 hits to break, and every hit sounds the alarm and tells the owner (the first two say the window was struck).
[*] [b]Any broken window counts[/b]: windows broken by zombies, crashes or weapon hits sound the vanilla alarm and tell the owner within about a game minute; in multiplayer a weapon hit sounds it at once. Fitting a new window in worse condition is not damage.
[*] [b]When the notice names someone[/b]: smashing a window with the Smash action names who did it; in multiplayer a weapon hit names the player only when they are the only one at the car (same floor, no other player or zombie within about 4 tiles, not split screen, an identifiable main player login). Zombies, crashes and anything else give a notice without a name, so nobody is blamed by mistake.
[*] [b]Hooked up to a tow[/b]: someone else uses the vanilla tow hitch (Attach … to … in the V radial menu) to hook the car to a trailer or behind another car: the vanilla alarm sounds and the owner is told "car hooked up to a tow".
[*] [b]One alarm per tow[/b]: while the alarm sounds (about 13 game minutes by default, as long as the vanilla alarm), the same car sounds and notifies only once, however often it is hooked up and to whatever.
[*] [b]Owners towing[/b]: when one of the owners below hooks it up, Sentry simply turns off instead.
[*] [b]Trailer unhitched[/b]: when a stranger unhitches the trailer a Tesla is towing (Detach … in the V radial menu), or takes the trailer away with another vehicle, the lights flash and the owner is told who, as when someone touches the car; no alarm. While the alarm would sound, the same car notifies only once. The owners below unhitching set nothing off and leave Sentry on; a trailer that comes loose by itself does not count.
[*] [b]Trailer parts removed[/b]: when a stranger takes a part off the trailer a Tesla is towing, the truck sounds the vanilla alarm and the owner is told.
[*] [b]Who counts as the owner[/b]: whoever turned it on, and anyone carrying this car's key, key card or phone key; with Vehicle Manager and a claimed car, only its Ride permission disarms Sentry, while players shared only Trunk, Repair, Salvage or Tow do not disarm Sentry and neither flash the lights nor notify the owner when using what is shared with them.
[*] [b]Offline owners[/b]: events wait until the owner logs in next.
[*] [b]Turning it off[/b]: unlocking with the key card, the phone key or the app turns Sentry off too.
[*] [b]Rammed in multiplayer[/b]: when another car hits a parked one, vanilla only counts the hit on the driver's own car, so the parked car takes no damage and nothing sounds.
[/list]
{{img:13-app-security-en.jpg}}
=== 🧰 Camp Mode
{{img:14-camp-en.jpg}}
[list]
[*] [b]Turn it on[/b]: sitting in the stopped car, press the dashboard's camp key or Turn on Camp Mode under V → Tesla Controls; the motor may be running: it stops and the climate keeps going (with the motor running only the driver can turn it on). Not while a Roadster Rocket's thrusters are at work.
[*] [b]Automatic climate[/b]: unless you set a temperature yourself, it heats or cools from the outside temperature to keep the cabin comfortable; turn the temperature knob and it follows yours.
[*] [b]Sleep[/b]: sleeping in the car while camping counts as an Average bed (Average, with Pillow with a pillow) instead of vanilla's bad seat; multiplayer servers need sleep allowed.
[*] [b]Screen entertainment[/b]: boredom of everyone awake in the car slowly goes down, about half as fast as watching TV.
[*] [b]Car outlet[/b]: right-click a Battery or a Car Battery in your inventory and choose Charge from car outlet; it uses the main battery: about 2 hours for a Battery, 5 for a Car Battery (in-game).
[*] [b]Cabin light[/b]: a warm white cabin light comes on, so others can tell from afar that someone is inside.
[*] [b]Turns off[/b]: when you start or drive off, nobody is inside, or the charge drops below the Camp Mode battery limit (20% by default); you are told.
[/list]
=== 🧰 Bioweapon Defense Mode and Chill
[h3]Bioweapon Defense Mode (HEPA filter)[/h3]
{{img:29-bdm-en.jpg}}
[list]
[*] [b]Which cars[/b]: the Model Y, Model Y L, Model S, Model X and Cybertruck have a HEPA filter; going by Tesla's owner's manuals and the Cybercab's rider guide, the Model 3, Roadster and Cybercab have none, nor do the Semi and the Roadster Rocket, and their V radial menu has no such slice.
[*] [b]Climate on means filtered[/b]: when enough corpses lie around to give you corpse sickness, sit in the car with the climate on and nobody inside gets any sicker.
[*] [b]Turn it on[/b]: in the car, pick Turn on Bioweapon Defense Mode under V → Tesla Controls; anyone inside can. While it is on, the fan filters the air even with the climate knob at 0. Pick Turn off Bioweapon Defense Mode to stop it.
[*] [b]Needs power[/b]: it works only while the motor runs or in Camp Mode.
[*] [b]Charge[/b]: the same as running the climate; with the climate already on it uses nothing extra.
[*] [b]The stench moodle stays[/b]: it still shows for the corpses outside, but the sickness does not get worse; masks and clothing protect as in vanilla.
[/list]
[h3]Chill[/h3]
{{img:30-chill-en.jpg}}
[list]
[*] [b]Switching[/b]: the driver picks Turn on Chill under V → Tesla Controls, and Turn off Chill to go back; it works while driving too.
[*] [b]Acceleration only[/b]: acceleration gets smooth and gentle, top speed stays. Every Tesla but the Roadster, Roadster Rocket, Cybercab and Semi uses the same pull: the Model Y and Cybertruck both take about 16 seconds to 100 km/h (normally about 7 for the Model Y and 5 for the Cybertruck); the Roadster is light, so it uses a smaller pull of its own and takes about 16 seconds too (normally about 8); the Roadster Rocket also uses a smaller pull of its own and takes about 16 seconds too (normally about 2.6); the Cybercab also uses a smaller pull of its own and takes about 20 seconds (normally about 9); the Semi uses its own pull and takes about 37 seconds on its own and about 50 with an empty trailer (normally about 18.5 and 25).
[*] [b]Dashboard[/b]: Chill shows next to the speed while it is on.
[*] [b]Stays with the car[/b]: still on when you get out and back in, or someone else drives.
[*] [b]No extra saving[/b]: charge use still depends on how you drive; Chill alone does not save charge.
[*] [b]Mechanics window[/b]: while it is on, the horsepower shown drops too, and comes back when you turn it off.
[/list]
=== 🧰 Drive unit parts
[list]
[*] [b]Repair[/b]: right-click the Drive Unit in the mechanics window and choose Repair Drive Unit; it takes Drive Unit Parts. Mechanics level, wrench, time and repair per part are the same as vanilla engine repair.
[*] [b]Take parts[/b]: Take Drive Unit Parts asks for confirmation. If you confirm, the drive unit's condition drops to 0 and you get some parts.
[*] [b]Stalls below 50[/b]: with the drive unit under 50 condition, the car can stall at random while running, more often the lower it gets, as a vanilla engine does; repair it to 50 or more and it stops.
[*] [b]No Spare Engine Parts[/b]: Teslas do not take vanilla Spare Engine Parts; other cars still do.
[*] [b]Getting them[/b]: take them from another Tesla or craft them; they are not in loot.
[/list]
[table]
[tr][th]Recipe[/th][th]Tools (kept)[/th][th]Materials[/th][th]Makes[/th][/tr]
[tr][td]Make Drive Unit Parts (learned automatically at Electrical 4)[/td][td]Screwdriver, Pliers[/td][td]Scrap Electronics 2, Electrical Wire 2, Copper Scrap 1[/td][td]Drive Unit Parts 2[/td][/tr]
[/table]
=== 🧰 Upgrades: the Car Fridge, protection and the Roof Rack
[list]
[*] [b]Slots[/b]: all ten Teslas have an Upgrades category at the bottom of the mechanics window, with two slots, Protection and Fridge; the Cybertruck also has a Roof Rack slot; the 53 ft trailer has none. All are empty on a new car: craft the upgrades or find them in loot.
[*] [b]Fitting and removing[/b]: right-click the slot to Install or Uninstall; any Mechanics level works and it never fails. Protection and the Roof Rack need a Wrench or Ratchet Wrench; the Car Fridge needs no tool.
[*] [b]Theft[/b]: same as vanilla key-locked parts: if all doors are locked and all windows shut and intact, you need the key; otherwise anyone can remove them. On a Vehicle Manager claimed car, Salvage permission is also required in addition to that rule.
[*] [b]Overall condition[/b]: empty slots lower the mechanics window's overall condition by about 4-6 (slightly more on Cybertruck with its third slot) until fitted; driving is unaffected.
[/list]
{{img:44-upg-mech-en.jpg}}
[h3]Car Fridge[/h3]
{{img:46-upg-fridge-en.jpg}}
[list]
[*] [b]Where it is[/b]: capacity 12, in the Rear Trunk; fitting, removing and reaching it all need you at the back of the car with the liftgate open, and it is not shown while the liftgate is closed. On the Cybertruck it goes in the Cargo Bed and follows the bed's rules. On the Semi it goes in the cab: reach it from either seat, or from outside at the right door with that door open.
[*] [b]Switch[/b]: right-click the car from outside and choose Car Fridge, then Off, Cool or Freeze; in the car, press V and select Tesla Controls to cycle through off, cool and freeze, and anyone in the car can use it. A locked car needs its key (a key in the ignition or a hotwired car counts).
[*] [b]Cool[/b]: food spoils more slowly, as in a powered fridge at home, following the sandbox fridge setting. Put food straight into the fridge: food inside a bag or box does not count.
[*] [b]Freeze[/b]: food freezes in about 4 to 4.5 hours and does not spoil once frozen; switching off or back to Cool thaws it. Food that never spoils or cannot be frozen stays unfrozen.
[*] [b]How much[/b]: one fridge keeps up to 400 perishable foods at a time; any beyond that spoil at room rate. Food that never spoils does not count.
[*] [b]Power[/b]: while on it runs on the high voltage battery at 0.06 kW, about 1.4 kWh a game day. With a powered charge cable in, the car's charge is not used.
[*] [b]Below 20% charge[/b]: the fridge switches off and tells whoever turned it on; switch it back on yourself after charging. It cannot be switched on below 20% either, unless a charge cable is in. With Sentry Mode on as well, the two together run the battery down to 20% and then both switch off.
[*] [b]While you are away[/b]: it keeps running, and the time is made up in one go when you come back to the car.
[*] [b]Empty it before removing[/b]: Uninstall is grey while anything is inside.
[/list]
[h3]Protection[/h3]
{{img:45-upg-bullbar-en.jpg}}
[list]
[*] [b]One of two[/b]: the Protection slot takes either a Reinforcement Kit or a Bull Bar Kit; to change, take the fitted one off first.
[*] [b]Reinforcement Kit[/b]: nothing shows on the outside; it soaks up about 600 points of damage (about 6 crashes into a wall at 40 km/h). Weight 10.
[*] [b]Bull Bar Kit[/b]: a tubular steel bull bar shows on the car; it soaks up about 1200 points (about 11 such crashes). Weight 20, which is heavy.
[*] [b]What it protects[/b]: doors, the hood and liftgate, windows and windshields, lights, the Drive Unit and the High Voltage Battery. Tires, brakes, suspension and seats are not covered.
[*] [b]Zombies[/b]: the kit takes the damage zombies do too; a window they break is put back within a game minute if the kit can pay for the whole pane. The windows stay, so Sentry keeps sending knocking notices until the kit runs out.
[*] [b]How it works[/b]: damage lands as usual and the kit gives it all back (usually at once in a crash, else within a game minute), losing 1% for every 6 points on the Reinforcement Kit, every 12 on the Bull Bar Kit. A broken window or light is put back as the kit last left it, only if the kit can pay for all of it; not one you break with the Smash action or take off yourself (one broken with a weapon is). When the kit runs short, the last part is only partly restored; at 0% it stops protecting but stays on the car.
[*] [b]Repair[/b]: the kit's condition, under Upgrades in Vehicle Mechanics, is what it has left. To repair it, take it off and right-click it in the inventory: the Reinforcement Kit takes a Welding Torch and Steel Sheets (Welding 3), the Bull Bar Kit a Welding Torch and Iron Pipes (Welding 5). As in vanilla, each repair gives back less than the last.
[*] [b]Looks by car[/b]: on the Model Y, Model Y L, Model 3 and Model S the Bull Bar Kit includes a roof rack; the Model X, Roadster, Roadster Rocket, Cybercab and Cybertruck get none (the Cybertruck's Roof Rack is a separate upgrade, see below); the Semi only has the bar at the front.
[/list]
[h3]Roof Rack (Cybertruck)[/h3]
[list]
[*] [b]Where it is[/b]: Cybertruck only, holds 60, weight 15; choose one of three looks: Basket (railed tube basket over the cabin), Platform (flat slatted deck with front fairing over the cabin), or Bed Rack (trapezoidal rack from rear doors to tailgate, T-slotted steel sides, non-lighting rear lamp pod).
[*] [b]Reaching it[/b]: Basket/Platform from any door; Bed Rack from the rear doors or bed sides (not front doors or tailgate); never from inside. No lock: anyone can reach it, even on a locked truck. With VehicleManager, claimed trucks follow Trunk permission client-side only (not enforced by the server for item transfers; removal checks Salvage on the server).
[*] [b]Fitting and removing[/b]: at the driver's door, with a Wrench or Ratchet Wrench; Uninstall is grey while anything is inside. Theft works as for Protection.
[*] [b]Sentry Mode[/b]: it does not watch the rack: taking from the rack does not trigger it.
[/list]
[h3]Getting them[/h3]
You learn each recipe automatically at its level; craft next to a work surface such as a table.
[table]
[tr][th]Recipe[/th][th]Tools (kept)[/th][th]Materials[/th][th]Makes[/th][/tr]
[tr][td]Make Reinforcement Kit (Welding 3)[/td][td]Welder Mask, Screwdriver[/td][td]Welding Torch 4 uses, Steel Sheet 2, Steel Sheet - Small 2, Screws 8[/td][td]Reinforcement Kit 1[/td][/tr]
[tr][td]Make Bull Bar Kit (Welding 5)[/td][td]Welder Mask, Wrench, Sheet Metal Snips or Hacksaw[/td][td]Welding Torch 10 uses, Iron Pipe 6, Steel Rod 4, Steel Sheet - Small 2, Nuts and Bolts 6[/td][td]Bull Bar Kit 1[/td][/tr]
[tr][td]Make Car Fridge (Electrical 4)[/td][td]Screwdriver, Pliers[/td][td]an empty Cooler 1 (any of the five kinds), Scrap Electronics 4, Electrical Wire 4, Screws 4[/td][td]Car Fridge 1[/td][/tr]
[tr][td]Make Cybertruck Roof Rack (Basket), Make Cybertruck Roof Rack (Platform), Make Cybertruck Roof Rack (Bed Rack) (Welding 4)[/td][td]Welder Mask, Wrench, Sheet Metal Snips or Hacksaw[/td][td]Welding Torch 6 uses, Iron Pipe 4, Steel Rod 6, Nuts and Bolts 4[/td][td]Cybertruck Roof Rack of that look 1[/td][/tr]
[/table]
[list]
[*] [b]Loot[/b]: Reinforcement Kits and Bull Bar Kits turn up on mechanic shop shelves, in the metalwork aisle of tool stores, in garages, and in mechanics and metalwork crates; Car Fridges in camping stores, car supply stores and electronics stores, now and then in mechanic shops and garages; Cybertruck Roof Racks (all three looks, equally likely; loot respawn adds Baskets only) in car supply stores, now and then in mechanic shops, camping stores, garages and mechanics and camping crates. New cars come without them.
[/list]
=== 🧰 With other mods
[h3]Vehicle Manager[/h3]
{{img:19-vm-menu-en.jpg}}
[list]
[*] [b]Claimed car[/b]: only Vehicle Manager's permissions count; carrying this car's key, key card or phone key no longer counts by itself.
[*] [b]Unclaimed car[/b]: this mod's rules apply; carry the key and you can use it.
[*] [b]Vehicle Manager menu[/b]: right-clicking a Tesla's Vehicle Manager menu adds Open Tesla App (only while you carry a phone key paired with it).
[*] [b]Cars not loaded[/b]: cars you claimed, and cars shared with you with the Location permission, show their last record in the app.
[*] [b]App car list[/b]: Teslas you claimed or that are shared with you are listed even before they are added to this phone (tagged Vehicle Manager), with their position; their remote buttons are dimmed.
[/list]
{{img:20-vm-app-en.jpg}}
[table]
[tr][th]Action[/th][th]Vehicle Manager permission[/th][/tr]
[tr][td]Key card tap, app lock / unlock / Lock Sound, flash, honk, Sentry on / off, app falcon wing doors, the Cybercab's doors and the soft top, the Roadster Rocket's app Wing, dashboard doors other than your own / soft top / rear wing, Bioweapon Defense Mode[/td][td]Ride[/td][/tr]
[tr][td]App or dashboard liftgate / trunk / tonneau cover, and unlocking them together from inside or via phone key[/td][td]Trunk[/td][/tr]
[tr][td]Switching the Car Fridge (right-click outside the car, or V → Tesla Controls); taking things from or putting things on the Cybertruck's Roof Rack[/td][td]Trunk[/td][/tr]
[tr][td]App or dashboard frunk / hood, and unlocking the hood together from inside or via phone key[/td][td]Repair or Salvage[/td][/tr]
[tr][td]Taking off Protection, the Car Fridge or the Roof Rack[/td][td]Salvage[/td][/tr]
[tr][td]Plugging in or unplugging, the charge card, picking up or rotating a charger with the car plugged in, app stop / start charging[/td][td]Fuel (except the charger owner's unplug, charge card Stop, pick-up and rotate, see the FAQ; not the app)[/td][/tr]
[tr][td]App location and status[/td][td]Location[/td][/tr]
[tr][td]App Summon, Chill, thrusters (the four moves from the driver's seat and the app stunts)[/td][td]Drive[/td][/tr]
[tr][td]Setting up a new phone key without the key card[/td][td]Owner (cannot be shared)[/td][/tr]
[/table]
[h3]Minidoracat MiniMap[/h3]
{{img:21-minimap-nav-en.jpg}}
[list]
[*] [b]Car markers[/b]: the minimap and its world map show every Tesla on your phone (where the app last saw it); a marker fades after 10 minutes without a look in the app.
[*] [b]Navigate to Car[/b]: on the app's Location page, sets the minimap's destination to your car.
[*] [b]No double markers[/b]: a car Vehicle Manager already draws is not drawn again.
[/list]
[h3]Minidoracat MiniMap - AutoDrive[/h3]
{{img:22-summon-en.jpg}}
[list]
[*] [b]Summon[/b]: the app hands the driving to AutoDrive and the car drives itself to you; see Summon.
[/list]
{{img:01b-fsd-en.jpg}}
[list]
[*] [b]FSD view[/b]: while the car drives itself, the card draws its route and the cars and zombies around it; when you drive, it still shows what is ahead.
[*] [b]Dashboard spot[/b]: AutoDrive's cards sit above the Tesla dashboard by themselves.
[/list]
[h3]Project Viewpoint (3D view)[/h3]
{{img:31-viewpoint-en.jpg}}
[list]
[*] [b]Cabin details[/b]: sit in a Tesla and you see stitched seats, each car's own steering wheel modelled on the real one (the Cybercab has none), the centre screen with a map, air vents, cup holders, the phone mount, floor mats and the rear-view mirror; in all ten cars and every seat.
[*] [b]Only the car you sit in[/b]: other cars keep the plain look, with a dark grey cabin.
[*] [b]Nothing changes without it[/b]: players without Project Viewpoint see the same picture and get the same performance as before.
[*] [b]Can vanish for a moment in multiplayer[/b]: when a part on the car you sit in is installed, removed or repaired, the details disappear and come back within one in-game minute.
[*] [b]No charge cable[/b]: Project Viewpoint's 3D view does not draw the charge cable; switch back to the vanilla view to see it.
[/list]
=== 🧰 Power mods and livery packs
[h3]Plysken Solar Revolution (solar)[/h3]
[list]
[*] [b]A battery bank works like a generator[/b]: a bank that is on and still has charge powers Wall Connectors and Superchargers in its range; a Mobile Connector or Supercharger within 2 tiles of the bank, on the same floor, counts as plugged straight into it.
[*] [b]It takes the bank's charge, not fuel[/b]: charging and the car's own loads while plugged in come out of the bank, about 83 Ah per kWh, scaled by PSR's consumption multiplier and this mod's Charging fuel multiplier (0 = free); banks on one network share the cost.
[*] [b]A plugged-in car can drain the bank[/b]: charging keeps nothing back for the house; until the car reaches its target it draws the bank down to empty, and the house goes dark at night. To keep power for the house, lower the target or unplug.
[*] [b]Bank empty[/b]: leave the car plugged in. Once the bank has power again, open the charging card to resume charging or wait for the next check (up to one in-game hour while both the car and charger are loaded). The charger won't bill the bank for time it knew the power was out.
[*] [b]While its backup generator runs[/b]: that bank powers no charger (PSR does not count its loads either); chargers within range of a running generator run on its fuel instead, and ones farther away have no power, even with the house lit. A charger powered by another bank on the same network still shares the cost across the whole network.
[/list]
[h3]Immersive Solar Arrays [B42 MP] (solar)[/h3]
[list]
[*] [b]A battery bank works like a PSR bank above[/b]: the same range, the same 2 tiles counting as plugged straight in, the same pause when empty, and the same switch to the generator's fuel while its backup generator runs.
[*] [b]It takes the bank's charge, not fuel[/b]: about 83 Ah per kWh, scaled by this mod's Charging fuel multiplier (0 = free) but not by PSR's consumption multiplier; each bank pays for itself.
[*] [b]A plugged-in car can drain the bank[/b]: the house goes dark at night; once the sun charges the bank again, charging resumes by itself. To keep power for the house, lower the target or unplug.
[*] [b]Only this version[/b]: the other ISA versions on the Workshop fail to load or cannot make batteries on the current game version; their banks still run chargers on generator fuel.
[/list]
[h3]Live Wire (off-grid power)[/h3]
[list]
[*] [b]Charge inside an inverter's area[/b]: while a Live Wire inverter is on and has power, Wall Connectors and Superchargers on the house wiring in its area, and Mobile Connectors indoors, have power; one outdoors can be wired straight to the inverter with Live Wire's own wiring (Electrical 3 and electric wire).
[*] [b]It uses Live Wire's power, not fuel[/b]: the charger counts as a load on the inverter and comes out of its batteries and production; this mod's Charging fuel multiplier applies too (0 = free). Live Wire's backup generator is run by Live Wire, and chargers never burn its fuel directly; while Live Wire has no power (say the backup is set to manual and off), chargers next to that generator have none either.
[*] [b]Power follows the network's capacity[/b]: up to 80% of the network's capacity, less what your other appliances draw, so it is slower than the grid: about 1.2 kW on one inverter, 3.6 kW on an inverter cabinet. Turn on another appliance and it slows down within 10 in-game minutes; a big load all at once (more than the roughly 20% left over, water pumps included) can still trip the inverter before it does; after a trip, switch the extra load off before you reset it, and charging resumes within one in-game hour.
[*] [b]Several cars on one network[/b]: the first plugged in comes first, the next gets what is left; with nothing left it waits until the first is full or unplugged.
[*] [b]Not enough power[/b]: with the batteries empty or no headroom left, charging pauses and the charging card says there is no power; it resumes by itself within 10 in-game minutes once there is.
[*] [b]Unplug or press Stop before you leave[/b]: once you are far away and the area is unloaded, Live Wire keeps drawing the last power level, even after the car is full, until you come back and it settles. Before a long trip away, unplug or press Stop on the charging card.
[*] [b]Which power comes first[/b]: the grid when it is on, else Live Wire, then a generator.
[/list]
[h3]Livery packs[/h3]
[list]
[*] [b]What they are[/b]: separate mods that add special looks to these cars (police, taxi, camouflage, a company fleet). Each livery is its own car: it drives, charges, locks and shows in the Tesla app like the factory car, and the app shows the livery's name.
[*] [b]Light bar[/b]: a livery can carry a light bar on the roof (every car but the two Roadsters), red and blue, all red or all blue; its lights and siren work from the V radial menu like a vanilla police car's.
[*] [b]Push bar and taxi sign[/b]: a Cybertruck, Model 3, Model Y or Model X livery can carry a police push bar on the front (looks only; the Bull Bar Kit replaces it while fitted), and a Model 3 livery a yellow TAXI sign on the roof that lights with the headlights, instead of the light bar.
[*] [b]The pack's own parts[/b]: a pack can also bring parts it made itself (a rear wing, a roof LED bar); lamp faces on them light up with the headlights. If the pack supports it, parts that overlap the Bull Bar Kit or a Cybertruck roof rack hide themselves while it is fitted.
[*] [b]Semi and trailer liveries[/b]: a pack's Semi and 53 ft trailer liveries park in long parking lots alongside the factory ones, at the share the pack sets.
[*] [b]Do not remove a pack from a running save[/b]: the game turns that pack's cars into other random cars and what was in the front trunk is lost; putting the pack back does not bring them back.
[*] [b]Make your own[/b]: draw five flat pictures of the car and the web tool builds the mod. Guide: https://github.com/Minidoracat/MinidoracatTeslaFor42/blob/main/docs/livery/README.md
[/list]
=== ⚙️ Sandbox options and defaults
On the Tesla Collection page of the sandbox settings.
[table]
[tr][th]Option[/th][th]Default[/th][th]Range[/th][th]What it does[/th][/tr]
[tr][td]Range multiplier[/td][td]1.0[/td][td]0.25–10.0[/td][td]How far a full battery drives; 1.0 = as far as a full tank in a vanilla car of the same class; vanilla Gas Consumption scales it too[/td][/tr]
[tr][td]Battery wear multiplier[/td][td]1.0[/td][td]0–10.0[/td][td]How fast energy use wears High Voltage Battery condition; 1.0 = 1% per full factory charge used plus one extra on hitting 0, stopping at 1%; 0 = no electrical wear[/td][/tr]
[tr][td]Battery condition capacity loss[/td][td]0.5[/td][td]0–1.0[/td][td]Share of capacity lost at 1% condition; 0.5 = 75% capacity at 50% condition and about 50% at 1%; 1 = direct 1:1 scaling; 0 = condition does not affect capacity (0% still cannot be used)[/td][/tr]
[tr][td]Charging speed multiplier[/td][td]1.0[/td][td]0.1–10.0[/td][td]1.0 = official charger power (Wall Connector 11.5 kW, Mobile Connector 7.6 kW, Supercharger up to 250 kW, 325 kW for the Cybertruck, 152 kW for the Cybercab, 500 kW for the Roadster Rocket and 1,200 kW for the Semi; the Roadster at most 16.8 kW from any charger); the Cybertruck's Powershare 11.5 kW and bed outlet 9.6 kW limits and the Roadster's 16.8 kW scale with it too[/td][/tr]
[tr][td]Charging fuel multiplier[/td][td]1.0[/td][td]0–10.0[/td][td]Generator fuel a Tesla burns, charging and the car's own loads while plugged in; 1.0 = about one tank for a full charge at the default Generator Fuel Consumption, 0 = no fuel[/td][/tr]
[tr][td]Camp Mode battery limit[/td][td]20[/td][td]10–20 (%)[/td][td]Below this charge Camp Mode cannot turn on, and while camping it turns off[/td][/tr]
[tr][td]App Bluetooth range after power cut (tiles)[/td][td]50[/td][td]0–64[/td][td]After the power goes out the app reaches the car within this many tiles only (1 tile = 1 m), Summon included; no limit while the grid is up; 0 = no link after the power cut[/td][/tr]
[tr][td]Semi and trailer spawn chance[/td][td]1.5[/td][td]0–100 (%)[/td][td]Rolled once per long parking lot: the chance of a parked Semi; the 53 ft trailer is rolled separately at twice this chance, and the two are never hitched; 0 = none[/td][/tr]
[tr][td]Roadster thrusters[/td][td]On[/td][td]On / off[/td][td]The Roadster Rocket's kickflip, backflip, boost, flight and the automatic soft landing; off, none of them work (neither from the driver's seat nor the app), and the car still drives[/td][/tr]
[tr][td]Thruster flight time (seconds)[/td][td]8[/td][td]2–120[/td][td]A full air tank lasts this many seconds of flight[/td][/tr]
[tr][td]Unlimited flight[/td][td]Off[/td][td]On / off[/td][td]On, flying uses no air and lasts until you land; kickflip, backflip, boost and the soft landing still use air[/td][/tr]
[tr][td]Thruster tank refill time (game minutes)[/td][td]30[/td][td]1–1440[/td][td]How long an empty air tank takes to fill[/td][/tr]
[tr][td]Thruster tank refill energy (kWh)[/td][td]40[/td][td]0–150[/td][td]Energy a full refill takes from the High Voltage Battery; 0 = refilling is free. Off a charger, it stops refilling once the battery is below 5%[/td][/tr]
[/table]
Options elsewhere that also affect Teslas:
[table]
[tr][th]Option[/th][th]Where[/th][th]Effect[/th][/tr]
[tr][td]Summon range (tiles), default 64[/td][td]AutoDrive sandbox[/td][td]How far the app's Summon reaches; 0 turns Summon off[/td][/tr]
[tr][td]Virtual key for owners, default on[/td][td]Vehicle Manager sandbox[/td][td]Off: an owner without the key card cannot set up a new phone key[/td][/tr]
[tr][td]Gas Consumption[/td][td]Vanilla sandbox[/td][td]Multiplies the charge driving and Summon use (Range multiplier divides it): 2 = half the range, 0 = driving uses no charge; climate, Camp Mode and Sentry use the same as before[/td][/tr]
[tr][td]Generator Fuel Consumption[/td][td]Vanilla sandbox[/td][td]Multiplies with Charging fuel multiplier: how much generator fuel charging and the car's own loads burn[/td][/tr]
[tr][td]Electricity Shutoff[/td][td]Vanilla sandbox[/td][td]Once the grid is down, the app works over Bluetooth only (App Bluetooth range after power cut, 50 m by default)[/td][/tr]
[tr][td]SpeedLimit, default 70[/td][td]Multiplayer server settings[/td][td]Teslas, like vanilla cars, cannot go faster[/td][/tr]
[/table]
=== ⚠️ Known limitations
[list]
[*] [b]No grid in player-built houses[/b]: they do not count as rooms, so a charger there needs a generator.
[*] [b]Sentry only sees the vanilla tow hitch[/b]: other mods' ways of hauling a car off (lifting it onto a flatbed, for one) do not set it off.
[*] [b]Broken windows take a moment[/b]: a window broken by zombies or a crash sounds within about a game minute, and the notice names nobody.
[*] [b]The Cybertruck's roof lights[/b]: the strip itself does not glow; what lights up is the ground ahead.
[*] [b]Powershare's reach[/b]: it follows the vanilla generator sandbox settings and cannot be set apart for the Cybertruck.
[*] [b]Double notices[/b]: with Vehicle Manager, one event may bring both its parking guard notice and a Sentry notice.
[*] [b]Summon[/b]:
[list]
[*] The pick page has a fixed zoom; a pin close to the car overlaps the car and player markers
[*] In split screen only the first player can summon
[*] Players who come within 120 tiles after a summon started do not hear that summon
[/list]
[*] [b]Multiplayer accounts[/b]:
[list]
[*] Before upgrading, stop the server and back up the world and private records. Sentry, Camp and offline alerts use the main player's case-sensitive login name, not a Steam account link. You can collect old alerts even without a prior link. Read alerts stay read. Phone pairings, ownership and vehicle shares stay the same
[*] Split-screen players 2–4 do not inherit the main player's owner alerts, charger ownership or admin rights. The usual rules for physical keys, pairing with a key card and moving an unplugged charger still apply
[*] Without Vehicle Manager or on an unclaimed car, the usual key rules apply. On a claimed car, only the main player with the corresponding Vehicle Manager permission can use app controls, Sentry, Camp, plug in or pair without a key card. Charger owners can still unplug the cable
[*] A change of login name on the same character suspends account privileges. Respawning or reconnecting starts a fresh check. The mod cannot distinguish a recreated account with the same name or identify the original user in every respawn or player-hosted game. Do not reassign old login names
[/list]
[*] [b]The Semi and the 53 ft trailer[/b]:
[list]
[*] With cargo in the trailer, braking hard from about 105 km/h now and then swings the trailer out; it did not come loose or roll over in testing, and a full stop from 60 km/h sways it 2° at most
[*] Hitting something like a roadblock while towing can unhitch the trailer at that moment; hitch it again
[*] Sentry does not report anyone taking things from the towed trailer's storage
[*] With the view under a gas station canopy, the part of the trailer under the canopy is not drawn
[*] Pressing V on the other side of a wall, near the fifth wheel of a Semi with its trailer hitched, opens the Semi's radial menu
[/list]
[*] [b]Thrusters (Roadster Rocket)[/b]:
[list]
[*] Holding Space all through take-off sometimes keeps it from taking off (no air is used); let go and try again
[*] A pay phone and the like stops a flying car and slows it right down; flying into the edge of a building's roof can push the car up
[*] Landing on something low beside a house can leave the car resting at a tilt
[*] With less than a third of a tank, a fall from high up gets no automatic soft landing
[*] Multiplayer: when the player at the controls (the driver, or whoever called an app stunt) drops out mid-air, the car hangs in the air for a while (about 22 seconds in tests of an app stunt), then the nearest player within 70 tiles takes over and lands it; with nobody near, it stays up until someone comes close
[*] Multiplayer: an app stunt called just after someone else started the car remotely may switch the motor off when the stunt ends
[/list]
[*] [b]One console line[/b]: in multiplayer the driver's console gets a container already has id line on each start; it is vanilla (normal cars too), and no key is duplicated or lost.
[/list]
=== ❓ FAQ: keys, summon and permissions
[h3]Where do I find a phone?[/h3]
[list]
[*] The Smartphone only comes from loot: most common in electronics stores, sometimes in mall and store electronics, office desks and bedside tables; a newly spawned Tesla has a one-in-four chance of one in its glove box (on the driver's seat in the Semi).
[*] There is no recipe and you do not spawn with one; the vanilla cordless phone cannot be paired.
[/list]
[h3]I lost my key card. What now?[/h3]
{{img:18-hotwire-pair-en.jpg}}
[list]
[*] [b]You have a phone key[/b]: it is your spare key: door handles, starting from a bag and the app all still work.
[*] [b]The car is claimed in Vehicle Manager[/b]: the owner can sit in it and set up a new phone as the phone key (the server needs Vehicle Manager's Virtual key for owners on; shared players still need the card); the owner and anyone allowed to drive can also unlock and start it with Vehicle Manager's virtual key.
[*] [b]Neither[/b]: hotwire it like a vanilla car; without Vehicle Manager, sit in the hotwired car and set up a new phone as the phone key, and the app and Summon work again. Admins can get a key from the mechanics window's cheat options. With Vehicle Manager installed, an unclaimed car with both the card and the phone lost cannot pair a new phone.
[/list]
[h3]Does the key card protect my car?[/h3]
[list]
[*] No: key cards and phone keys work like vanilla keys; an unclaimed car opens for whoever holds them. To protect it, claim it with Vehicle Manager.
[/list]
[h3]What can I do without the key?[/h3]
{{img:17-locked-menu-en.jpg}}
Without Vehicle Manager:
[list]
[*] [b]Car unlocked[/b]: plug in or unplug the charge cable, set the target or stop charging on the charge card, and pick up or rotate a charger the car is plugged into.
[*] [b]Car locked[/b]: all of that needs this car's key; the menu is grey and says The car is locked: you need this car's key, and the server refuses too.
[*] [b]Vehicle Mechanics[/b]: on a locked car without its key the mechanics window does not open: your character walks to the front, stops, and The hood is locked shows overhead; the hood stays shut.
[*] [b]After hotwiring[/b]: it counts as the key in the ignition: plug in, unplug and use the charge card whether it is locked or not; sitting in it you can turn on Camp Mode and set up a phone as its phone key.
[*] [b]Not for Sentry[/b]: hotwiring alone does not make you the owner; a stranger's hotwire still sounds the alarm, tells the owner and cannot turn Sentry off. Setting up a phone key in the hotwired car, though, is like carrying its key, so that player can turn Sentry off; for real theft protection use Vehicle Manager.
[*] With Vehicle Manager: its rights decide, locked or not, hotwired or not.
[/list]
[h3]Someone else's car is plugged into my charger. What now?[/h3]
[list]
[*] [b]Who owns a charger[/b]: whoever placed it, and the owner and members of the safehouse it stands in.
[*] [b]The owner can[/b]: unplug the cable, press Stop on the charge card, and pick up or rotate the charger, whether that car is locked or not, with or without Vehicle Manager.
[*] [b]The owner cannot[/b]: plug in a car they have no right to, or change that car's target or resume its charging.
[/list]
[h3]What does Summon need?[/h3]
[list]
[*] Minidoracat MiniMap - AutoDrive (with the MiniMap), an Autopilot Module in the car, and this car's phone key on you.
[*] Nobody in the car, not plugged in, within range; a grey button says why.
[*] With Vehicle Manager, the Drive permission for that car.
[/list]
[h3]With Vehicle Manager, who decides permissions?[/h3]
[list]
[*] Claimed car: Vehicle Manager alone (see the table in With other mods); someone who picks up the key card or phone key cannot unlock it or turn Sentry off.
[*] Unclaimed car: this mod's key rules.
[*] Exception: the walk-away lock with the phone key only ever locks, and does not ask Vehicle Manager.
[/list]
=== ❓ FAQ: charging, the app and removal
[h3]Why does the charger have no power?[/h3]
{{img:16-mobile-nopower-en.jpg}}
[list]
[*] Wall Connector on the grid: its square or one next to it must be inside a house, and the grid still up.
[*] Wall Connector after the power cut: a running, fuelled generator nearby (the vanilla generator range).
[*] Mobile Connector: indoors where there is power; anywhere else within 2 tiles of a running, fuelled generator, also when the server turns off Generator Working in Exterior. Outdoors in a generator's range with no generator next to it there is no power, and right-clicking it shows a grey line saying so.
[*] Supercharger: like a gas pump, it has power outdoors on the grid; after the power cut it needs to be within a generator's range or within 2 tiles of a running, fuelled generator. With no power, right-clicking it shows a grey line saying so.
[*] With Live Wire: on the house wiring inside an inverter's area that is on and has power; outdoors, wire it to the inverter with Live Wire's wiring. With no headroom left (other appliances already use 80% of the capacity) the charge card says there is no power; see Power mods and livery packs.
[*] The charge card shows the current source.
[/list]
[h3]Why won't it drive while plugged in?[/h3]
[list]
[*] Like the real car, it stays in P while the cable is in; unplug it and drive away.
[/list]
[h3]The Cybercab won't plug in at a Supercharger?[/h3]
[list]
[*] Its charge port is at the back, so nose-in the cable does not reach and the menu says The cable does not reach the car; reverse into the stall with the tail to the post and it plugs in.
[/list]
[h3]The app buttons are grey, or it only shows the last record?[/h3]
[list]
[*] After the power cut it is Bluetooth only, within 50 m (servers can change it in the sandbox: App Bluetooth range after power cut); a car outside the loaded area also shows its last record only.
[*] With Vehicle Manager, buttons you have no permission for do not work.
[/list]
[h3]Why won't the thrusters work?[/h3]
[list]
[*] Only the Roadster Rocket has them, and you must be in the driver's seat with the car started.
[*] A greyed-out move in the radial has the reason underneath; see the refusal table in the Thrusters section. The most common are not enough air (wait for the refill), something in the way ahead or overhead (move somewhere open) and the charge cable plugged in.
[*] The server may have turned off Roadster thrusters in the sandbox.
[/list]
[h3]I added the mod mid-save and see no Teslas, phones or Superchargers?[/h3]
[list]
[*] Teslas appear only in areas loaded for the first time after that, and phones only in containers nobody searched yet, so go somewhere new. The Semi and the 53 ft trailer are the exception: parking lots you already visited get them too, once. The gas stations' Superchargers are different as well: stations you already visited get theirs the next time they load, and with Electrical 6 you can make one.
[/list]
[h3]What should I do before removing this mod?[/h3]
[list]
[*] [b]Back up the save first[/b]: once the save is loaded without this mod and saved, the changes below stay in it, and adding the mod back does not undo them.
[*] [b]Items vanish[/b]: key cards, phones, phone keys, drive unit parts, chargers not yet placed and upgrades not yet fitted (Car Fridge, Reinforcement Kit, Bull Bar Kit, Roof Rack) vanish on the next load, in inventories, containers and cars alike; they do not turn into other items, and vanilla items stay. An offline player loses them the next time they log in.
[*] [b]Teslas become other vehicles[/b]: each car stays on its spot facing the same way, but its type is picked at random from every vehicle with wheels, vanilla, wrecked or from other mods (tests turned them into vans, a wrecked pickup and sedan, and another mod's utility truck). The new car's gas tank slot is empty, with no tank and no fuel, and its keys are gone too: treat it like a car whose key was lost.
[*] [b]The replacement car keeps the Tesla's pulling power[/b]: the engine force is saved with the car, so the new type drives with the Tesla's force, not its own (tested: a Model Y became a van at 626 hp where that van has 400; a Model 3 left in Chill became a pickup at 310 hp where that pickup has 420). Its top speed is the new type's. An admin's full vehicle repair sets the force back to the new type's.
[*] [b]Things in the car[/b]: whatever is in the Front Trunk is always lost (vanilla cars have no such slot). Rear Trunk, seats and glove box: one that somebody opened keeps its contents if the new type has the same slot; one nobody ever opened is emptied and refilled with the new type's random loot. If the new type lacks the slot, its contents are lost too. Upgrades fitted to the car are lost as well, the Car Fridge with the food in it and the Cybertruck's Roof Rack with whatever is on it.
[*] [b]Placed chargers[/b]: Wall Connectors, Mobile Connectors and Superchargers (the gas stations' too) turn into invisible objects that cannot be picked up and stay on that square without blocking it; a plugged cable disappears too.
[*] [b]A Cybertruck's Powershare[/b]: turn it off first; one powering the home at save time stays as a vanilla generator (vanilla noise, draws zombies) until its fuel runs out, 30 days at most.
[*] [b]The server's Tesla data[/b]: app records, offline notices and phone pairings are in gos_MinidoracatTeslaApp.bin in the save folder, the charger list in gos_MinidoracatTeslaCharger.bin. Without the mod the game neither reads nor changes them; leaving them there is harmless.
[*] [b]Steps for server admins[/b]:
[olist]
[*] Tell players to unplug the cables, pick up their chargers (the picked-up chargers vanish later too, but no blank object is left on the square), turn off their Cybertrucks' Powershare, and move anything they want to keep out of the Teslas' Front and Rear Trunks, Cargo Beds, Roof Racks, seats, glove boxes and Car Fridges.
[*] Shut the server down and back up the whole save folder Zomboid/Saves/Multiplayer/<server name>/.
[*] In the server settings file Zomboid/Server/<server name>.ini, remove MinidoracatTeslaFor42 from Mods= and this mod's Workshop ID from WorkshopItems=.
[*] Start the server. Players join as usual; the server console shows extra lines such as cannot create item and item == null, skipped bytes for the dropped Tesla items, which are not errors.
[/olist]
[*] [b]Single player[/b]: back up the save, remove this mod from that save's mod list, then load it.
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
[*] [b]Translations[/b]: please report translation issues.
[/list]
