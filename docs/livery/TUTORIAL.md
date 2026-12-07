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
4. Click the five **Template** buttons to download the left, right, top, front and rear templates.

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
- More in the author guide, "[Drawing tips](README.md#drawing-tips)".

## Step 3: drop the images in and generate the skin

![Step 3 on screen](tutorial/en/step3.png)

1. Drag each PNG onto its slot (or click **Browse**).
2. Click **Generate 2048x2048 Skin**.
3. The preview on the right is the whole car's skin laid flat. If something sits in the wrong place, fix it in your
   editor, drop the image again and generate again.

## Step 4: name it, add it to the pack, download

![Step 4 on screen](tutorial/en/step4.png)

1. Under **Mod Pack Builder (.zip)**, fill in **Mod ID**, for example `MyPoliceTesla`. Letters, digits and
   underscores only.
2. Fill in **Mod Name**, for example `My Police Tesla`. Players see it in the game's mod list.
3. Back above, fill in **Livery ID Suffix**, for example `Patrol`, and **In-Game Display Name**, for example
   `Louisville Police` (shown in the phone app and on the gauge).
4. Tick **Include Police Lightbar** to get the red-and-blue light bar and siren on the roof. The row below it,
   **Include Police Push Bar**, adds a push bar on the front bumper (Cybertruck, Model 3, Model Y, Model X); this
   example leaves it unticked. A Model 3 also has **Include Taxi Roof Sign**.
5. Click **Add to Mod Pack**. The list now shows `MyPoliceTesla_Cybertruck_Patrol`: that is this car's id in game.
6. For more liveries (same car or another one), go back to step 1; click **Add to Mod Pack** once for each.
7. Click **Download Mod Pack (.zip)**.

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

## Next

- Make the car appear in the world by itself (a police station car park, for example): author guide,
  "[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)".
- Read before you publish to the Workshop: "[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)"
  and "[6. Licence](README.md#6-licence)".
- The livery does not show, or the car does not behave like a Tesla: look for `livery <id> refused` in `console.txt`;
  the reasons are listed in section 2 of the author guide.
