#version 120

// Model Y body, doors, tailgate, frunk lid and the cabin glass in one draw each: vanilla vehicle_multiuv.frag for the
// paint, plus the see-through glass and the 3-D cabin, told apart by UV1 (scripts/blender/skf/convert.py pieces):
//   UV1 u in [0, 1]  paint: vanilla vehicle_multiuv / _noreflect plus the paint sheen (SHEEN_* below)
//   UV1 u in [2+2k+16d, 3+2k+16d]  glass face of pane zone k (GLASS_ZONE below, convert.py GLASS_ZONES) of door d
//                    (cabin.py SHELL_DOORS 1-based, 0 the body's; pzveh.py GLASS_DOOR_U): UV1 - (2+2k+16d, 0) is its
//                    damage UV; translucent per pane, a hole when the window is removed, open or smashed (uninstall
//                    matrices), cracks and blood turn it opaque where marked. The zone rides in UV1, not the mask:
//                    the mask is bilinear and only counts within 0.01 of a zone colour, so a glass edge read from it
//                    is a staircase of its 512 texels. A door's window is in the door's mesh (skinned, it swings) and
//                    a closed copy in the cabin glass model (static, drawn after every door, so it blends over a far
//                    door instead of hiding it by depth): the door's own draws while door d's bit is set (open or
//                    swinging, Liftgate.lua L.FLIP), the copy while it is clear and the door is fitted
//   UV1 u <= -2.5    cabin: palette cell = -2.5 - u (CABIN below; u, since the loader flips v, ImportedStaticMesh.java:
//                    59); lit with a floor so seats keep an outline at night, the screen glows. The shell's faces in a
//                    door opening carry door k + d = 1 - v (cabin.py SHELL_DOORS; d < 0 inside the opening, linear,
//                    so the cut follows the sill / arch / tailgate edge per pixel) and are dropped there while that
//                    door's bit is set (bit k-1 of the paint hue's integer part, Liftgate.lua syncShell; every hue
//                    reader takes it mod 1) or it is removed (its uninstall slot, BaseVehicle.doDoorDamage /
//                    doOtherBodyWorkDamage)
// Inside one mesh the triangles draw in index order: paint, cabin, glass (pzveh.py order_faces), so the glass blends
// over the cabin and the seated characters drawn before the car.
// A mod shader name is never swapped for _noreflect (ModelManager.java:1298-1311): the vertex shader reports whether
// the reflection maps are bound (reflections on and GL 3.3, Model.java:556-570) and the reflection terms scale by it,
// which leaves exactly vehicle_multiuv_noreflect.frag when they are not.

varying vec3 vertColour;
varying vec3 vertNormal;
varying vec2 texCoords;
varying vec2 texCoords1;
varying vec4 positionEye;
varying float reflectionsOn;
varying vec3 viewModel;
varying float skinned;      // 1 in the skinned vert (doors), 0 in the static one (body, cabin glass)

uniform sampler2D Texture0;
uniform vec4 TexturePainColor;
uniform sampler2D TextureRust;
uniform float TextureRustA;
uniform sampler2D TextureMask;
uniform sampler2D TextureLights;
uniform sampler2D TextureDamage1Overlay;
uniform sampler2D TextureDamage1Shell;
uniform sampler2D TextureDamage2Overlay;
uniform sampler2D TextureDamage2Shell;
uniform sampler2D TextureReflectionA;
uniform sampler2D TextureReflectionB;
uniform vec3 ReflectionParam; // x: 1-A, 0 - B; y - reflection windows; z - reflection body

uniform mat4 TextureUninstall1;
uniform mat4 TextureUninstall2;
uniform mat4 TextureLightsEnables1;
uniform mat4 TextureLightsEnables2;
uniform mat4 TextureDamage1Enables1;
uniform mat4 TextureDamage1Enables2;
uniform mat4 TextureDamage2Enables1;
uniform mat4 TextureDamage2Enables2;
uniform mat4 MatBlood1Enables1;
uniform mat4 MatBlood1Enables2;
uniform mat4 MatBlood2Enables1;
uniform mat4 MatBlood2Enables2;

uniform vec3 TintColour;

uniform vec3 AmbientColour;
uniform vec3 Light0Direction;
uniform vec3 Light0Colour;
uniform vec3 Light1Direction;
uniform vec3 Light1Colour;
uniform vec3 Light2Direction;
uniform vec3 Light2Colour;
uniform vec3 Light3Direction;
uniform vec3 Light3Colour;
uniform vec3 Light4Direction;
uniform vec3 Light4Colour;

#include "util/math"
#include "util/SphereMap"
#include "util/dommat4"

#include "vehicle_common.frag"

// vanilla addDamage (vehicle_common.frag.glsl:6-15) with the shell's own saturation scaled to the paint's. Our skins are
// full colour; setColorHSV only tints the damage (convert.py: s = the skin's median paint S + 0.47, the shells' median S
// 0.03). Vanilla adds the shell's S (its rust-brown texels, up to 0.3) on top and gives it the paint hue, which on a
// white car (median S 0.005-0.04, hue meaningless) painted the scratches pink or lilac; vanilla's own white and black
// cars have S 0-0.1 against its 0.5 offset, so their scratches come out grey. Here the shell S scales the paint's:
// paint S 0.5 and over is vanilla exactly, a white car's scratches stay white
vec3 addPaintDamage(vec3 col, vec4 texDamage, vec3 paintHSV, float alpha)
{
	vec3 fragHSV = rgb2hsv(texDamage.xyz).xyz;
	float paintS = max(paintHSV.y - 0.47, 0.0);
	fragHSV.x = paintHSV.x;
	fragHSV.y = clamp(paintS + (fragHSV.y - 0.03) * min(2.0 * paintS, 1.0), 0.0, 0.9999);
	fragHSV.z = clamp(fragHSV.z + paintHSV.z - 0.5, 0.0, 0.9999);
	fragHSV.xyz = mod(fragHSV.xyz, 1.0);
	return mix(col, hsv2rgb(fragHSV), texDamage.a * 0.75 * alpha);
}

// glass calibration knobs: opacity per pane (alpha = share of the glass colour over the cabin), glass colour
// (game-readable, not the car's light transmission: the driver and the seats must read at default zoom by day)
const float A_WINDSCREEN = 0.22;   // WinT
const float A_FRONT_SIDE = 0.28;   // WinLH, WinRH
const float A_REAR = 0.40;         // WinLT, WinRT, WinH (privacy glass)
const float A_ROOF = 0.50;         // LightBar L (colZone25): the roof glass, unused by any Tesla light
const vec3 GLASS_TINT = vec3(0.06, 0.06, 0.07);
// a car's darker glass (cars/<car>.py GLASS_SHADE; level 0 the family's above, unchanged): the share of the see-through
// left that is closed, and a tea-brown tint with less sky (Roadster Rocket: the official canopy reads near opaque;
// 1 mid: the driver's outline shows, 2 deep: the cabin nearly gone at default zoom; 0.45 / 0.80 read alike, b1-deep2)
const float GLASS_SHUT[3] = float[3](0.0, 0.60, 0.93);
const vec3 GLASS_DARK = vec3(0.12, 0.075, 0.04);
const float SKY_MIX_DARK = 0.15;
const vec3 SKY = vec3(0.50, 0.60, 0.75);
const float SKY_MIX = 0.30;        // vanilla windows mix 30 % reflection at refWindows 0.4 (vehicle_multiuv.frag:151)
// glass zone k (convert.py GLASS_ZONES): WinT, WinH, WinLH, WinLT, WinRH, WinRT, LightBar L (the roof glass)
const vec3 GLASS_ZONE[7] = vec3[7](colZone11, colZone12, colZone9, colZone10, colZone7, colZone8, colZone25);

// paint sheen (calibration knobs): the skin carries no highlight, so the gloss that moves as the car turns is drawn
// here, on paint texels only (skin alpha 254, convert.py PAINT_ALPHA). Blinn-Phong from the sky and from the nearby
// lights Light0-4, times refBody (ReflectionParam.z: 0.3, 0.1 on a rusty car, BaseVehicle.java:5987-5992) over its
// usual 0.3; Fresnel raises the sky reflection's share toward grazing angles.
// Model space (decoded in game, tesla-sheen-1027f): +X the car's right, +Y up, +Z forward, mirrored, so cross(up, x)
// turns the other way than in the world. The sky's direction is fixed in the world, built from the camera, which never
// turns: SHEEN_SUN = (camera left, up, toward the camera); scaled by AmbientColour, it fades with the daylight
const vec3 SHEEN_SUN = vec3(0.45, 0.85, -0.25);
const float SHEEN_POW = 16.0;      // lobe: half height about 17 degrees off the mirror direction
const float SHEEN_SKY = 0.22;      // peak added at full daylight
const float SHEEN_LAMP = 0.45;     // peak added per unit of a nearby light's colour
const float SHEEN_LAMP_UP = 0.5;   // a nearby light's direction gets this much up (its height is lost, below)
const float SHEEN_FRESNEL = 1.5;   // sky reflection share x (1 + SHEEN_FRESNEL x (1 - n.v)^5)
// finish flags in the skin alpha (convert.py PAINT_ALPHAS; Model Y / Model 3 paint is 254 = gloss above):
// 253 brushed stainless (Cybertruck): a tighter, brighter lobe and a stronger sky reflection, metal-like;
// 252 satin wrap film: a wide, weak lobe and no Fresnel boost;
// 251 gloss with a weaker sun lobe (Model X Pearl White: the full lobe pushed 31.5 % of its lit paint to white against
// the official 14 %; in game at 0.62: 11.8 %, E2E GameMX 2026-11-13);
// 250 the same, weaker still (Model S Pearl White: its paint sits ~20 levels brighter than Model 3's at the same
// official median, 31 % white against the official 6 %; Model X at this gain: 0 %, so a flag each)
const float SHEEN_STEEL_POW = 40.0;
const float SHEEN_STEEL_GAIN = 1.2;  // 1.6: the hood read near white (tesla-ctbody-1030a)
const float SHEEN_STEEL_REF = 1.0;  // sky reflection share x (1 + this)
const float SHEEN_MATTE_POW = 6.0;
const float SHEEN_MATTE_GAIN = 0.35;
const float SHEEN_SOFT_GAIN = 0.62;  // 251 (calibration knob: game white share >= 250, paint_sheet.py)
const float SHEEN_SOFT2_GAIN = 0.48; // 250 (the same knob for Model S: E2E GameMS tune/ms-sheen2-1113; 42f4cdf at 0.45 3.7 % white)

// a nearby light as the vehicle shader gets it: (right, forward, height) of the direction to it, the height taken
// at the ground (BaseVehicle.getLocalPos sets y 0, ModelSlotRenderData.java:256-262; Shader.setLight swaps y / z,
// :530-554; a lamp behind-left decoded (-0.82, -0.55, -0.07), tesla-sheen-1027f), so vanilla's diffuse lights the
// roof for a lamp ahead. Swapped back to (right, up, forward) here
vec3 lampSheen(vec3 dir, vec3 colour, vec3 n, vec3 v, float lobe)
{
	vec3 l = normalize(vec3(dir.x, max(dir.z, 0.0) + SHEEN_LAMP_UP, dir.y));
	return colour * SHEEN_LAMP * pow(max(dot(n, normalize(l + v)), 0.0), lobe);
}

// cabin palette, sRGB 0-255, in pzveh.py CABIN_CELLS order. Black interior a step lighter than life so the seats
// read against the floor through the glass (calibration knob)
const vec3 CABIN[17] = vec3[17](
	vec3(22.0, 22.0, 24.0),     // floor
	vec3(40.0, 40.0, 44.0),     // liner
	vec3(100.0, 100.0, 106.0),  // seat
	vec3(30.0, 30.0, 32.0),     // base
	vec3(58.0, 58.0, 62.0),     // dash
	vec3(112.0, 106.0, 98.0),   // trim
	vec3(46.0, 46.0, 50.0),     // console
	vec3(28.0, 28.0, 30.0),     // wheel
	vec3(16.0, 16.0, 18.0),     // screen_back
	vec3(170.0, 192.0, 214.0),  // screen: lit by itself
	// the Cybertruck's cargo bed (convert.py bed_tub, BED_TUB shade): the floor a step over the walls, light ribs,
	// the walls darker downwards, the ledge's edge light; the closed tonneau stays dash (game ~0.845 x in daylight)
	vec3(88.0, 88.0, 92.0),     // bed_floor
	vec3(120.0, 120.0, 126.0),  // bed_rib
	vec3(44.0, 44.0, 48.0),     // bed_wall_lo
	vec3(58.0, 58.0, 62.0),     // bed_wall_mid
	vec3(72.0, 72.0, 76.0),     // bed_wall_hi
	vec3(128.0, 128.0, 134.0),  // bed_rim
	// the Cybercab's dash band (rider guide p.7 x742: silver-white over the dark lower dash)
	vec3(226.0, 226.0, 230.0)); // silver
const int CABIN_SCREEN = 9;
const float NIGHT_FLOOR = 0.12;    // cabin's lowest lighting (calibration knob)

// light bar (part lightbar of a livery pack's car: model MinidoracatTesla_Lightbar, scripts/blender/skf/lightbar.py):
// UV1 u = -LB_U - 0.5 - cell, its own palette, no texture (a part model gets the car's skin, Model.java:534-546, so
// no skin can paint it). The lens cells LB_LENS0 + 2 x colour + side light with the engine's light bar slots: side 0
// = L = TextureLightsEnables2 slot 2 ([2][0]), 1 = R = slot 13 ([1][3]) (BaseVehicle.java:5936-5958; slot i at
// [i % 4][i / 4], uploaded transposed, Shader.java:712-716). Lit: the colour alone, after lighting (as vanilla's
// lamps); off: a smoked lens of that colour under the lighting. A car without lightbar {} never sets either slot.
const float LB_U = 64.0;
const int LB_LENS0 = 8;
const vec3 LB_CELL[3] = vec3[3](
	vec3(20.0, 20.0, 22.0),     // housing: black anodised aluminium
	vec3(12.0, 12.0, 12.0),     // feet: rubber
	vec3(34.0, 35.0, 40.0));    // centre module: smoked
const vec3 LB_LIT[4] = vec3[4](vec3(1.0, 0.10, 0.06), vec3(0.12, 0.32, 1.0), vec3(1.0, 0.55, 0.05), vec3(1.0, 1.0, 1.0));
const float LB_CORE = 0.28;        // a lit lens's white core (calibration knob)
const float LB_SMOKE = 0.16;       // an unlit lens: this much of its colour over the housing's (calibration knob)
// taxi sign (part TeslaTaxiSign: model MinidoracatTesla_TaxiSign, lightbar.py SHAPE=taxi) on the same palette: its
// face, cell LB_SIGN, lights with either headlight (slot 4 HeadlightRight = [0][1], 8 HeadlightLeft = [0][2]; the
// engine sets them while the headlights are on with charge in the 12V battery, BaseVehicle.java:5892-5919); its letters
// and feet are cell 1, its base cell 0. Cells 3-7 stay free. 17: LB_LAMP.
const int LB_SIGN = 16;
const vec3 LB_SIGN_COL = vec3(1.0, 0.76, 0.08);   // taxi yellow
const float LB_SIGN_CORE = 0.18;   // a lit face's white core (calibration knob)
// livery pack's own part lamp face (public contract: shader MinidoracatTesla_vehicle, UV1 (-81.5, 0.5) = cell LB_LAMP
// with v = 0.5 and other v reserved, same headlight condition as LB_SIGN; MinidoracatTeslaAPI.SHADER_API = 1). Cells >
// LB_SIGN without their own colour fall back to white (18+ stay white on this version); cells < LB_LENS0 clamp to
// LB_CELL so no cell reads past the palette.
const int LB_LAMP = 17;
const vec3 LB_LAMP_COL = vec3(238.0, 238.0, 230.0) / 255.0;   // unlit white lens (calibration knob)
const float GLASS_DOOR_U = 16.0;   // pzveh.py
const float GLASS_TINT_U = 128.0;  // pzveh.py: a car's glass tint level (GLASS_SHUT) rides UV1 u + this x the level

// door d (cabin.py SHELL_DOORS, 1-based): its bit in the paint hue's integer part (open or swinging, Liftgate.lua)
float doorBit(int door)
{
	return mod(floor(floor(TexturePainColor.x) / exp2(float(door - 1))), 2.0);
}
// door d removed: uninstall slot i at [i % 4][i / 4] (uploaded transposed, Shader.setMatrix): 1, 8, 5, 12 and 2nd 10
float doorGone(int door)
{
	return door == 1 ? TextureUninstall1[1][0] : door == 2 ? TextureUninstall1[0][2]
		: door == 3 ? TextureUninstall1[1][1] : door == 4 ? TextureUninstall1[0][3] : TextureUninstall2[2][2];
}

void main()
{
	float glassFace = step(1.5, texCoords1.x);
	float glassTint = glassFace * floor((texCoords1.x - 2.0) / GLASS_TINT_U);
	float u1x = texCoords1.x - GLASS_TINT_U * glassTint;
	float glassDoor = glassFace * floor((u1x - 2.0) / GLASS_DOOR_U);
	float glassZone = glassFace * floor((u1x - 2.0 - GLASS_DOOR_U * glassDoor) * 0.5);
	vec2 uv1 = vec2(u1x - glassFace * (2.0 + 2.0 * glassZone + GLASS_DOOR_U * glassDoor), texCoords1.y);

	// a door's window: the door's own while its bit is set, the closed copy in the glass model while it is clear
	if (glassDoor > 0.5)
	{
		int d = int(glassDoor + 0.5);
		if (abs(doorBit(d) - skinned) > 0.5 || skinned < 0.5 && doorGone(d) > 0.5)
			discard;
	}

	vec3 normal = normalize(vertNormal);
	vec4 tex = texture2D(Texture0, texCoords);

	vec3 col = tex.xyz;
	float dotprod;

	vec4 texColorMask = texture2D(TextureMask, texCoords);
	if (glassFace > 0.5)
		texColorMask.xyz = GLASS_ZONE[int(glassZone)];
	vec4 texColorRust = texture2D(TextureRust, uv1);
	vec4 texColorLights = texture2D(TextureLights, texCoords);
	vec4 texColorDamage1Overlay = texture2D(TextureDamage1Overlay, uv1);
	vec4 texColorDamage1Shell = texture2D(TextureDamage1Shell, uv1);
	vec4 texColorDamage2Overlay = texture2D(TextureDamage2Overlay, uv1);
	vec4 texColorDamage2Shell = texture2D(TextureDamage2Shell, uv1);

	vec3 lighting = AmbientColour;
	dotprod = max(dot(normal, normalize(Light0Direction)), 0.0);
	quantise(dotprod, 3.0);
	lighting += Light0Colour * dotprod;

	dotprod = max(dot(normal, normalize(Light1Direction)), 0.0);
	quantise(dotprod, 3.0);
	lighting += Light1Colour * dotprod;

	dotprod = max(dot(normal, normalize(Light2Direction)), 0.0);
	quantise(dotprod, 3.0);
	lighting += Light2Colour * dotprod;

	dotprod = max(dot(normal, normalize(Light3Direction)), 0.0);
	quantise(dotprod, 3.0);
	lighting += Light3Colour * dotprod;

	dotprod = max(dot(normal, normalize(Light4Direction)), 0.0);
	quantise(dotprod, 3.0);
	lighting += Light4Colour * dotprod;

	vec3 TintColourNew = desaturate(TintColour, 0.3);

	if (texCoords1.x < 0.5 - LB_U)
	{
		int cell = int(-texCoords1.x - LB_U);
		vec3 lit = clamp(lighting, NIGHT_FLOOR, 1.0) * TintColourNew;
		if (cell == LB_SIGN)
		{
			float headlit = max(TextureLightsEnables2[0][1], TextureLightsEnables2[0][2]);
			gl_FragColor = vec4(mix(LB_SIGN_COL * lit, mix(LB_SIGN_COL, vec3(1.0), LB_SIGN_CORE), step(0.5, headlit)), TexturePainColor.a);
			return;
		}
		if (cell > LB_SIGN)
		{
			float headlit = max(TextureLightsEnables2[0][1], TextureLightsEnables2[0][2]);
			gl_FragColor = vec4(mix(LB_LAMP_COL * lit, vec3(1.0), step(0.5, headlit)), TexturePainColor.a);
			return;
		}
		if (cell < LB_LENS0)
		{
			gl_FragColor = vec4(LB_CELL[cell < 3 ? cell : 2] / 255.0 * lit, TexturePainColor.a);
			return;
		}
		int k = cell - LB_LENS0;
		int colour = k / 2;
		vec3 c = LB_LIT[colour];
		float on = (k - 2 * colour) == 0 ? TextureLightsEnables2[2][0] : TextureLightsEnables2[1][3];
		vec3 off = mix(LB_CELL[0] / 255.0, c, LB_SMOKE) * lit;
		gl_FragColor = vec4(mix(off, mix(c, vec3(1.0), LB_CORE), step(0.5, on)), TexturePainColor.a);
		return;
	}

	if (texCoords1.x < -1.0)
	{
		float kd = 1.0 - texCoords1.y;
		int door = int(floor(kd + 0.5));
		if (door > 0 && kd < float(door))
		{
			float open = doorBit(door);
			float gone = doorGone(door);
			if (open + gone > 0.5)
				discard;
		}
		int cell = int(-texCoords1.x - 2.0);
		vec3 c = CABIN[cell] / 255.0;
		vec3 lit = c * clamp(lighting, NIGHT_FLOOR, 1.0) * TintColourNew;   // util/math's overloads hide the vec3 builtins
		float glow = cell == CABIN_SCREEN ? 1.0 : 0.0;
		gl_FragColor = vec4(mix(lit, c * 0.85, glow), TexturePainColor.a);
		return;
	}

	lighting.x = clamp(lighting.x, 0.0, 1.0);
	lighting.y = clamp(lighting.y, 0.0, 1.0);
	lighting.z = clamp(lighting.z, 0.0, 1.0);

	mat4 texen1 = mat4( 0.0 );
	texen1[0][0] = (1.0-step(0.01,length(texColorMask.xyz-colZone1)));
	texen1[0][1] = (1.0-step(0.01,length(texColorMask.xyz-colZone2)));
	texen1[0][2] = (1.0-step(0.01,length(texColorMask.xyz-colZone3)));
	texen1[0][3] = (1.0-step(0.01,length(texColorMask.xyz-colZone4)));
	texen1[1][0] = (1.0-step(0.01,length(texColorMask.xyz-colZone5)));
	texen1[1][1] = (1.0-step(0.01,length(texColorMask.xyz-colZone6)));
	texen1[1][2] = (1.0-step(0.01,length(texColorMask.xyz-colZone7)));
	texen1[1][3] = (1.0-step(0.01,length(texColorMask.xyz-colZone8)));
	texen1[2][0] = (1.0-step(0.01,length(texColorMask.xyz-colZone9)));
	texen1[2][1] = (1.0-step(0.01,length(texColorMask.xyz-colZone10)));
	texen1[2][2] = (1.0-step(0.01,length(texColorMask.xyz-colZone11)));
	texen1[2][3] = (1.0-step(0.01,length(texColorMask.xyz-colZone12)));
	texen1[3][0] = (1.0-step(0.01,length(texColorMask.xyz-colZone13)));
	texen1[3][1] = (1.0-step(0.01,length(texColorMask.xyz-colZone14)));
	texen1[3][2] = (1.0-step(0.01,length(texColorMask.xyz-colZone15)));
	texen1[3][3] = (1.0-step(0.01,length(texColorMask.xyz-colZone16)));

	mat4 texen2 = mat4( 0.0 );
	texen2[0][0] = (1.0-step(0.01,length(texColorMask.xyz-colZone17)));
	texen2[0][1] = (1.0-step(0.01,length(texColorMask.xyz-colZone18)));
	texen2[0][2] = (1.0-step(0.01,length(texColorMask.xyz-colZone19)));
	texen2[0][3] = (1.0-step(0.01,length(texColorMask.xyz-colZone20)));
	texen2[1][0] = (1.0-step(0.01,length(texColorMask.xyz-colZone21)));
	texen2[1][1] = (1.0-step(0.01,length(texColorMask.xyz-colZone22)));
	texen2[1][2] = (1.0-step(0.01,length(texColorMask.xyz-colZone23)));
	texen2[1][3] = (1.0-step(0.01,length(texColorMask.xyz-colZone24)));
	texen2[2][0] = (1.0-step(0.01,length(texColorMask.xyz-colZone25)));
	texen2[2][1] = (1.0-step(0.01,length(texColorMask.xyz-colZone26)));
	texen2[2][2] = (1.0-step(0.01,length(texColorMask.xyz-colZone27)));

	float windowAlpha = clamp(texen1[1][2] + texen1[1][3] + texen1[2][0] + texen1[2][1] + texen1[2][2] + texen1[2][3], 0.0, 1.0);

	if (glassFace > 0.5)
	{
		// removed, open or smashed window: the pane is a hole onto the cabin
		if (dommat4(texen1, TextureUninstall1) + dommat4(texen2, TextureUninstall2) > 0.5)
			discard;

		// the roof glass (LightBar L) has no part, so no damage; the debug "Damage1/2 everywhere" options would
		// otherwise lay the untinted shell (its raw colour) over it (E2E TeslaCabin-modely-after-1024b Fwin-S-Damage2)
		float noDamage = 1.0 - texen2[2][0];
		float g2en = noDamage * step(0.5, dommat4(texen1, TextureDamage1Enables1) + dommat4(texen2, TextureDamage1Enables2));
		float g3en = noDamage * step(0.5, dommat4(texen1, TextureDamage2Enables1) + dommat4(texen2, TextureDamage2Enables2));

		float alpha = A_WINDSCREEN * texen1[2][2] + A_FRONT_SIDE * (texen1[1][2] + texen1[2][0])
			+ A_REAR * (texen1[1][3] + texen1[2][1] + texen1[2][3]) + A_ROOF * texen2[2][0];
		int tint = int(glassTint + 0.5);
		if (tint > 0)
			alpha = mix(alpha, 1.0, GLASS_SHUT[tint]);

		vec3 g = tint > 0 ? mix(GLASS_DARK, SKY, SKY_MIX_DARK) : mix(GLASS_TINT, SKY, SKY_MIX);
		g = mix(g, texColorRust.xyz, texColorRust.a * TextureRustA);

		// blood under the cracks, as vanilla windows; cracked or bloody glass turns opaque where marked
		float gIntensity = dommat4(texen1, MatBlood1Enables1) + dommat4(texen2, MatBlood1Enables2);
		float gMaskAlpha = step(0.5, dommat4(texen1, MatBlood2Enables1) + dommat4(texen2, MatBlood2Enables2));
		vec3 bloodless = g;
		g = addBlood(texColorDamage2Overlay, texColorDamage1Overlay, gIntensity, gMaskAlpha, lighting, TintColourNew, g);
		float marked = clamp(length(g - bloodless) * 4.0, 0.0, 1.0);

		g = mix(g, texColorDamage1Shell.xyz, texColorDamage1Shell.a * g2en);
		g = mix(g, texColorDamage2Shell.xyz, texColorDamage2Shell.a * g3en);
		marked = max(marked, max(texColorDamage1Shell.a * g2en, texColorDamage2Shell.a * g3en));
		alpha = mix(alpha, 1.0, marked);

		gl_FragColor = vec4(g * lighting * TintColourNew, alpha * TexturePainColor.a);
		return;
	}

	// the light bar's slots (L 2 = colZone25, R 13 = colZone24) light the light bar model only (above): colZone25 is
	// our roof glass, and no body texel may flash with them
	mat4 lightsEn2 = TextureLightsEnables2;
	lightsEn2[2][0] = 0.0;
	lightsEn2[1][3] = 0.0;
	float t1en = step(0.5, dommat4(texen1, TextureLightsEnables1) + dommat4(texen2, lightsEn2) );
	float t2en = step(0.5, dommat4(texen1, TextureDamage1Enables1) + dommat4(texen2, TextureDamage1Enables2) );
	float t3en = step(0.5, dommat4(texen1, TextureDamage2Enables1) + dommat4(texen2, TextureDamage2Enables2) );
	float t4en = step(0.5, dommat4(texen1, TextureUninstall1) + dommat4(texen2, TextureUninstall2) );

	float frontAlpha = clamp(texen1[0][0] + texen2[0][1] + texen2[0][2], 0.0, 1.0);
	float tailAlpha = clamp(texen1[0][1] + texen2[0][3] + texen2[1][0] + texen2[1][1] + texen2[1][2], 0.0, 1.0);
	float noTintAlpha = clamp(windowAlpha + frontAlpha + tailAlpha, 0.0, 1.0);

	vec3 fragHSV = rgb2hsv(col.rgb).xyz;
	fragHSV.x = TexturePainColor.x;
	fragHSV.y = clamp(fragHSV.y + TexturePainColor.y - 0.5, 0.0, 0.9999);
	fragHSV.z = clamp(fragHSV.z + TexturePainColor.z - 0.5, 0.0, 0.9999);
	fragHSV.xyz = mod(fragHSV.xyz, 1.0);
	col = mix(col, hsv2rgb(fragHSV), 1.0-tex.a);

	// vehicle_multiuv's reflection; reflectionsOn = 0 leaves vehicle_multiuv_noreflect
	float ref_en = texen1[1][2] + texen1[1][3] + texen1[2][0] + texen1[2][1] + texen1[2][2] + texen1[2][3];
	vec2 refTexCoord = SphereMap( normalize(normal), positionEye.xyz );
	vec3 texRefA = texture2D(TextureReflectionA, refTexCoord).xyz;
	vec3 texRefB = texture2D(TextureReflectionB, refTexCoord).xyz;
	vec3 texRef = mix(texRefB, texRefA, ReflectionParam.x);

	col = mix(col, texRef, reflectionsOn*ref_en*(0.1+ReflectionParam.y*0.5)); // 0.6 max 0.1 min
	float paint = clamp((1.0 - tex.a) * 255.0, 0.0, 1.0);
	float steel = 1.0 - clamp(abs(tex.a * 255.0 - 253.0), 0.0, 1.0);   // finish flags (above)
	float matte = 1.0 - clamp(abs(tex.a * 255.0 - 252.0), 0.0, 1.0);
	float soft = 1.0 - clamp(abs(tex.a * 255.0 - 251.0), 0.0, 1.0);
	float soft2 = 1.0 - clamp(abs(tex.a * 255.0 - 250.0), 0.0, 1.0);
	vec3 V = normalize(viewModel);
	float fresnel = pow(1.0 - max(dot(normal, V), 0.0), 5.0);
	col = mix(col, texRef/4.0, reflectionsOn*(1.0-ref_en)*(0.05 + ReflectionParam.z*0.3)
		* (1.0 + SHEEN_FRESNEL * paint * (1.0 - matte) * fresnel) * (1.0 + SHEEN_STEEL_REF * steel)); // 0.2 max (vanilla, before Fresnel)

	col = mix(col, texColorRust.xyz, texColorRust.a*TextureRustA);

	vec3 paintColor = TexturePainColor.xyz;

	float intensity = dommat4(texen1, MatBlood1Enables1) + dommat4(texen2, MatBlood1Enables2);
	float maskAlpha = step(0.5, dommat4(texen1, MatBlood2Enables1) + dommat4(texen2, MatBlood2Enables2));
	// Blood below damage on windows, ignore vehicle body.
	col = addBlood(texColorDamage2Overlay, texColorDamage1Overlay, intensity, maskAlpha * windowAlpha, lighting, TintColourNew, col);

	col = addPaintDamage(col, texColorDamage1Shell, paintColor, t2en*(1.0-noTintAlpha));
	col = mix(col, texColorDamage1Shell.xyz, texColorDamage1Shell.a*t2en*noTintAlpha);

	col = addPaintDamage(col, texColorDamage2Shell, paintColor, t3en*(1.0-noTintAlpha));
	col = mix(col, texColorDamage2Shell.xyz, texColorDamage2Shell.a*t3en*noTintAlpha);

	// Blood above damage on vehicle body, ignore windows.
	vec3 bloodless = col;
	col = addBlood(texColorDamage2Overlay, texColorDamage1Overlay, intensity, maskAlpha * (1.0 - windowAlpha), lighting, TintColourNew, col);
	float marked = clamp(length(col - bloodless) * 4.0, 0.0, 1.0);

	col = mix(col, vec3(0.2), t4en);

	col *= lighting * TintColourNew;

	// sheen: bare paint only (not lamps, removed parts, rust, damage shells, blood)
	paint *= (1.0 - noTintAlpha) * (1.0 - t4en) * (1.0 - texColorRust.a * TextureRustA) * (1.0 - marked)
		* (1.0 - texColorDamage1Shell.a * t2en) * (1.0 - texColorDamage2Shell.a * t3en);
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 toCam = normalize(V - up * dot(V, up));
	vec3 sun = normalize(SHEEN_SUN.x * cross(up, toCam) + SHEEN_SUN.y * up + SHEEN_SUN.z * toCam);
	float lobe = mix(mix(SHEEN_POW, SHEEN_STEEL_POW, steel), SHEEN_MATTE_POW, matte);
	float gain = mix(mix(mix(mix(1.0, SHEEN_STEEL_GAIN, steel), SHEEN_MATTE_GAIN, matte), SHEEN_SOFT_GAIN, soft),
		SHEEN_SOFT2_GAIN, soft2);
	vec3 sheen = AmbientColour * SHEEN_SKY * pow(max(dot(normal, normalize(sun + V)), 0.0), lobe)
		+ lampSheen(Light0Direction, Light0Colour, normal, V, lobe) + lampSheen(Light1Direction, Light1Colour, normal, V, lobe)
		+ lampSheen(Light2Direction, Light2Colour, normal, V, lobe) + lampSheen(Light3Direction, Light3Colour, normal, V, lobe)
		+ lampSheen(Light4Direction, Light4Colour, normal, V, lobe);
	col += sheen * gain * TintColourNew * paint * ReflectionParam.z / 0.3;

	// Do this after ambient lighting so active headlights and taillights aren't dimmed.
	col = mix(col, texColorLights.xyz, texColorLights.a*t1en);

	col = colorDebug(col, texen1, texen2, windowAlpha, frontAlpha, tailAlpha, noTintAlpha, texColorMask);

	gl_FragColor = vec4(col, TexturePainColor.a);
}
