# Making a livery pack for Tesla Collection

[繁體中文](README_ZH.md)

A livery pack is a separate mod that adds special looks (police, taxi, camouflage, a company fleet...) to the cars of
[Minidoracat Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237). Each livery is a new
vehicle that takes a Tesla's body, so it drives, charges, locks and shows up in the phone app like the factory car;
only the paint is yours. Pick a colour, or draw five flat pictures of the car; the tool turns them into the car's
texture and writes the mod files.

You need: a Tesla Collection version with livery support (its change notes say "livery packs"; `42.22.2-0.15.5` and
older do not have it). For graphics, also an image editor that saves PNG with transparency; a plain colour and the
accessories need none.

First time? Start with the illustrated [tutorial](TUTORIAL.md): a pink Cybertruck without drawing, then a template
turned into a black-and-white police Cybertruck in game, one picture per step.

## 1. Make a pack with the web tool

Open the tool: https://minidoracat.github.io/MinidoracatTeslaFor42/livery/

It runs in your browser; your pictures are not uploaded anywhere. The interface language and the light / dark theme
follow your system by default; switch them in the top-right corner (the **Menu** on a narrow screen).

1. **Car & paint**: pick the car, the base paint (what shows where you draw nothing: a named colour or **Custom** with
   a hex code such as `#EE91AF`) and the paint finish (Gloss, Stainless, Matte / Satin, Soft Gloss or Extra Soft; the
   semi trailer has Trailer Paint only). Just changing the paint? Go straight to step 3.
2. **Graphics & accessories (optional)**: open **Add graphics · templates & PNG**, press **Download 5 Wireframe
   Templates (.zip)** for the car's five line-art templates (left, right, top, front, rear) and draw on them. That zip
   is for drawing only; it is not a mod. Keep each picture at its template's size and leave the areas you do not
   paint transparent, then drop your PNGs in together; each goes to its slot by the view name in its file name. A
   view you leave empty stays base paint. Under **Add accessories**, pick the light bar (and its lenses: red and
   blue, red only or blue only), the taxi sign or **No roof accessory** (both sit on the roof), and the push bar
   (section 3; each shows only for the cars that have it). The preview on the right updates by itself: **3D Car
   Preview** (drag to turn, or **Rotation & zoom**) or **Flat Texture**.
3. **Name & Download**: give the livery the name players see in the phone app and press **Download Mod Pack
   (.zip)**. A new pack gets a Mod ID of `Paint_` and six random letters or digits; a named livery gets the suffix
   `L01`, `L02`... (skipping every vehicle id already in the list, whatever the case). To choose them yourself, open
   **Customize IDs & mod name** and set the Mod ID (every vehicle id starts with it), the ID suffix
   (`A-Z a-z 0-9 _`) and the pack's name before you first add or download the livery; the pack keeps them after
   that. The download holds the livery on screen; for more liveries in the same pack, on the same car or others,
   press **Add to list & make another** (the pictures and accessories stay until you clear them) and repeat steps
   1-3. A livery you change but leave unnamed is not downloaded.

Keep the zip: the tool does not keep your liveries. To add to a pack you made before, press **Open existing .zip**
(or drop the zip on **Drop your original .zip here to add more liveries.**) first: the Mod ID stays locked to it and
its liveries are kept, read-only. The tool only reminds you of the last zip's name; without the zip you can only
start a new pack.

Unzip into `%USERPROFILE%\Zomboid\mods\` (over the old folder when you added to a pack), enable both mods and start a
game. The pack does not put its cars in the world by itself: spawn one with the vehicle spawner (solo: in debug mode;
multiplayer: an admin, with both mods on the server) using its id (`Base.<ModId>_<Car>_<Suffix>`), or add it to the
spawn tables (section 4).

### Drawing tips

- A side picture is the car seen from that side, so text on both sides reads normally. Do not mirror the right side.
- What the top view cannot see (door sides) comes from the side views and the other way round; where two views meet
  the tool blends them. Carry a stripe over the edge in both views.
- Glass, lamps, wheels, the interior and unpainted trim keep the factory look whatever you draw over them.
- Small text turns to mush: the whole car is one 2048 x 2048 texture and the game shows vehicle textures at 512 by
  default. Make lettering at least 64 px high on the template (about 19 cm on the car).
- The trailer's two side walls are separate, like a car's.

## 2. What is in a pack

```
MyPack/42/mod.info                                  require=\MinidoracatTeslaFor42
MyPack/42/media/scripts/vehicles/MyPack.txt         one vehicle per livery
MyPack/42/media/lua/shared/MyPack/Liveries.lua      tells Tesla Collection about them
MyPack/42/media/textures/Vehicles/<vehicle id>.png  the texture the tool baked
MyPack/README.txt                                   install notes and the credits you must keep
```

The vehicle script, as vanilla writes its police and company cars:

```
module Base
{
    vehicle MyPack_Cybertruck_Camo
    {
        template! = MinidoracatTesla_Body_Cybertruck,
        carModelName = MinidoracatTesla_Cybertruck,
        skin
        {
            texture = Vehicles/MyPack_Cybertruck_Camo,
        }
    }
}
```

The registration. Append to the queue at the top level of a file (not inside an event: the queue is read once, when
the game starts) and keep the `or {}` line, so you never replace what another pack queued. Do not call the mod's
functions directly, your file may load first:

```lua
MinidoracatTeslaLiveries = MinidoracatTeslaLiveries or {}
MinidoracatTeslaLiveries[#MinidoracatTeslaLiveries + 1] = {
    api = 1,
    id = "MyPack_Cybertruck_Camo",          -- the vehicle id, without "Base."
    base = "MinidoracatTesla_Cybertruck",   -- the factory car
    uv = 2,                                 -- the texture layout the tool baked for
    name = "Urban Camo",                    -- shown in the phone app
    colors = { { h = 0.25, s = 0.5, v = 0.3 } },  -- one per skin, in order: the colour of scratches and worn paint
    -- picture = "media/textures/MyPack/app_Cybertruck_Camo.png",  -- optional 480 x 240 car picture for the phone app
}
```

`colors`: `h` is 0 to 0.999, `s` and `v` are 0 to 1; a `weight` (how often the game picks that skin) is a whole
number from 1, and the weights of one livery add up to 2147483647 at most. `name`: the game's Lua reader breaks letters outside ASCII written straight into a `.lua` file. The tool
writes them as byte escapes (`"\233\131\189"`); if you write the file by hand, keep the name in ASCII or copy the
tool's escaped form.

| Body template | `base` | Light bar | Push bar | Taxi sign |
|---|---|---|---|---|
| `MinidoracatTesla_Body_ModelY` | `MinidoracatTesla_ModelY` | yes | yes | no |
| `MinidoracatTesla_Body_ModelYL` | `MinidoracatTesla_ModelYL` | yes | no | no |
| `MinidoracatTesla_Body_Model3` | `MinidoracatTesla_Model3` | yes | yes | yes |
| `MinidoracatTesla_Body_ModelS` | `MinidoracatTesla_ModelS` | yes | no | no |
| `MinidoracatTesla_Body_ModelX` | `MinidoracatTesla_ModelX` | yes | yes | no |
| `MinidoracatTesla_Body_Cybertruck` | `MinidoracatTesla_Cybertruck` | yes | yes | no |
| `MinidoracatTesla_Body_Cybercab` | `MinidoracatTesla_Cybercab` | yes | no | no |
| `MinidoracatTesla_Body_Semi` | `MinidoracatTesla_Semi` | yes | no | no |
| `MinidoracatTesla_Body_Roadster` | `MinidoracatTesla_Roadster` | no | no | no |
| `MinidoracatTesla_Body_Roadster2` | `MinidoracatTesla_Roadster2` | no | no | no |
| `MinidoracatTesla_Body_SemiTrailer` | `MinidoracatTesla_SemiTrailer` | no | no | no |
| `MinidoracatTesla_Body_SemiTrailerPup` | `MinidoracatTesla_SemiTrailerPup` (28 ft; needs Tesla Collection `42.23.0-0.28.0` or later) | no | no | no |
| `MinidoracatTesla_Body_SemiTrailerContainer` | `MinidoracatTesla_SemiTrailerContainer` (40 ft container; needs Tesla Collection `42.23.0-0.28.0` or later) | no | no | no |

The game tells some cars by words in the vehicle id, so: a trailer livery's id must contain `Trailer` (and needs no
`colors`), no other id may, and no id may contain `burnt` or `smashed` in any mix of upper and lower case. Each `id`
must be a vehicle of your pack whose `carModelName` is its `base`, and `colors` has exactly one entry for each `skin`
of that vehicle.

Other words in the id change which zombies carry the car's key, because the game matches the id against the zombie's
outfit: an id with `Police`, `Fire` or `Spiffo` puts the key only on zombies in that outfit, and `Ranger`, `Lights`,
`Fossoil`, `Mail`, `Mccoy`, `Taxi`, `Van`, `Pickup`, `Small`, `Normal`, `SUV`, `Sports`, `Luxury` and `Modern` each pick
their own set of outfits (`Luxury` and `Modern` also give the car a red radio). Leave these words out, or use them on
purpose: `Police` in a patrol car's id is a good fit.

If a livery is refused, `console.txt` has one line `[MinidoracatTeslaFor42] livery <id> refused: <reason>`:
`NOT_A_TABLE`, `NO_API`, `API_TOO_NEW` (the player's Tesla Collection is older than your pack needs), `BAD_ID`,
`UNKNOWN_BASE`, `NO_COLORS`, `BAD_COLOR` (also: not one colour per skin), `DUPLICATE_ID`, `NO_SCRIPT` (no vehicle of
that id, or its `carModelName` is not the `base`). A refused livery's car is still in the game but it is not a Tesla
any more (no gauge, no charging, no app): fix every refusal before you publish.

## 3. Light bar, push bar, taxi sign and your own parts

The first three are parts the main MOD draws: tick them in the tool, or pass `--lightbar [red|blue]`, `--pushbar` or
`--taxi-sign` to `bake.js`. The table in section 2 lists the cars that have each one. The tool writes the lines after
`carModelName` in this order: light bar, push bar, taxi sign, your own parts, then the skins. Write each `/part/<id>`
exactly: a whole-vehicle `template =` would replace the car's collision shapes.

The push bar and the taxi sign need Tesla Collection `42.22.2-0.17.0` or later; the red-only and blue-only light bars,
`MinidoracatTeslaAPI.glassLast` and headlight-linked lamp faces (`MinidoracatTeslaAPI.SHADER_API`) need
`42.22.2-0.18.0` or later; `MinidoracatTeslaAPI.outerKit` (and automatic re-runs of your parts' `init` on kit changes)
needs `42.22.2-0.19.0` or later; `MinidoracatTeslaAPI.roofRack` (and the re-runs on Cybertruck roof rack changes) needs
`42.22.2-0.23.0` or later; the racks of the other cars (their `roofRack` values and re-runs, the Model X's hitch rack,
and the Cybercab's light bar moving up) need `42.23.0-0.26.0` or later. On an older one the car still loads, and each
template it cannot find leaves a line `template "..." not found` in `console.txt`: the car has no push bar or taxi sign,
and a red-only or blue-only light bar has no bar on the roof while its lights and siren still work (the game makes them
from the `lightbar` block). Your own parts still show (their templates are in your pack), without `glassLast`; a lamp
face guarded as shown below stays hidden, and a part guarded with `outerKit` or `roofRack` stays shown.

### Light bar

Ticking the light bar adds these lines to the vehicle; the lights, siren, radial menu entries and multiplayer sync
are the game's own police car's:

```
        template = MinidoracatTesla_Lightbar_Cybertruck/part/lightbar,
        lightbar
        {
            soundSiren = VehicleSiren,
            leftCol = 1;0;0,
            rightCol = 0;0;1,
        }
```

The lenses on the model are red (left) and blue (right); `leftCol` and `rightCol` are the light they throw on the
ground, keep them the same. For a bar with two red or two blue lenses, use the template and the colours below (the
tool writes them when you pick the colour):

| Lenses | Template | `leftCol` | `rightCol` |
|---|---|---|---|
| red and blue | `MinidoracatTesla_Lightbar_<Car>` | `1;0;0` | `0;0;1` |
| red only | `MinidoracatTesla_LightbarRed_<Car>` | `1;0;0` | `1;0;0` |
| blue only | `MinidoracatTesla_LightbarBlue_<Car>` | `0;0;1` | `0;0;1` |

`<Car>` is the light bar cars' names in section 2 (`Cybertruck`, `Model3`, `ModelY`, `ModelYL`, `ModelS`, `ModelX`,
`Cybercab`, `Semi`); the part is `lightbar` in all three, one per car. On the Model 3, Model Y, Model Y L and Model S
the Bull Bar Kit (an upgrade of the main MOD) has a roof basket where the bar stands: while the kit is fitted, the bar
sits up on the basket. The Cybercab's bar sits up on its Roof Rack the same way while the rack is fitted; the Cybercab's
Bull Bar Kit has no basket and does not move the bar.

### Push bar

```
        template = MinidoracatTesla_PushBar_Cybertruck/part/TeslaPushBar,
```

A police push bar on the front bumper. It is for looks only: it does not protect the car, has no condition and is not
in the mechanics window. While the car has the Bull Bar Kit fitted (an upgrade of the main MOD), the push bar hides
and the bull bar shows; take the kit off and the push bar comes back.

### Taxi sign

```
        template = MinidoracatTesla_TaxiSign_Model3/part/TeslaTaxiSign,
```

A yellow `TAXI` sign on the roof. It lights up while the headlights are on, so it needs the car's 12 V battery and at
least one working headlight. It sits where the light bar goes: a car has one or the other, and the tool refuses both.
While the car has the Bull Bar Kit fitted, the sign sits up on the kit's roof basket, like the light bar.

### Your own parts

A pack can add parts of its own (a spoiler, a LED bar, a figure in the seat): write the part in a template of your
pack and add it to the vehicle with one line, after the main MOD's parts and before the skins:

```
        template = MyPack_Aero_ModelS/part/TeslaLiveryAero,
```

With the command line tool, pass `--part MyPack_Aero_ModelS/part/TeslaLiveryAero` (once per part, in the order you
want); the web tool keeps these lines when you drop the pack's zip back in. The rules, which the tools check:

- The template's name starts with your Mod ID and `_`: template names are shared by every mod, and two with the same
  name are merged into one.
- The part's id starts with `TeslaLivery`, once per vehicle. Tesla Collection never uses that prefix, so your part
  never replaces one of the car's. A part with the id of one of the car's parts would replace it in every save.
- Only add parts at the end, like skins: a published vehicle keeps the parts it has, in the same order. `bake.js`
  refuses a rebake that drops or moves one (`--replace-parts` for a vehicle you have not published).
- Write the template in `module Base`: the game looks a template name without a module up in `Base` only.
- A car has at most 128 parts, yours included: multiplayer sends a part's number in one signed byte.

Write the template like the main MOD's push bar: no item, so the part has no condition, is not in the mechanics
window and cannot be taken off; the model shows from the part's `init`, which the game runs on the server and every
player each time the car loads:

```
module Base
{
    template vehicle MyPack_Aero_ModelS
    {
        part TeslaLiveryAero
        {
            category = nodisplay,
            setAllModelsVisible = false,
            model Aero
            {
                file = MyPack_Aero_ModelS,
            }
            lua
            {
                init = MyPack.InitAero,
            }
        }
    }
}
```

```lua
MyPack = MyPack or {}
function MyPack.InitAero(vehicle, part)
    part:setModelVisible("Aero", true)
    if MinidoracatTeslaAPI and MinidoracatTeslaAPI.glassLast then MinidoracatTeslaAPI.glassLast(vehicle) end
end
```

The game draws a car's models in the order they were shown, and the car's windows are see-through: a model shown
after them is hidden behind the glass from some angles. `MinidoracatTeslaAPI.glassLast(vehicle)` moves the glass back
to the end. Call it each time you show a model of your part; it only changes the machine that calls it (on a dedicated
server it does nothing), so call it where you show the model (the `init` runs on every machine). Test that it exists:
older Tesla Collection versions do not have it.

To check a pack's vehicle scripts, run `python scripts/vehicle_parts.py --extra <your pack>/42/media/scripts` in
Tesla Collection's repository (edit `PZ` at the top of the script to your game's `media/scripts` folder): every
vehicle must keep the car's parts as they are, then the main MOD's parts, then only `TeslaLivery` parts.

#### Lamp faces that light with the headlights

To make part of your own accessory light up with the headlights (for example, the lens of a roof LED bar), split the
lamp faces into a second model on the same part: keep the housing and brackets on your `vehiclewheel` model (with your
own texture) and put the lamp faces on the main MOD's vehicle shader `MinidoracatTesla_vehicle` (`42.22.2-0.18.0` or
later; `api` stays `1` and skins do not need rebaking). One part can show several models at once, keeping the same part
id and template name.

In the lamp model script, omit `texture` (a vehicle shader always takes the car's textures, not the model's own), keep
`static`, `invertX` and `scale` the same as the housing model, and omit `offset` (the position goes in the part
template, below):

```
module Base
{
    model MyPack_LedBar_Lamp
    {
        mesh = vehicles/MyPack_LedBar_Lamp,
        shader = MinidoracatTesla_vehicle,
        static = true,
        invertX = false,
        scale = 0.5495,
    }
}
```

The lamp mesh needs two UV layers and outward normals: `UV0` is not read but must exist, and every vertex of `UV1` must
be `(-81.5, 0.5)` (cell 17). **Always set `v` to `0.5` (other `v` values are reserved), and use cell 17 only (other
cells are internal to the main MOD).** The mesh must have exactly these two layers: the game reads the first two in
order, and faces split off the housing usually keep its layer, so remove it first; otherwise the second layer the game
reads is not cell 17 and the lamp shows the body texture without lighting. Do not clamp UVs to 0-1 on FBX export (see
`make_object()` in the main MOD's `scripts/blender/skf/lightbar.py` and `export_fbx()` in
`scripts/blender/common/pzveh.py`):

```python
me = bpy.context.object.data            # lamp faces only, normals outward
while me.uv_layers:                     # exactly the two layers below
    me.uv_layers.remove(me.uv_layers[0])
uv0, uv1 = me.uv_layers.new(name="UV0"), me.uv_layers.new(name="UV1")
for l in me.loops:
    uv0.data[l.index].uv = (0.5, 0.5)   # unread, but the first layer must exist
    uv1.data[l.index].uv = (-81.5, 0.5) # cell 17
```

Keep a housing face behind the lamp and let the lamp stand a few millimetres proud of it: where the lamp stays hidden
on an older version, the housing shows instead of a hole, and two faces in one plane flicker.

Add a second `model Lamp` after `model Default` (the housing) in your part template. If `model Default` has an `offset`
or `rotate`, give `model Lamp` the same; if the housing has none, neither does the lamp:

```
module Base
{
    template vehicle MyPack_LedBar_Cybertruck
    {
        part TeslaLiveryLedBar
        {
            category = nodisplay,
            setAllModelsVisible = false,
            model Default
            {
                file = MyPack_LedBar,
            }
            model Lamp
            {
                file = MyPack_LedBar_Lamp,
            }
            lua
            {
                init = MyPack.InitLedBar,
            }
        }
    }
}
```

Guard showing it in `init` with `MinidoracatTeslaAPI.SHADER_API`:

```lua
MyPack = MyPack or {}
function MyPack.InitLedBar(vehicle, part)
    part:setModelVisible("Default", true)
    local api = MinidoracatTeslaAPI
    part:setModelVisible("Lamp", api ~= nil and (api.SHADER_API or 0) >= 1)
    if api and api.glassLast then api.glassLast(vehicle) end
end
```

On an older Tesla Collection without `SHADER_API`, the lamp model stays hidden (showing the housing behind it) instead
of reading an undefined palette cell.

- **When it lights**: same as the headlights and taxi sign — headlights on, 12 V battery charged, and at least one
  working headlight.
- **Colour**: white only (full white when lit, unaffected by ambient lighting; lit off-white when off; exact shade may
  be tuned).
- **No ground light**: only the lamp face itself lights up; it does not cast a beam on the ground.
- **Sentry Mode**: flashes together with the headlights when Sentry Mode flashes the lights.

#### Giving way to the Bull Bar Kit

If your own part sits where the main MOD's Outer protection kit (Bull Bar Kit, `Base.MinidoracatTesla_ArmorOuter`) goes
— such as a front bumper, bull bar or roof rack — check `MinidoracatTeslaAPI.outerKit(vehicle)` in your part's `init`
(needs Tesla Collection `42.22.2-0.19.0` or later):

```lua
MyPack = MyPack or {}
function MyPack.InitBumper(vehicle, part)
    local api = MinidoracatTeslaAPI
    local show = not (api and api.outerKit and api.outerKit(vehicle))
    part:setModelVisible("Default", show)
    if show and api and api.glassLast then api.glassLast(vehicle) end
end
```

- `outerKit(vehicle)` returns `true` while the Outer protection kit is fitted (even at 0% condition, because the bull bar
  still shows) and `false` for the Reinforcement Kit (the inner protection kit) or no kit.
- Whenever a protection kit is fitted, taken off, or refitted by an admin repair, Tesla Collection automatically re-runs
  the `init` of every `TeslaLivery*` part on the vehicle (on the server / single player, each under `pcall`; when a kit
  is taken off, the car's window glass is also moved back last on every client).
- Only the server (or single player) re-runs it. In multiplayer the clients see the result through the model visibility
  the server sends, so do everything that depends on the kit with `setModelVisible`.
- If your `init` throws, the kit is still fitted or taken off as usual; the server's `console.txt` gets
  `livery part <part id>: init <function> failed: <message>` (`not found` when the function cannot be found).
- **Make your `init` safe to run more than once**: it runs at every vehicle load and again on every kit change or admin
  repair, so do not register duplicate event handlers or increment counters unconditionally.
- Guard the call with `api and api.outerKit`: on older Tesla Collection versions without `outerKit`, `show` stays `true`
  and your part stays shown as before. If the same part also has a headlight-linked `Lamp` model, gate `Lamp` on `show`
  too so it hides with the housing.

#### Giving way to a roof rack

Five cars take a roof rack in the part `TeslaRoofRack`: the Cybertruck (one of three), the Cybercab, the Semi, the
Roadster (a luggage rack on the rear deck) and the Roadster Rocket (a roof box). If your own part sits where one of them
goes, check `MinidoracatTeslaAPI.roofRack(vehicle)` in your part's `init` (needs Tesla Collection `42.22.2-0.23.0` or
later for the Cybertruck, `42.23.0-0.26.0` or later for the other four):

```lua
MyPack = MyPack or {}
function MyPack.InitPlating(vehicle, part)
    local api = MinidoracatTeslaAPI
    local show = not (api and api.roofRack and api.roofRack(vehicle) == "RoofRackBed")
    part:setModelVisible("Rack", show)
    if show and api and api.glassLast then api.glassLast(vehicle) end
end
```

- `roofRack(vehicle)` returns the fitted rack's look, on the factory cars and their liveries alike:
  - `"RoofRack"`: the Cybertruck's Basket, the Roadster's Luggage Rack
  - `"RoofRackDeck"`: the Cybertruck's Platform, the Cybercab's and the Semi's Roof Rack
  - `"RoofRackBed"`: the Cybertruck's Bed Rack, over the bed from the rear doors to the tailgate
  - `"RoofRackPod"`: the Roadster Rocket's Roof Box
  - `nil`: nothing fitted, or a car without a `TeslaRoofRack` part (Model 3, Model Y, Model Y L, Model S and Model X)
- The roof basket of the Model 3, Model Y, Model Y L and Model S is part of the Bull Bar Kit: check `outerKit` for it.
- The Model X's Hitch Rack is another part, `TeslaHitchRack`, so `roofRack` is always `nil` on a Model X. To give way to
  it, look at the part yourself:

  ```lua
  local hitch = vehicle:getPartById("TeslaHitchRack")
  local hitchRack = hitch ~= nil and hitch:getInventoryItem() ~= nil
  ```
- Fitting, taking off or an admin repair of a rack (the Hitch Rack too) re-runs your `TeslaLivery*` parts' `init` as for
  the protection kits above (server or single player, under `pcall`, the glass moved back last when a rack comes off),
  and everything in the list above applies: change visibility with `setModelVisible`, keep `init` safe to run again.
- A part that gives way to both the Outer kit and a rack checks both in the same `init`.
- Guard the call with `api and api.roofRack`: on older Tesla Collection versions the part stays shown as before.

## 4. Putting the cars in the world

Add your vehicles to the game's spawn tables in a file under `media/lua/shared/`, at the top level of the file (not
inside an event):

```lua
require "MinidoracatTesla/API"
local Z = VehicleZoneDistribution
local API = MinidoracatTeslaAPI
if API and (API.LIVERY_API or 0) >= 1 and API.baseOf("MinidoracatTesla_Cybertruck") and Z and Z.police and Z.police.vehicles then
    Z.police.vehicles["Base.MyPack_Cybertruck_Patrol"] = { index = -1, spawnChance = 5 }
end
```

The check keeps the car out of the world when the player's Tesla Collection is too old for your pack (`1` is your
livery's `api`) or does not have that car: it would spawn as an empty shell, or as a car that is not a Tesla. Zone
names are in the game's `media/lua/shared/VehicleZoneDefinition.lua` (`parkingstall`, `good`, `police`, `fire`,
`ambulance`, `spiffo`, `fossoil`...). Use zones whose name is all lower case: the game looks zones up in lower case, so
rows added to a mixed-case zone (`luxuryDealership`, `middleClass`) never spawn.

### Semi and trailer

The Tesla Semi and its trailers do not spawn from `VehicleZoneDistribution` (vanilla stalls are too short for them),
so do not add them there.
Instead, Tesla Collection places them itself in long parking lots and draws which script to spawn from
`MinidoracatTeslaAPI.semiSpawns` (needs Tesla Collection `42.22.2-0.19.0` or later):

```lua
require "MinidoracatTesla/API"
local API = MinidoracatTeslaAPI
if API and (API.LIVERY_API or 0) >= 1 and API.semiSpawns then
    if API.baseOf("MinidoracatTesla_Semi") then
        API.semiSpawns.semi.vehicles["Base.MyPack_Semi_Fleet"] = { spawnChance = 10 }
    end
    if API.baseOf("MinidoracatTesla_SemiTrailer") then
        API.semiSpawns.trailer.vehicles["Base.MyPack_SemiTrailer_Fleet"] = { spawnChance = 10 }
    end
end
```

- The 28 ft trailer and the 40 ft container have their own tables, `API.semiSpawns.pup` for liveries of
  `MinidoracatTesla_SemiTrailerPup` and `API.semiSpawns.container` for `MinidoracatTesla_SemiTrailerContainer`; guard each
  with `if API.semiSpawns.pup then` / `if API.semiSpawns.container then`, versions before `42.23.0-0.28.0` do not have
  them. Their body templates came in the same version, and a Lua guard does not cover a script: on an older version a
  livery of them has no body, so say in your pack that it needs Tesla Collection `42.23.0-0.28.0` or later.
- The factory Semi and trailers each start at `spawnChance = 100`. The server reads
  `API.semiSpawns.<semi|trailer|pup|container>.vehicles` each time it puts a vehicle down (so adding rows at file top level
  or scaling weights in `OnInitGlobalModData` both work) and picks in proportion to `spawnChance` (floating-point weights
  up to `1000000` are supported; `0` or less turns a row off silently).
- Only rows whose script is that factory car or a registered livery of it count; if no valid row remains, the factory car
  spawns.
- Guard with `API.semiSpawns` and `API.baseOf(...)` so older Tesla Collection versions simply skip the Semi and trailer
  rows while your other vehicles still spawn.
- When the server puts down one of your liveries, its log line `semi spawn: placed at ...` ends with `as <script>`
  (factory cars have no `as`). Each row that does not count logs `semi spawn: row <key> skipped: ...` once.
- **Existing saves**: the server keeps a done mark per parking lot for the Semi and for the trailer separately. A lot
  already done for one of them is not re-rolled for it; only lots not processed yet for that car draw from the new rows.

## 5. Rules that keep saves safe

- **Never rename or delete a vehicle id you have published.** Saves store cars by id.
- **Tell players not to remove your pack from a running save.** The game turns each of its cars into another random
  car and what was in the front trunk is lost; putting the pack back does not bring them back.
- **Only add skins at the end.** A car remembers its skin by number; `colors` follows the same order.
- **Start every id with your Mod ID.** Two packs with the same vehicle id break each other.
- **A pack you edited by hand stays hand-made.** The command line tool and the web tool (when you drop the pack's zip
  back in) add a livery to an existing pack only when the
  pack's vehicle script and `Liveries.lua` are exactly what it wrote; otherwise it stops and changes nothing, so it
  never drops your edits or ids. A `mod.info` or `README.txt` you changed is kept as it is. Two ids that differ only
  in upper and lower case are refused.
- **`uv`**: when Tesla Collection changes a car's texture layout, the log says
  `made for UV 1 of its car, now 2 (its texture needs baking again)`. Bake your five pictures again with the current
  tool and publish an update; the ids stay the same. The web tool marks such a livery when you drop the pack's zip
  back in, but it cannot replace a livery already in the pack: bake it again with `bake.js` and the same `--id` (and
  the same `--lightbar`, `--pushbar`, `--taxi-sign` and `--part` as before).
- Multiplayer: the server and every player need the same version of your pack.

## 6. Licence

You may publish the textures the tool makes for you inside a livery pack that requires Tesla Collection, free of
charge. You may not ship Tesla Collection's models or its other textures in your pack.

Your texture contains shading baked from the car body, and the bodies come from these works. Keep the credit lines
the tool writes into `README.txt`, and put them on your Workshop page:

| Car | Body based on | Licence | Your pack |
|---|---|---|---|
| Model Y | "2026 Tesla Model Y Performance" by BloxBloger | CC BY-NC 4.0 | non-commercial, credit required |
| Model Y L | "2025 Tesla Model Y" by BloxBloger | CC BY-NC 4.0 | non-commercial, credit required |
| Model 3 | "2024 Tesla Model 3" by RBLXSupercars (re-posted by brandonleong28) | CC BY 4.0 | credit required |
| Model S | "Tesla Model S Plaid" by ValentunW (Lals) | CC BY 4.0 | credit required |
| Model X | "Tesla Model X" by Abdul.Hannan | CC BY 4.0 | credit required |
| Cybertruck | "Tesla CyberTruck" by adamsochi2010 (Mr3DDD) | CC BY 4.0 | credit required |
| Roadster | "2008 Tesla Roadster" by the 86 guy | CC BY 4.0 | credit required |
| Cybercab, Semi, trailer, Roadster Rocket | made for Tesla Collection | see `LICENSE-ASSETS.md` | no extra credit |

Links to each work are in [`CREDITS.md`](../../CREDITS.md). Do not put real police, government or company logos on a
livery unless you have the right to use them.
