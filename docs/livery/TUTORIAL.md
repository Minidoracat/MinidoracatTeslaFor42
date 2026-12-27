# Tutorial: make a black-and-white police Cybertruck

[繁體中文](TUTORIAL_ZH.md)

This walk-through goes from an empty template to the car in your game. The full rules for every field are in the
[author guide](README.md); this page only walks the path once.

![The result: a black-and-white police Cybertruck in game, next to a factory Cybertruck](tutorial/result.jpg)

There are two ways to make a livery:

- **Just a new colour**: pick a colour, name the livery and download. No image editor, no templates. The pink
  Cybertruck right below takes a minute.
- **With graphics**: paint on the car's templates in an image editor and drop the pictures into the tool. Steps 1 to
  6 make the police car this way.

Accessories (light bar, push bar, taxi sign) need no image editor either: you can add them to a plain colour.

## What you need

- Project Zomboid Build 42 with [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237)
  subscribed (`42.22.2-0.16.0` or later).
- For graphics only: an image editor with layers that saves transparent PNG (Krita, GIMP, Photopea, Photoshop all
  work).
- To try graphics without drawing, download the five example views
  ([left](tutorial/sample/left.png), [right](tutorial/sample/right.png), [top](tutorial/sample/top.png),
  [front](tutorial/sample/front.png), [rear](tutorial/sample/rear.png)) and skip to step 3.

## Quick start: a pink Cybertruck, no drawing

Open the tool: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

It runs in your browser and uploads nothing. Language, light / dark theme and this tutorial are at the top right (in
the **Menu** on a narrow screen).

![A pink Cybertruck named Pink, ready to download](tutorial/en/solid.png)

1. Under **Car & paint**, **Car Model**: choose `Tesla Cybertruck (Cyberbeast)`.
2. Click the **Custom** colour and type `#EE91AF`. The preview turns pink. Keep the **Paint Finish** the car starts
   on.
3. **Graphics & accessories (optional)** reads "Solid paint · no images needed": leave it closed.
4. Under **Name & Download**, **In-Game Display Name**: type `Pink`.
5. The tool fills in the IDs for you: a Mod ID such as `Paint_7K3M9Q` (`Paint_` and six random letters or digits)
   and the livery ID suffix `L01`. The vehicle ID under the preview reads like `Base.Paint_7K3M9Q_Cybertruck_L01`.
   You can change them under **Customize IDs & mod name** before you add the livery to the list or download it (step
   4 shows how).
6. Click **Download Mod Pack (.zip)**, then install and spawn the car as in steps 5 and 6.

## Step 1: pick the car and the paint, then download the templates

![Step 1 on screen](tutorial/en/step1.png)

1. **Car Model**: choose `Tesla Cybertruck (Cyberbeast)`.
2. **Base Paint (Unpainted Areas)**: click `Stealth Black`. Everything you do not paint gets this colour, so a
   black-and-white police car only needs its white parts painted. Each colour shows its name and hex code; you can
   also pick them with the keyboard.
3. **Paint Finish**: choose `Gloss` (a Cybertruck starts on `Stainless`).
4. In **Graphics & accessories (optional)**, open **Add graphics · templates & PNG**.
5. Click **Download 5 Wireframe Templates (.zip)** and unzip it. You get `cybertruck_template_left.png` and the right,
   top, front and rear templates. This zip is for drawing only: it is not a mod and does not install.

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

## Step 3: drop the images in, add accessories and check the preview

![Step 3 on screen](tutorial/en/step3.png)

1. Under **Add graphics · templates & PNG**, drag all five PNGs at once onto **Drop up to 5 PNGs here together** (or
   click **Choose Files** and pick them).
2. Each image lands in its slot by its file name. A slot also takes a single image: drag it there or click its
   **Browse**. If a picture is not the template's size, its slot says so and keeps the base paint until you replace
   it.
3. Open **Add accessories** and choose **Include Police Lightbar** to get the light bar and siren on the roof; the
   **Lens colours** menu keeps **Red / blue (police)** or switches to **Red / red (fire)** or **Blue / blue
   (ambulance)**. The light bar and the taxi sign share the roof, so you pick one of them or **No roof accessory**
   (a Model 3 also offers **Include Taxi Roof Sign**). **Include Police Push Bar** adds a push bar on the front bumper
   (Cybertruck, Model 3, Model Y, Model X); this example leaves it unticked.
4. The preview on the right updates by itself. **3D Car Preview** shows the car: drag to turn it, scroll to zoom, or
   use the buttons under **Rotation & zoom**. Gloss and matte only come close to the game's look.
5. **Flat Texture** shows the whole skin laid flat, as the game uses it. If something sits in the wrong place, fix it
   in your editor and drop the image again.

Changing the car clears the pictures (each car has its own templates); the tool asks before it does.

## Step 4: name it and download

![Step 4 on screen](tutorial/en/step4.png)

1. **In-Game Display Name**: `Louisville Police` (shown in the phone app and on the gauge).
2. Open **Customize IDs & mod name**. The tool has filled in a Mod ID and a suffix; this example replaces them:
   - **Livery ID Suffix**: `Patrol`.
   - **Mod ID**: `MyPoliceTesla`. Letters, digits and underscores only.
   - **Mod Name (optional)**: `My Police Tesla`. Players see it in the game's mod list; left blank, it is the Mod ID.
3. The vehicle ID under the preview is this car's ID in game: `Base.MyPoliceTesla_Cybertruck_Patrol`.
4. Click **Download Mod Pack (.zip)**. The line under the button reminds you that the car does not appear in the
   world by itself: you spawn it after installing.

The Mod ID and the vehicle IDs cannot change after you publish: changing them turns the cars in players' saves into
other cars. Change them before you first add the livery to the list or download it; after that the pack keeps them.

After the download a box tells you what to do next:

![The box after the download: unzip, enable both mods, spawn the car](tutorial/en/done.png)

- Where to unzip and the file to check (step 5), and the two mods to enable.
- **Spawn your vehicle**: how to spawn it (step 6), with the vehicle ID and a **Copy** button.
- Keep the zip: you need it to add more liveries to this pack later.
- **Adjust this livery and download again**: change something and download again. The zip still holds one livery.
- **Add to list & make another**: see the next section.

### More liveries in the same pack

The download always holds the livery on screen, but it goes into the pack's list only when you click **Add to list &
make another**. To add a taxi after the police car:

1. Click **Add to list & make another**. The police car goes to the list and the names clear; the pictures and
   accessories stay ("Using the previous graphics and accessories."). **Clear graphics & accessories** empties them.
2. **Car Model**: choose `Tesla Model 3 Performance` and confirm that the pictures are cleared. Pick a colour.
3. **Add accessories**: choose **Include Taxi Roof Sign**.
4. **In-Game Display Name**: `City Taxi`. Under **Customize IDs & mod name**, **Livery ID Suffix**: `Taxi`. The Mod
   ID stays `MyPoliceTesla`, so the vehicle ID is `Base.MyPoliceTesla_Model3_Taxi`.
5. Click **Download 2 liveries (.zip)**: one zip holds both cars.

A new livery you leave unnamed is not downloaded: if you changed the colour, pictures or accessories without naming
them, the tool asks whether to **Continue naming** or **Download list only**. When the tool picks the suffix itself
(`L01`, `L02` and so on), it skips every vehicle ID already in the list, whatever the letter case.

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

A livery pack does not put its cars in the world by itself. Spawn one first with the vehicle ID
`Base.MyPoliceTesla_Cybertruck_Patrol`:

- Solo: start the game in debug mode and use the vehicle spawner.
- Multiplayer: ask an admin to enable both mods on the server and spawn the car with that ID.

![The result from four directions](tutorial/result.jpg)

It is a Cybertruck in every way: battery, charging, gauge, phone app and upgrades work as on the factory car, and only
the look differs. Press V for the radial menu to switch the light bar and the siren.

## Later: add liveries to the same pack

Keep the zip. The tool does not keep your old liveries, so you need that zip to add more cars to the pack another day:

![Adding to a pack you made before](tutorial/en/step7.png)

1. Open the tool. It shows the name of the zip you downloaded last; that is only a reminder. Click **Open existing
   .zip** and choose your original zip, or drop it on **Drop your original .zip here to add more liveries.** If you
   already have a draft or a list, the tool asks you to download it first or discard it.
2. The Mod ID is locked to the pack's ("This pack's Mod ID is locked"), so the cars already in players' saves keep
   their IDs. To use another ID, click **Start a new pack**.
3. The old liveries come first in the list, marked "Loaded from" and the zip's name, with their IDs read-only. You
   cannot rename or remove them one by one: their cars in saves would turn into other cars.
4. Make the new livery (steps 1 to 4) and click **Download 2 liveries (.zip)** (the number counts the old and new
   liveries). Back up the old folder, then unzip over it in `Zomboid\mods\`. If you edited `mod.info` or `README.txt` by hand, the
   tool keeps your version and lists the lines it would have added; other files you put in the pack come back
   unchanged.

Do not start a new pack with the same Mod ID instead: a zip without the old liveries would replace the old folder, and
those cars would vanish from saves.

## Making a trailer

The same steps make a livery for the Semi's trailers: as **Car Model**, choose `Tesla Semi 53ft Dry Van Trailer`,
`Tesla Semi 28ft Dry Van Trailer` or `Tesla Semi 40ft Container Trailer`. What is different from a car:

- The 28 ft trailer and the 40 ft container need Tesla Collection `42.23.0-0.28.0` or later. Older versions do not have
  these two bodies, so their liveries do not work there: say so where you publish the pack.
- A trailer has one finish, **Trailer Paint**, and takes no accessories.
- **28 ft trailer**: paint goes on the large flat panels of the sides, front, roof and rear doors. The metal edges, the
  rails and everything below the floor stay factory, as on the 53 ft trailer.
- **40 ft container**: the whole box takes paint, the four corner posts too; only the chassis under it stays factory.
  The many upright lines on its side and front templates are the ribs of the walls: paint straight across them.
- To make your trailer appear in the world by itself, add it to its own table: author guide,
  "[Semi and trailer](README.md#semi-and-trailer)".

## Next

- Make the car appear in the world by itself (a police station car park, for example): author guide,
  "[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)".
- Read before you publish to the Workshop: "[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)"
  and "[6. Licence](README.md#6-licence)".
- The livery does not show, or the car does not behave like a Tesla: look for `livery <id> refused` in `console.txt`;
  the reasons are listed in section 2 of the author guide.
