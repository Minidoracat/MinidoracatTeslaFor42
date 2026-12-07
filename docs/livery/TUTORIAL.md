# Tutorial: make a black-and-white police Cybertruck

[繁體中文](TUTORIAL_ZH.md)

This walk-through goes from an empty template to the car in your game. The full rules for every field are in the
[author guide](README.md); this page only walks the path once.

![The result: a black-and-white police Cybertruck in game, next to a factory Cybertruck](tutorial/result.jpg)

## What you need

- Project Zomboid Build 42 with [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237)
  subscribed (`42.22.2-0.16.0` or later).
- An image editor with layers that saves transparent PNG (Krita, GIMP, Photopea, Photoshop all work).
- To try the tool without drawing, download the five example views
  ([left](tutorial/sample/left.png), [right](tutorial/sample/right.png), [top](tutorial/sample/top.png),
  [front](tutorial/sample/front.png), [rear](tutorial/sample/rear.png)) and skip to step 3.

## Step 1: pick the car and download the templates

Open the tool: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

It runs in your browser and uploads nothing. Language and light / dark theme are at the top right.

![Step 1 on screen](tutorial/en/step1.png)

1. **Car Model**: choose `Tesla Cybertruck (Cyberbeast)`.
2. **Base Paint (Unpainted Areas)**: choose `Stealth Black`. Everything you do not paint gets this colour, so a
   black-and-white police car only needs its white parts painted.
3. **Paint Finish**: choose `Gloss` (a Cybertruck starts on `Stainless`).
4. Click **Download 5 Wireframe Templates (.zip)** and unzip it. You get `cybertruck_template_left.png` and the right,
   top, front and rear templates.

## Step 2: paint on the templates

A template looks like this. The body (light) is where paint goes; glass, lights, wheels and the dark grey trim stay
factory whatever you paint on them.

![The left view template](tutorial/template-left.png)

Open the template in your editor, **add a new layer** and paint on that layer:

![A layer over the template: white door panel, POLICE, a badge, LOUISVILLE](tutorial/paint-layers.png)

When you are done, **hide the template layer** and save as PNG. The saved image holds only what you painted; the rest
is transparent (the grey checker below is transparency):

![The exported image: only the painted parts, the rest transparent](tutorial/paint-export.png)

Do the same for all five views. Keep in mind:

- Keep each image at the template's size. Do not crop or scale it.
- The right view is the car seen from its right side: write text the normal way round, not mirrored.
- You may leave a view out; that side stays the base paint.
- Keep text large: at least 64 px tall on the template, or it blurs in game.
- Keep `left`, `right`, `top`, `front` or `rear` in each file name: the tool uses it to put the image in its place.
- More in the author guide, "[Drawing tips](README.md#drawing-tips)".

## Step 3: drop the images in and check the preview

![Step 3 on screen](tutorial/en/step3.png)

1. Drag all five PNGs at once onto **Drop up to 5 PNGs here together** (or click **Choose Files** and pick them).
2. Each image lands in its slot by its file name. A slot also takes a single image: drag it there or click its
   **Browse**.
3. Tick **Include Police Lightbar** to get the light bar and siren on the roof; the **Lens colours** menu under it
   keeps **Red / blue (police)** or switches to **Red / red (fire)** or **Blue / blue (ambulance)**. The next row,
   **Include Police Push Bar**, adds a push bar on the front bumper (Cybertruck, Model 3, Model Y, Model X); this
   example leaves it unticked. A Model 3 also has **Include Taxi Roof Sign**.
4. The preview on the right updates by itself. **3D Car Preview** shows the car: drag to turn it, scroll to zoom.
   Gloss and matte only come close to the game's look.
5. **Flat Texture** shows the whole skin laid flat, as the game uses it. If something sits in the wrong place, fix it
   in your editor and drop the image again.

## Step 4: name it and download

![Step 4 on screen](tutorial/en/step4.png)

1. **In-Game Display Name**: for example `Louisville Police` (shown in the phone app and on the gauge).
2. **Livery ID Suffix**: for example `Patrol`.
3. **Mod ID**: for example `MyPoliceTesla`. Letters, digits and underscores only.
4. **Mod Name (optional)**: for example `My Police Tesla`. Players see it in the game's mod list; left blank, it is
   the Mod ID.
5. The box below shows this car's id in game: `Base.MyPoliceTesla_Cybertruck_Patrol`.
6. Click **Download Mod Pack (.zip)**.
7. A green box tells you where to unzip it and repeats the vehicle id for spawning.
8. For more liveries in the same pack (same car or another one), click **+ Add Another Livery to Pack** before you
   download: this livery goes to the list, the two names clear, and you make the next one from step 1.
   **Download Mod Pack (.zip)** then puts the list and the livery on screen in one zip.

The Mod ID and the vehicle ids cannot change after you publish: changing them turns the cars in players' saves into
other cars. Choose them before you fill them in.

## Step 5: install it

Unzip into `%USERPROFILE%\Zomboid\mods\`. You should get:

```
Zomboid\mods\MyPoliceTesla\
├─ README.txt
├─ common\ …
└─ 42\
   ├─ mod.info
   └─ media\ …
```

Start the game and enable both **Tesla Collection** and your **My Police Tesla** in the mod list.

## Step 6: see the car in game

A livery pack does not put its cars in the world by itself. Spawn one first with the debug or admin vehicle spawner;
the vehicle id is `Base.MyPoliceTesla_Cybertruck_Patrol`.

![The result from four directions](tutorial/result.jpg)

It is a Cybertruck in every way: battery, charging, gauge, phone app and upgrades work as on the factory car, and only
the look differs. Press V for the radial menu to switch the light bar and the siren.

## Later: add liveries to the same pack

Keep the zip. To add more cars to it another day:

![Adding to a pack you made before](tutorial/en/step7.png)

1. Open the tool and, before you add anything, drop the old zip on **Already have a livery pack? Drop its .zip here
   to add more** (or click **Choose .zip**).
2. The Mod ID is locked to the pack's, so the cars already in players' saves keep their ids. **Clear Pack** unlocks
   it.
3. The old liveries come first in the list, marked "Loaded from" and the zip's name. They cannot be removed one by
   one: their cars in saves would turn into other cars.
4. Make the new livery (steps 1 to 4) and click **Download Mod Pack (.zip)**. Unzip it over the old folder in
   `Zomboid\mods\`. If you edited `mod.info` or `README.txt` by hand, the tool keeps your version and lists the lines
   it would have added; other files you put in the pack come back unchanged.

## Next

- Make the car appear in the world by itself (a police station car park, for example): author guide,
  "[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)".
- Read before you publish to the Workshop: "[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)"
  and "[6. Licence](README.md#6-licence)".
- The livery does not show, or the car does not behave like a Tesla: look for `livery <id> refused` in `console.txt`;
  the reasons are listed in section 2 of the author guide.
