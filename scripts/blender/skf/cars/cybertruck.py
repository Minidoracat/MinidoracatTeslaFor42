"""Cybertruck Cyberbeast: adamsochi2010's (Mr3DDD) "Tesla CyberTruck" (Sketchfab, CC BY 4.0, CREDITS.md). CAR=cybertruck.
Keys as in model_y.py (each is the module constant it sets); the keys only this car has are read with C.get and are off
for the others: SRC_YFRONT / SRC_STRETCH (an FBX source, scaled onto the official size), DROP_FACES, FACE_PARTS,
PART_OBJS, TIRE, PORT, CERBERUS, BED_TUB, LIGHTS, TONNEAU_T, FILMS, FILM_MIX, PAINT_ALPHAS, EXTRA_AREAS, TIRE_SHOULDER,
CELL_PRISMS, UV_HOLD_MOVE, PAINT_BLUR, UV_FILL_REACH.
SRC is scripts/blender/skf/prep_cybertruck.py's output (the source fitted to the official renders and the manual). The
source's body is one welded shell with real 4 mm panel gaps, so its doors are split face by face along those gaps
(FACE_PARTS); the frunk lid (Body.012), tailgate (Body.005) and tonneau (Body.004, two triangles) are their own objects.
The source has no cargo bed (a flat panel closes it under the tonneau) and no wheel-arch liners: BED_TUB and ARCH_LINER
build them.
Grid units, pre-centre frame (+Y front, +Z up, -X car left, ground z 0) unless noted; numbers and sources:
.claude/skills/tesla-dev/references/models.md "Cybertruck".
"""
import math

CAR = dict(
    # ---- pzveh: paths and names
    TMP="skf_ct",
    NAME="MinidoracatTesla_Cybertruck",
    SCRIPT_MARK="---- geometry (TeslaCybertruck)",
    APP_CAR="app_car_cybertruck_{}.png",
    DIMS=(5.6829, 2.0316, 1.7938),         # owner's manual p.245: length, width w/o mirrors, height (Medium ride height)
    PORT_NOTE="real Cybertruck: above the driver's side rear wheel, owner's manual p.190",
    # Cyberbeast is stainless only ($PDD, US design studio 2026-07-10); the other 11 are Tesla's Color Paint Film wraps
    # (shop 2024-06). Order = Core.lua Specs colors (skin index is saved: only append after release). code None: a
    # film, its tone from the shop image (FILMS)
    PAINTS=[("Stainless", "PDD"), ("SatinStealthBlack", None), ("SatinCeramicWhite", None), ("SatinRoseGold", None),
            ("SatinTacticalGreen", None), ("SatinDarkGrey", None), ("SatinForestGreen", None),
            ("SatinAbyssBlue", None), ("CopperTintedClear", None), ("SatinCrimsonRed", None),
            ("SatinIridescentPurple", None), ("SlipGrey", None)],
    # shop images (temp/plan-cybertruck-1030/img/films, copied to TMP/official/films): the paint ramp per film
    FILMS={"SatinStealthBlack": "Satin-Stealth-Black-CT.png", "SatinCeramicWhite": "Satin-Ceramic-White-CT.png",
           "SatinRoseGold": "Satin-Rose-Gold-CT.png", "SatinTacticalGreen": "Satin-Tactical-Green-CT.png",
           "SatinDarkGrey": "Matte-Dark-Grey-CT.png", "SatinForestGreen": "Satin-Forrest-Green-CT.png",
           "SatinAbyssBlue": "Satin-Abyss-Blue-CT.png", "CopperTintedClear": "Copper-Tinted-Clear-CT.png",
           "SatinCrimsonRed": "Satin-Crimson-Red-CT.png", "SatinIridescentPurple": "Iridescent-Purple-CT.png",
           "SlipGrey": "Slip-Grey-CT.png"},
    # skin alpha of the paint texels = the shader's finish flag (MinidoracatTesla_vehicle.frag): 253 brushed stainless
    # (and the copper-tinted clear film over it: the steel's brushed sheen shows through, shop image), 252 satin film,
    # 254 gloss (Slip Grey reads glossy in the shop image: sharp reflections down the side)
    PAINT_ALPHAS={"Stainless": 253, "CopperTintedClear": 253, "SlipGrey": 254},
    PAINT_ALPHA_DEFAULT=252,
    # paint tone spread (convert.py PAINT_TARGET): wider than the cars' so the up-facing roof, hood and sails take the
    # official stainless render's bright end and the flanks its dark middle (FRONT34: sides ~70, sails ~190)
    PAINT_TARGET=((10, 0.14), (25, 0.28), (50, 0.45), (75, 0.66), (90, 0.78), (97, 0.86)),
    PAINT_ENDS=(0.03, 0.92),
    # the paint's height term per corner (convert.py textures): per face, the big flat side panels' triangles showed
    # as light / dark steps (App car image, game flanks)
    HGT_CORNER=True,
    # fill the texels a triangle's UV0 touches that the bake left empty (convert.py fill_slivers): sliver islands
    # sampled the skin's black (dashes along the rear doors' rear seam, 2026-11-12)
    UV_FILL=True,
    UV_FILL_TONE=True,                     # the paint's tones from the baked texels only (quantiles unchanged)
    # 4 px @2048 (= 1 texel @512): acute dark underbody tips ending inside the outer 1-2 px of Cycles's 16 px margin
    # otherwise missed fill_slivers(reach=0.75) and blended black under 512 bilinear filtering
    UV_FILL_REACH=4.0,
    # uv=2: normal-cone chart unwrapping + exact-shape two-level packing (uv_repack.py) to eliminate the smart_project
    # sliver margin waste (79.7% empty UV square, 1.057 px/cm visible paint) and 15.0% 512-mask wrong-zone reads.
    # - hollow_bbox=0.005 pulls the long thin panel-gap bevel strips (0.3 mm wide, <300 cm2) out of square buckets
    #   where two orthogonal strips otherwise formed giant empty L-shaped boxes (~15% wasted area), raising fill to ~38.5%.
    # - Weights: Cybertruck has 77.7 m2 total surface (42.7% hidden underbody/bumper dark, 16.3% hidden paint, 7.7% glass);
    #   vis_dark=0.55 / hid_dark=0.35 / hid_paint=0.40 / glass=0.38 shrink unseen backing and dark trim (hid_dark=0.35 keeps
    #   the thin Glass Black slivers by the front quarter windows wide enough to bake without falling onto a neighbour's 16 px
    #   margin edge; visible dark still ~1.25 px/cm, > uv=1's 1.051) so all 7 exterior paint meshes reach ~2.18 px/cm (>2x uv=1);
    #   LightBarL=1.35 keeps the roof/quarter glass 512 coverage above uv=1 (1,370 texels); stop=1.60 enlarges the 150 cm2
    #   bumper brake lamps ~10x.
    # - gap_cells=3 @384 keeps >=15 px @2048 between mask zones; corner_cells=7 keeps non-cabin UVs >=37 px off corners.
    # PAINT_ANCHORS pins the 8 paint-tone quantiles to uv=1's layout (from a uv=1 rebuild), and PAINT_BLUR=6 keeps the
    # same ~5.6 cm physical AO-denoising radius as uv=1's r=3 at ~2x texel density so the narrow ~6 cm roof stainless rails
    # beside the dark glass seam do not shift Stainless's steep p88..p92 slope; all 12 paints stay within 2 levels of uv=1.
    PAINT_ANCHORS=(0.07929, 0.08166, 0.13593, 0.24231, 0.33444, 0.49277, 0.58515, 0.61798),
    PAINT_BLUR=6,
    UV_REPACK=dict(
        weld_tol=1e-5, cone_deg=75.0, edge_deg=70.0, min_chart_cm2=40.0, absorb_cone_deg=85.0,
        standalone_cm2=300.0, hollow_bbox=0.005, grid_res=384, gap_cells=3, corner_cells=7, inner_margin_uv=0.0030,
        weights=dict(
            vis_paint=1.0, hid_paint=0.40, vis_dark=0.55, hid_dark=0.35, glass=0.38,
            light=1.0, stop=1.60, LightBarL=1.35,
        ),
    ),
    # paint tone (convert.py: a x ramp / GAIN + b, sRGB 0-1): offsets only, so the ramp's spread stays the shop
    # image's; fitted on the front door of the in-game screenshots (cybertruck-body-sp fl-max, zoom 0.5; satin
    # door ~ skin - 17 per channel) against the shop image's door. Calibration knob: refit after changing the paint
    # light or the films (models.md "Cybertruck" 車漆)
    CAL={
        "Stainless": ((1.0, 1.0, 1.0), (0.019, -0.004, -0.004)),
        # (B: near black the game answers ~2x per level; 0.038 left the hood olive, 48 49 44)
        "SatinStealthBlack": ((1.0, 1.0, 1.0), (0.061, 0.053, 0.042)),
        "SatinCeramicWhite": ((1.0, 1.0, 1.0), (-0.043, -0.053, -0.065)),
        "SatinRoseGold": ((1.0, 1.0, 1.0), (0.031, 0.023, 0.015)),
        "SatinTacticalGreen": ((1.0, 1.0, 1.0), (0.042, 0.03, 0.027)),
        "SatinDarkGrey": ((1.0, 1.0, 1.0), (0.046, 0.038, 0.027)),
        "SatinForestGreen": ((1.0, 1.0, 1.0), (0.038, 0.034, 0.034)),
        "SatinAbyssBlue": ((1.0, 1.0, 1.0), (0.061, 0.045, 0.027)),
        "CopperTintedClear": ((1.0, 1.0, 1.0), (0.088, 0.057, 0.038)),
        "SatinCrimsonRed": ((1.0, 1.0, 1.0), (0.065, 0.055, 0.047)),
        # Iridescent: gain too (its mixed ramp, FILM_MIX): door (12, 12, 15) and hood (83, 89, 120) from the shop image
        "SatinIridescentPurple": ((0.571, 0.652, 0.739), (0.079, 0.061, 0.048)),
        "SlipGrey": ((1.0, 1.0, 1.0), (-0.001, -0.019, -0.026)),
    },
    COMPOSITOR_MODEL="ct",
    OFFICIAL_OPTS="",                      # official renders: copied from temp/plan-cybertruck-1028 (PDD_SIDE.png ...)
    # official_ramp on PDD_SIDE.png: doors, rear quarter and the sail (the bright upper flank), the rear arch's cladding
    # and the windows cut out
    RAMP=dict(t=(0.12, 0.74), u=(0.25, 0.97), wheels=(0.795,), wt=0.70, wr=0.155, cut=((0.0, 0.63, 0.0, 0.30),)),
    # film ramps: the shop image's door panels (box in fractions of the car's bbox in the image; front 3/4 view)
    FILM_BOX=dict(u=(0.52, 0.84), t=(0.30, 0.60)),
    # Iridescent's shop image: doors near black (12, 12, 15), the colour only on the lit up-facing surfaces (the sail
    # (83, 89, 120), hue 230-238): the ramp's top 30 % from the sail, so the game's hood, roof edges and sails (q above
    # ~0.7) take it and the flanks stay dark (pzveh.film_ramp mix)
    FILM_MIX={"SatinIridescentPurple": ((dict(u=(0.52, 0.84), t=(0.30, 0.60)), 0.7),
                                        (dict(u=(0.82, 0.95), t=(0.14, 0.21)), 0.3))},
    # ---- pzveh: wheel, 20" Core with its aero cover (official SIDE wheels, unrolled round the manual's wheel centres
    # and folded every 60 deg: the 6th harmonic dominates): six flat blades (grey 45), 20 deg wide at 0.36 rr,
    # 30 at 0.5, 34 from 0.65 out (their half widths below), round an octagonal hub (0.27 rr, cap_n 8), darker
    # windows between them, out to the cover's rim (0.95 rr); colours: same-camera SIDE renders' greys on the
    # official's (blades 45, windows 30, hub 36 there; our offline render draws them ~1.3-1.4 x their RGB);
    # `at` puts them where the SIDE wheels have them (blade middles 54 deg off the horizontal). 285/65 R20 all-terrain
    # tyres (owner's manual p.238), square shouldered (TIRE_SHOULDER: the tread flat to 0.098 grid off its middle,
    # 1.2 cm shoulders; the official SIDE's tyres meet the ground on a flat, 16-19 px wider near it than ours were)
    WHEEL_RIM=0.62,                        # 20" (254 mm bead + 17 mm flange) / 439 mm tyre radius
    WHEEL_SPOKE=dict(n=6, shape=dict(outer=((0.27, 0.045), (0.36, 0.063), (0.51, 0.13), (0.65, 0.19), (0.80, 0.22),
                                            (0.95, 0.26), (1.0, 0.27)), inner=((1.0, 0.0),)),
                     cap=0.27, cap_n=8, inset=0.012, dish=0.010, depth=0.020, sweep=0, at=-23.1),
    TIRE_SHOULDER=(0.098, 0.012),
    WHEEL_DISC=dict(rotor=0.95, hat=0.27),
    WHEEL_RGB=dict(spoke=29, cap=25, barrel=14, lip=20, rotor=19, hat=19, dark=18, gap=8, tire=(24, 30), tread=22),
    # 285/65 R20: radius 439 mm, width 285 mm; track 1,772 mm (owner's manual p.238, p.245): the source's tyres are
    # 6 % bigger and 2.5 cm further out
    TIRE=dict(r=0.4393, w=0.285, track=1.772),
    # ---- pzveh: vehicle script
    OY=0.3265,                             # CoM at the wheel mounts (wheel offset y -0.3265), Model X's margin; the look
    #                                        unchanged (model_y.py). 0.1978 rolled onto two wheels at 100-120 km/h steering,
    #                                        0.2878 still rolled while sliding sideways at 120 (feel-sp 2026-11-21/22)
    WHEEL_LIFT=0.11,
    WHEEL_INSET=0.03,
    CAB_BOX=(1.40, 0.95, -0.95),
    # passengers / seats (cabin.py) behind the door openings' middle by back (front, rear): the rear bench where it was
    # with the rear door's rear edge at -0.72 (1 cm ahead of that opening's middle; the edge is -0.645 since the
    # official fit, its middle 3.75 cm further forward), its backs and headrests clear of the cabin's rear wall
    # (CABIN_REAR_Y). Heights
    # (scripts/blender/skf/seat_head.py, 2026-11-01): the feet on CABIN_FLOOR in the seated clips (scripts/seat_anim.py),
    # the rear row `rear` lower; SEATS dz / dy put the cushions and backrests against the body
    SEAT=dict(x=0.36, h=0.625, z=-0.190, back=(0.12, 0.0275), out=0.30, rear=0.017),
    BODY_W_Z=0.55,
    # the tailgate hinges at its lower edge and folds down and back (owner's manual p.60-61: the struts lower it);
    # the tonneau rolls into its canister at the bed's front: ROLL_N strips slide forward and stack (tonneau_strips)
    DOORS={
        "DoorFrontLeft": (-1, (0, 0, 1), -65, 0.8), "DoorFrontRight": (1, (0, 0, 1), 65, 0.8),
        "DoorRearLeft": (-1, (0, 0, 1), -65, 0.8), "DoorRearRight": (1, (0, 0, 1), 65, 0.8),
        "TrunkDoor": (0, (1, 0, 0), 90, 2.0), "EngineDoor": (0, (1, 0, 0), 55, 1.0),
        "TrunkTonneau": (0, (0, 1, 0), "roll", 4.0),
    },
    GATE_IN=(0.0, 1.0, 0.0),               # tailgate inner panel: forward into the bed
    GATE_HINGE="bottom",
    # (convert.py slab_shut_seen) the edge strips the camera sees shut keep the liner's colour, as published
    SLAB_SHUT_SEEN=True,
    TONNEAU_T=0.025,                       # tonneau slab: about 3 cm (the real cover's slats)
    # ---- convert.py: the source (TMP/src, gitignored; temp/sketchfab-cybertruck in the main checkout)
    # prep_cybertruck.py's output (the source FBX on the manual and the official side render; run it first)
    SRC=("src", "source", "cybertruck_prep.fbx"),
    SRC_C=(0.0, 0.0041),                   # source bbox centre, x (width) and y (length), source units (inspect)
    SRC_YFRONT=-0.939,                     # the source's ground (tyre bottoms), source z
    SRC_SCALE=5.6829 / 5.6797,             # metres per source unit: official length / source length
    # width over the arch cladding 2.002 m -> 2,031.6, height 1.877 -> 1,793.8 (Medium; the source sits ~8 cm higher
    # on bigger tyres)
    SRC_STRETCH=(2.0316 / 2.002, 1.0, 1.7938 / 1.8773),
    SRC_FLIP=False,
    BELT_Z=1.05,                           # side glass lower edge, sloped 0.98 (front) .. 1.13 (rear): the doors' mean
    TIRE_OBJ="Tire",
    # interior (the mod's cabin.py), tyres, tyre lettering, wheel covers (the procedural wheel), underbody plates, the
    # source's cross-car wheel-well boxes (ARCH_LINER instead), arch cameras and the tailgate camera's 2,000-triangle
    # cylinder (its housing Cube.009 stays)
    DROP=("Tire", "Plane.001", "Plane.003", "Plane.006", "Plane.007", "Plane.008", "Plane.009", "Plane.010",
          "Plane.011", "Sphere", "Cylinder", "Cube.01", "Cube.02"),
    # 2 x 2,240 triangles of tow-hook detail in the bumper
    DROP_COMPS=((("Cube",), (-0.7, 2.1, 0.3), (0.7, 2.3, 0.5)),),
    # faces dropped by centre and normal (objects, lo, hi, axis, (dot min, dot max)): the flat panel that closes the
    # source's bed under the tonneau (BED_TUB is the bed), the frunk lid's underside and edges (the pipeline's slab
    # gives it thickness; frunk_tub needs its outline), and the underbody's tunnel over the rear axle (its top 0.18 grid
    # over the bed's floor between the wheel humps: through the floor, a box in the open bed)
    DROP_FACES=((("Body",), (-0.62, -2.28, 1.00), (0.62, -0.97, 1.40), (0, 0, 1), (0.5, 2.0)),
                (("Body.012",), (-0.8, 1.6, 0.7), (0.8, 2.4, 1.1), (0, 0, 1), (-2.0, 0.5)),
                (("Body",), (-0.60, -1.86, 0.50), (0.60, -0.95, 0.95), (0, 0, 1), (-2.0, -0.2)),
                # the rear bumper's black top reaching forward 1 cm over the bed's floor behind the rear humps (y -2.21
                # .. -1.73): the open bed's rear third showed it (game ~8, darker than the walls)
                (("Cube.002", "Cube.003"), (-0.59, -2.19, 0.60), (0.59, -1.70, 0.66), (0, 0, 1), (0.9, 2.0))),
    # inside the cladding (|x| 0.839); the raised openings' upper corners: prep_cybertruck.py's Trim_CT_well
    ARCH_LINER=dict(gap=0.04, inner=0.06, arc=(0, 180), n=17, x=0.82),
    PLATES=(),
    SEAL_CLIP=True,
    RAIL=None,
    DECIMATE={"Cube.006": 400, "Cube.008": 400, "Plane.004": 1400, "Plane.005": 1000},
    PAINT_MAT="Metal",
    MAT_RGB={"Black Plastick": (24, 24, 26), "Trim": (36, 36, 38), "Bed Top": (30, 30, 32),
             "White headlights": (236, 236, 232), "Car Reflection White": (150, 18, 22), "Orange Light": (196, 112, 32),
             "Miror": (120, 126, 132), "Glass Black": (14, 14, 16), "Gluss Button": (40, 40, 44),
             "Inside Grey": (40, 40, 42)},
    GLASS_MATS=("Glass Clear", "Glass Tented"),
    GLASS_OPAQUE=(),
    GLASS_BACKS=("WinLH", "WinLT", "WinRH", "WinRT"),
    ROOF_PANE=("Body.008", 16),
    MIRROR_CAP="-",                        # black mirror housings (official FRONT34): no body-colour cap
    # the bumper's corner lamps (Cube.003) are the brake lights (LAMPS brake, all of them; STOP_X 0), the tailgate's bar
    # and its ends on the body's corners (prep_cybertruck.py Lamp_CT_tailend) the tail lights
    LAMPS=dict(head=("White headlights",), tail=("Car Reflection White",), tail_z=0.3, tail_y=-1.5, blade=None,
               brake=("Cube.003", 0.0)),
    # the front light bar is prep_cybertruck.py's Lamp_CT_head (FIELD headbar: corner to corner and round the corners)
    # part lines, side view (y, z): the source's 4 mm panel gaps. A line of 3+ points is a polyline (z ascending)
    LINES={
        "S": ((0.185, 0.30), (0.185, 1.00)),     # front / rear door seam (vertical); above the belt the B-pillar split
        "BF": ((0.185, 0.30), (0.185, 1.00)),
        "BR": ((0.185, 0.30), (0.185, 1.00)),
        "D": ((-0.661, 1.043), (-0.660, 1.13)),  # rear door's rear edge above the belt (into the glass)
        "R1": ((-0.630, 0.342), (-0.641, 0.53), (-0.661, 1.043)),   # ... and below it (prep: 6-9 cm forward)
        "FQ": ((1.0995, 0.30), (1.0995, 1.00)),  # front door's front edge carried up the glass: the fixed quarter glass
    },
    FRONT_Y=1.0995, SILL_Z=0.33, ARCH=(0.0, -9.0),
    IN_DOOR=dict(up=1.0, x=0.55),
    IN_GATE=dict(y=-2.20, z=0.60, up=1.08, x_up=0.67),   # tailgate; the light bar's middle on its top edge
    DOOR_Y=(1.0995, 0.185, -0.645),
    GATE_Z=0.621,                          # tailgate's lower edge = the bed floor
    REAR_ARCH=(-1.385, 0.37, 0.40),        # the rear wheel (prep FIELD axle: 25.3 mm forward)
    GATE_X=0.76,
    STOP_X=0.0,                            # (LAMPS brake)
    PANELS=dict(x=0.70, z=1.15, front=(0.185, 1.10), rear=(-0.67, 0.185), gate=(-2.2, 0.6), lid=(1.6, 0.8)),
    GUARDS=dict(front=(1.10, 1.0, 0.5), rear=(-0.63, 1.3, 0.5)),
    # (convert.py end_zones) nose / tail under the belt: guards' zones, trim Head / Tail; keep: the front corner
    # markers (lamps stay out of Head / Tail); the tailgate's black top cap round the light bar (Boot, its damage
    # shell in the paint's hue: lamp_zones) into the light zones too (trim)
    END_ZONES=dict(keep=("Orange Light",), trim=("Black Plastick",)),
    # paint faces of these objects split face by face (the source's doors are not separate): doors by in_door(centre)
    # outside |x| PANELS x and under PANELS z
    FACE_PARTS=("Body",),
    PART_OBJS={"TrunkTonneau": ("Body.004",)},
    # side glass (one sheet per side from the A-pillar tip to the C-pillar), the B-pillar applique and the mirror's
    # black sail cut at the door edges
    CUT={("Body.009", 22): ("FQ", "S", "D"), ("Body.010", 444): ("S",), ("Body.010", 108): ("FQ",),
         ("Body.010", 396): ("D",)},
    PLANES={},
    CUT_X=("-",),
    CUT_X_Y=-9.0,
    DOOR_OBJS=("Body.009", "Body.010", "Cube.006", "Cube.007"),
    GATE_OBJS=("Body.005", "Body.003", "Cube.030", "Cube.009"),
    GATE_COMPS=(),
    GATE_CUT_COMPS=(),
    CARBON=None,
    # the fixed quarter glass ahead of the front door: no window part (the real one is fixed), so the roof glass's
    # zone; as WinLT / WinRT (the default for body glass) it went with the rear window
    FIXED_GLASS_Y=1.0995,
    PANES={"Body": {"WinT", "LightBarL", "WinLT", "WinRT"}, "DoorFrontLeft": {"WinLH"}, "DoorFrontRight": {"WinRH"},
           "DoorRearLeft": {"WinLT"}, "DoorRearRight": {"WinRT"}, "TrunkDoor": set(), "EngineDoor": set(),
           "TrunkTonneau": set()},
    # badges: none on the nose or tailgate (official FRONT34 / STUD_REAR); Cyberbeast's laser-etched Cerberus on the
    # tailgate's lower right (official STUD_REAR; tesla.com 2026-10-30): centre x, z, width (grid), on the tailgate
    T_BADGE=None,
    TESLA=None,
    LENS_X=0.0,
    BADGE_Y=(-2.6, -2.33),
    BLADE=False,
    MODELY=None,
    PERF_BADGE=None,
    # three wolf heads, traced off STUD_REAR (about 23 x 18 px there, ~12 cm wide) and mirrored
    CERBERUS=dict(x=0.60, z=0.76, w=0.10, bitmap=(
        ".......##...##.......", "......###...###......", "......####.####......", "...###############...",
        "..#################..", "#####################", "#####################", "#####################",
        "###.#############.###", ".#...###########...#.", ".....###########.....", ".....###########.....",
        "....##..##.##..##....", "...###..##.##..###...", "..........#..........", ".........###.........",
        ".........###.........")),
    CALIPER=None,                          # behind the closed aero covers
    # Body continues under Body.012. Keep a frame over the light bar's seals (they reach back to y=2.284).
    FRUNK_TUB=dict(ledge=0.05, rim=0.025, y=(1.82, 2.20), half=(0.42, 0.36), corner=0.08, taper=0.12, depth=(0.26, 0.17),
                   n=128, cutout=((-0.683, 1.744), (0.683, 1.744), (0.718, 2.050), (0.436, 2.280),
                                   (-0.436, 2.280), (-0.718, 2.050))),
    # the cargo bed (vault; owner's manual p.246, p.249: floor 1,824.6 x 1,295.4 mm between the wheel humps, 1,589 L):
    # floor 1.507 grid from the tailgate's inner panel, so the front wall stands at the rear doors' rear edge like the
    # official side render; its front 0.3 grid lies under the roof's stainless end behind the glass (the tonneau's
    # canister), so the tonneau (the source's cover) keeps its length. y front .. rear (the tailgate's inner panel),
    # floor z (the tailgate's lower edge), the rails' inner edge x and the walls' top z along y (polylines (y, value), y
    # ascending: where the dropped cover met the rails, stepped like it, through prep_cybertruck.py's field; flat ahead
    # of -0.99), wheel humps ((front y, rear y) round the rear axle, half width inside = the floor's 1,295 mm, top z),
    # lining (cabin palette cell). ledge: the walls 3 cm inboard of the rails up to the manual's heights (p.246 A 727.9
    # at the front wall, B 503.8 at the rear: the figure measures floor to the bed's top line), a ledge out to the
    # rails and a riser up to them (the tonneau's rails stand on it)
    BED_TUB=dict(y=(-0.6738, -2.18), z=0.625, rail_x=((-2.26, 0.63), (-0.99, 0.57)),
                 top=((-2.26, 1.089), (-1.675, 1.1057), (-1.668, 1.1931), (-1.17, 1.1959), (-1.164, 1.2431),
                      (-0.99, 1.2619)),
                 ledge=(0.03, ((-2.18, 0.625 + 0.5038 * 0.826), (-0.6738, 0.625 + 0.7279 * 0.826))),
                 hump=((-1.030, -1.730), 0.535, 0.86), cell="dash",
                 # cells per surface (pzveh CABIN_CELLS bed_*, colours in MinidoracatTesla_vehicle.frag): all "dash" like
                 # the tonneau read as one flat dark sheet from the game's camera, open or shut (2026-11-12, game 49 49 53).
                 # The official bed (manual p.246): black composite, a lighter floor with longitudinal ribs, walls
                 # darker downwards (bands at these heights over the floor), the ledge (L-track) an edge light
                 # the floor under the wheel humps ("well"): seen only through the rear wheel wells (a grey band under the
                 # arch's top, game cb6ea37), black like the official's wells
                 shade=dict(floor="bed_floor", rib="bed_rib", rim="bed_rim", well="floor",
                            wall=("bed_wall_lo", "bed_wall_mid", "bed_wall_hi"), bands=(0.16, 0.32),
                            ribs=(10, 0.02, 0.006))),
    # the off-road light bar (official accessory, every Cybertruck here) is prep_cybertruck.py's Lamp_CT_roofbar, on the
    # windshield's upper edge (FIELD lightbar; ROOF_BAR's box on the roof behind the apex is off)
    # light spots (Truck.lua T.Init.BedLight / RoofLight): (x, y) in half extents, "bed" = the bed's centre; the roof
    # bar like vanilla's headlights (yOffset 2.0, Vehicles.lua:1504-1505)
    LIGHTS={"BedLight": (0.0, "bed"), "RoofLight": (0.0, 2.0)},
    # charge port (owner's manual p.190): above the driver's side rear wheel, on the arch's upper trim edge (mesh y
    # pre-centre, z; the rear axle at y -1.39)
    PORT=(-1.405, 0.917),                 # (-1.43, 0.88) through prep_cybertruck.py's field
    # ---- cabin.py (mesh coords, centred): the official fit moved the centre (centre_y -0.0069, zmid -0.0026: nose and
    # tail, lowest point), so these are their old places in the body + (0, 0.0069, 0.0026)
    CABIN_FLOOR=-0.4504,                   # under the seated feet (seat_head.py feet)
    CABIN_FRONT_Y=1.4569,
    TRUNK_Y=-1.4931,                       # (no trunk: the cabin floor runs to its rear wall)
    CABIN_REAR_Y=-0.6161,                  # the cabin's rear wall: 5 cm inside the bed's front wall
    CABIN_ZC=-0.0774,
    SEAM_CLEAR=0.065,
    SEATS=dict(front=dict(w=0.44, back=0.52, recline=32, dy=0.061, dz=-0.135),
               rear=dict(base=1.20, cushions=((-0.40, 0.38), (0, 0.36), (0.40, 0.38)), back=0.46, recline=10, dy=0.032,
                         dz=-0.124),
               sill=None, bin=None),
    PARCEL=None,
    # screen: hung in front of the dash's face, 18.5" (420 x 244 mm), its top 24 mm over the dash top (Car and Driver
    # 2024 side photo: +25 / -211 mm, 15 deg; player DM 2026-12-06: it stood on top of the dash)
    DASH=dict(console=(0, 0.4569, -0.3174), dash=(0, 1.1569, -0.0174), trim=(0, 0.9819, -0.0074),
              light=(0, 0.9839, -0.0374), stand=(0, 0.9721, -0.0174), stand_size=(0.08, 0.0496, 0.03),
              screen=(0, 0.9408, -0.0185), screen_size=(0.3466, 0.2017),
              wheel=(0.7417, 0.1713)),     # wheel: its rim in the reclined driver's hands
    STEERING="squircle",
    DOOR_CARD={
        "front": [
            ("upper trim", "end", (0.05, 0.10), -0.050, None, 0.060, 0.030, "dash", 0.012),
            ("ambient light", "end", (0.07, 0.16), -0.086, None, 0.007, 0.012, "screen", 0.002),
            ("armrest", "rear", 0.07, -0.215, 0.44, 0.050, 0.085, "seat", 0.018),
            ("pull handle", "rear", 0.13, -0.165, 0.26, 0.026, 0.050, "dash", 0.010),
            ("window switches", "rear", 0.31, -0.188, 0.13, 0.012, 0.060, "screen_back", 0.004),
            ("door button", "rear", 0.43, -0.186, 0.035, 0.012, 0.050, "trim", 0.004),
            ("map pocket", "end", (0.10, 0.30), -0.475, None, 0.085, 0.045, "base", 0.015),
            ("speaker grille", "front", 0.20, -0.350, 0.17, 0.130, 0.018, "console", 0.050),
        ],
        "rear": [
            ("upper trim", "end", (0.05, 0.05), -0.050, None, 0.060, 0.030, "dash", 0.012),
            ("ambient light", "end", (0.07, 0.07), -0.086, None, 0.007, 0.012, "screen", 0.002),
            ("armrest", "front", 0.06, -0.215, 0.38, 0.050, 0.080, "seat", 0.018),
            ("pull handle", "front", 0.10, -0.165, 0.22, 0.026, 0.050, "dash", 0.010),
            ("window switches", "front", 0.32, -0.188, 0.09, 0.012, 0.055, "screen_back", 0.004),
            ("map pocket", "end", (0.32, 0.05), -0.440, None, 0.080, 0.040, "base", 0.015),
            ("speaker grille", "front", 0.08, -0.330, 0.14, 0.110, 0.018, "console", 0.045),
        ],
    },
    # the black splash flap under each rear arch's front leg (official SIDE / FRONT34 / REAR34: 6-7 cm under the sill,
    # its front edge chamfered, its rear face 4.5 cm ahead of the tyre at 0.21-0.30 m), a palette cell so the skin's
    # UV layout stays (convert.py cell_prisms); the front arches' rear legs have none (REAR34 sees no flap there)
    CELL_PRISMS=(dict(cell="base", x=(0.6525, 0.7930),
                      yz=((-1.0160, 0.1798), (-0.9086, 0.1798), (-0.8797, 0.2458), (-0.8797, 0.2541), (-1.0160, 0.2541))),),
    # the rear bumper's near corner, lower part (official FRONT34 / SIDE / REAR34, round 5): the bumper's lower outer edge
    # behind the rear arch up under its crease and 1 cm in, prep_cybertruck.py's skid (FIELD skid, kept as the UV
    # layout's shape) to the official outline: its bottom 0.7-2.3 cm up, its back 1-2 cm out, narrower, its front top up
    # under the raised bumper edge (a 3 px gap there, offline view N). Moved after the
    # unwrap and the skins so every skin texel stays (convert.py hold_move); points (|x|, y, z) old -> new
    UV_HOLD_MOVE=dict(tol=0.004, pts=(
        ((0.833, -1.8205, 0.28), (0.823, -1.8205, 0.324)), ((0.82, -1.898, 0.3035), (0.81, -1.898, 0.344)),
        ((0.79, -1.84, 0.31), (0.785, -1.84, 0.34)), ((0.74, -1.84, 0.226), (0.75, -1.84, 0.233)),
        ((0.76, -2.06, 0.37), (0.665, -2.06, 0.37)), ((0.7, -2.06, 0.245), (0.665, -2.06, 0.263)),
        ((0.6, -2.24, 0.4), (0.52, -2.262, 0.4)), ((0.53, -2.24, 0.274), (0.54, -2.262, 0.297)),
        ((0.6, -2.265, 0.4), (0.52, -2.275, 0.4)), ((0.55, -2.265, 0.372), (0.52, -2.275, 0.368)))),
    # TeslaArmor's visible kit (armor.py; keys as model_y.py's ARMOR): front guard, sill tubes, rear guard, no roof rack
    # (user 2026-11-22). keep: the plates (|x| half width, z bottom, top; the source has no plates: the front one on the
    # black bumper over the grille, the rear one in the bumper's recess under the tailgate, |x| < 0.25, z 0.48-0.62)
    ARMOR=dict(
        keep=dict(front_plate=(0.18, 0.39, 0.52), rear_plate=(0.18, 0.48, 0.62)),
        # steel tubes, thicker than the Model Y's; the front bar folded at the nose's chamfer (knots), the rear one
        # straight; the rear loops' top under the open tailgate (its underside 0.478 over the ground)
        front=dict(z=0.34, top=0.50, x=0.71, corners=[(0.44, 0.70)], brackets=(0.15, 0.40), gap=0.025, r=0.026, sides=10,
                   bend=0.04, knots=(0.0, 0.22, 0.71)),
        rear=dict(z=0.33, top=0.44, x=0.71, corners=[(0.44, 0.70)], brackets=(0.15, 0.40), gap=0.025, r=0.026, sides=10,
                  bend=0.04),
        sill=dict(z=0.27, y=(-0.84, 1.04), r=0.025, sides=10, gap=0.012, bend=0.05, brackets=(-0.45, 0.10, 0.65)),
        roof=None,
    ),
    # police push bar (pushbar.py, livery packs): posts outside the front plate (|x| 0.18 + their stand-off), the low
    # bar under it (0.39), the high one over it; the brackets back under the wedge nose's sloping underside
    PUSHBAR=dict(x=0.33, post=(0.055, 0.05), z=(0.275, 0.80), bars=(0.33, 0.66), bar=(0.035, 0.04), pad=(0.04, 0.012),
                 gap=0.02, mount=(0.29, 0.10)),
    # TeslaRoofRack (roofrack.py, card #146): the roof behind the apex (y 0.40, the light bar ahead of it on the
    # windshield's top edge) slopes ~7 deg down to the sail over the bed's front wall (y -0.67); the feet on the
    # roof's edge (|x| 0.50, the glass roof inside). One model per item, keyed by model id (file <NAME>_<id>,
    # Upgrades.lua T.RoofRack.MODEL); keys as ARMOR roof, style basket / deck / bed (roofrack.py)
    ROOF_RACK=dict(
        RoofRack=dict(style="basket", x=0.44, y=(-0.58, 0.28), feet_x=0.50, bars=(-0.46, 0.16), bar=(0.03, 0.022),
                      gap=0.03, r=0.013, sides=8, rail=0.06, corner=0.06, slats=(-0.2, 0.0, 0.2), slat_r=0.009),
        RoofRackDeck=dict(style="deck", x=0.47, y=(-0.60, 0.30), feet_x=0.50, bars=(-0.46, 0.16), bar=(0.03, 0.022),
                          gap=0.03, corner=0.03, edge=(0.03, 0.03), slat=(0.05, 0.008), slats=7, fairing=(0.05, 55)),
        # the bed rack (user 2026-12-10, shaped after an aftermarket Cybertruck bed rack at its real size: 2.34 m long,
        # 7.4 cm tall at the front and 38.4 cm at the rear, solid steel side panels punched with a checkerboard of T /
        # inverted-T slots and small round holes plus triangular cutouts at the front tip and rear lower edge): on the
        # roof's side rails and the sails from over the rear doors (y -0.12) to short of the tailgate (y -2.05), level.
        # x / x_front: panels' |x| at rear / front; bars: 5 cross bars' y; front_rake / rake: front and rear slanted
        # end runs; panel: strip width, plate thickness; sill_gap / sill_bend: lower edge clearance over the sail and
        # the two-segment slope break fraction; feet: 3 rubber foot pairs under the seams; lamp: rear-bar lamp housing
        # (non-lighting); pitch: (du, dv) slot grid; tee: (width, height, bar_h, stem_w); dot: (radius, sides, dx from
        # the T/invT column centre); margin: (top, bottom, slanted-end inset); segments: the 3 T-slot zones and the
        # front / rear triangle cutouts measured off the orthographic product drawing
        RoofRackBed=dict(
            style="bed", x=0.675, x_front=0.55, y=(-2.05, -0.12), level=True, bar=(0.03, 0.022), gap=0.043,
            bars=(-0.245, -0.662, -0.995, -1.382, -1.795), front_rake=0.112, rake=0.153, panel=(0.03, 0.012),
            sill_gap=0.015, sill_bend=0.50, feet=(-0.355, -1.063, -1.823), lamp=(0.10, 0.035, 0.04),
            pitch=(0.0438, 0.0448), tee=(0.0359, 0.0315, 0.0120, 0.0115), dot=(0.0040, 6, 0.0160),
            margin=(0.034, 0.020, 0.014),
            segments=dict(
                panels=(
                    dict(ul=0.273, sl=0.10, ur=0.886, sr=0.08, u0=0.3120, v0=0.0508, parity=0, vbot=None, mbot=0.020),
                    dict(ul=0.970, sl=0.10, ur=1.629, sr=0.11, u0=1.0148, v0=0.0508, parity=1, vbot=None, mbot=0.027),
                    dict(ul=1.710, sl=0.13, ur=None, sr=None, u0=1.7338, v0=0.0488, parity=0, vbot=0.246, mbot=0.020),
                ),
                tris=(
                    # front tip: 3 triangular cutouts
                    ((0.0658, 0.0538), (0.1156, 0.0279), (0.1276, 0.0558)),
                    ((0.1336, 0.0259), (0.1774, 0.0259), (0.1475, 0.0459)),
                    ((0.1834, 0.0399), (0.1854, 0.0658), (0.1575, 0.0578)),
                    # rear slanted section lower edge: 4 zigzag triangular cutouts
                    ((1.7446, 0.2612), (1.7645, 0.2592), (1.7466, 0.2692)),
                    ((1.7665, 0.2751), (1.7884, 0.2672), (1.8064, 0.2811)),
                    ((1.8024, 0.2592), (1.8602, 0.2592), (1.8303, 0.2771)),
                    ((1.8423, 0.2871), (1.8821, 0.2652), (1.8981, 0.2951)),
                ),
            ),
        ),
    ),
)
