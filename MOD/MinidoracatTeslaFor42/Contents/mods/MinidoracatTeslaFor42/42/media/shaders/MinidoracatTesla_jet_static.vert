#version 330

// MinidoracatTesla_jet (TeslaThruster's Lift / Side / Rear cones, scripts/blender/props/thruster_jets.py): a vehicle
// shader (the fragment reads TextureRust), so Model.DrawVehicle's vehicle path sets the uniforms; static, so transform
// is the identity (Model.java:586-587). facing = how squarely the cone's side faces the camera (1) or grazes (0).

varying vec4 jet; // lift, rear, sheath, side power cycle
varying vec4 flow; // along, around, shifted sky clock, rear core brightness
varying float facing;
uniform vec3 ReflectionParam;

layout (location = 0) in vec4 vertex;
layout (location = 1) in vec4 normal;
layout (location = 2) in vec2 uv;

uniform mat4 ModelViewProjection;
uniform mat4 transform;
uniform float targetDepth = 0.5;

void main()
{
	// ImportedStaticMesh.java:59 stores 1 - v. Each tube stays in its own unit band, including the UV seam.
	float v = 1.0 - uv.t;
	float id = floor((v + 0.25) / 16.0);
	float band = v - 16.0 * id;
	float rear = step(7.5, band);
	float lift = step(3.5, band) - rear;
	float localV = band - 8.0 * rear - 4.0 * lift;
	float sheath = step(1.5, localV);
	float t = clamp(ReflectionParam.x, 0.0, 1.0);
	float phase = fract(id * 0.237 + rear * 0.113);
	jet = vec4(lift, rear, sheath, 1.0);
	flow = vec4(uv.s, localV - 2.0 * sheath + phase, t + phase, 1.0);
	if (lift + rear < 0.5)
		jet.w = 0.5 + 0.5 * sin(6.2831853 * (t + 0.5 * id + 0.12));
	if (rear > 0.5 && sheath < 0.5)
		flow.w += 0.05 * (1.0 - smoothstep(0.35, 0.90, uv.s)) * cos(6.2831853 * (2.6 * uv.s + 0.09 * id));
	mat4 m = ModelViewProjection;   // the camera's direction in model space, as MinidoracatTesla_vehicle_static.vert
	vec3 view = normalize(cross(vec3(m[0][0], m[1][0], m[2][0]), vec3(m[0][1], m[1][1], m[2][1])));
	facing = abs(dot(normalize((transform * vec4(normal.xyz, 0)).xyz), view));

	vec4 o = m * transform * vec4(vertex.xyz, 1);
	float clip = (o.z + 1.0) / 2.0 + targetDepth - 0.5;
	o.z = clip * 2.0 - 1.0;
	gl_Position = o;
}
