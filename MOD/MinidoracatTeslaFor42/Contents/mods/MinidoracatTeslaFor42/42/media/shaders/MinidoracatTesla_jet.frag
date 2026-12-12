#version 330

// MinidoracatTesla_jet: cold gas, u = 0 at the nozzle .. 1 at the open end. The vertex shader unpacks
// the group, nozzle and core/sheath bands written by scripts/blender/props/thruster_jets.py.
// The blend is the vehicle's SRC_ALPHA, ONE_MINUS_SRC_ALPHA (no additive mode on this path); near-clear fragments are
// dropped so they write no depth.
//
// Time: declaring and reading TextureRust makes this a vehicle shader (Shader.isVehicleShader, Shader.java:719-721);
// only that path of Model.DrawVehicle sets ReflectionParam (Model.java:534-590), whose x is SkyBox.getTextureShift()
// (SkyBox.java:273-277): 0..1 over each skybox redraw, about a second (UpdateLimit(1000), SkyBox.java:29). With the
// skybox off (perfSkybox 2) it is 1 - night: the noise stands still, the jets keep their frayed look. The same path
// binds the car's skin to unit 0, so nothing here samples a texture of its own.

varying vec4 jet;
varying vec4 flow;
varying float facing;

uniform sampler2D TextureRust;
uniform vec4 TexturePainColor; // w: the vehicle's alpha (Model.java:585)

float hash(vec2 p)
{
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// value noise, periodic in both axes so the scroll wraps without a jump when x goes back from 1 to 0
float noise(vec2 p, vec2 period)
{
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(mod(i, period));
	float b = hash(mod(i + vec2(1.0, 0.0), period));
	float c = hash(mod(i + vec2(0.0, 1.0), period));
	float d = hash(mod(i + vec2(1.0, 1.0), period));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void main()
{
	float u = clamp(flow.x, 0.0, 1.0);
	float v = flow.y, t = flow.z, sheath = jet.z;
	// Scroll by whole periods so both the nozzle phase and the seam survive the sky clock wrapping.
	float n = 0.65 * noise(vec2(u * 3.0 - t * 6.0, v * 3.0), vec2(6.0, 3.0))
	        + 0.35 * noise(vec2(u * 6.0 - t * 12.0, v * 6.0), vec2(12.0, 6.0));
	float a;
	vec3 tint = mix(vec3(0.74, 0.91, 1.0), vec3(0.94, 0.98, 1.0), smoothstep(0.0, 0.5, u));
	if (jet.x > 0.5) {
		float nMid = noise(vec2(u * 10.0 - t * 20.0, v * 8.0), vec2(20.0, 8.0));
		float core = smoothstep(0.015, 0.15, u) * (1.0 - smoothstep(0.38, 0.98, u));
		float plume = smoothstep(0.08, 0.36, u) * (1.0 - smoothstep(0.60, 1.0, u));
		float breakup = smoothstep(0.42, 0.95, u);
		float holes = smoothstep(0.26, 0.66, 0.60 * n + 0.40 * nMid);
		float body = mix(core, plume, sheath) * mix(1.0, 0.20 + 0.80 * holes, breakup);
		float edge = smoothstep(0.02, 0.72, facing + (nMid - 0.5) * mix(0.18, 0.80, breakup));
		a = body * edge * mix(0.78, 0.40, sheath) * mix(0.72 + 0.28 * n, 0.30 + 0.70 * n, sheath);
		tint = mix(tint, vec3(0.85, 0.91, 0.95), breakup);
	} else {
		float bend = (n - 0.5) * (0.6 + 0.6 * u);
		float start = jet.y * sheath;
		float body = smoothstep(0.12 * start, 0.20 + 0.10 * start, u) * pow(1.0 - u, mix(1.1, 0.8, sheath));
		float puff = mix(0.55, 0.25, sheath) + mix(0.45, 0.75, sheath) * n; // billows: denser and thinner patches
		a = body * puff * smoothstep(0.0, 0.6, facing * clamp(1.0 + 1.6 * bend, 0.0, 2.5)) * mix(0.95, 0.6, sheath);
		if (jet.y < 0.5) {
			float endAt = mix(0.68, 1.0, jet.w);
			a *= mix(0.62, 1.0, jet.w) * (1.0 - smoothstep(endAt - 0.22, endAt, u));
		}
	}
	a *= TexturePainColor.w;
	a *= step(-1.0, texture2D(TextureRust, vec2(0.5)).a); // always 1: keeps TextureRust live (see the top)
	if (a < 0.03)
		discard;
	vec3 rgb = tint * (0.84 + 0.16 * n) * flow.w;
	gl_FragColor = vec4(rgb, a);
}
