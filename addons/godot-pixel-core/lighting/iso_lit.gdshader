shader_type canvas_item;

/* Isometric lit shader for pre-rendered passes (diffuse, normal, height, specular, emissive, occlusion).
 *
 * Normals arrive in the SHEET FRAME: world XY rotated by minus the camera yaw by the authoring
 * pipeline, Z untouched. Not screen/tangent space, so this shader writes [code]NORMAL[/code] directly
 * instead of [code]NORMAL_MAP[/code]: the stock path flips green and rebuilds
 * [code]z = sqrt(max(0, 1 - dot(xy, xy)))[/code], which both misreads this data and clamps away
 * legitimately back-facing normals (which rim lighting needs).
 *
 * Everything is computed in ONE space, called "light space" below:
 *     (screen-x on the ground, screen-y on the ground, world height), all in pixels.
 * A sheet normal enters it by a fixed rotation about the vertical axis, leaving Z alone. That angle is
 * TWICE the camera yaw, because the pipeline already rotated the art by minus the camera yaw.
 * Per-pixel height lets [code]LIGHT_VERTEX[/code] report each fragment's real ground position, so lights
 * orbit objects instead of sliding up and down them.
 *
 * Lights must be placed at the screen position of the point DIRECTLY BELOW them on the ground, with
 * [code]height[/code] set to their height above that ground in pixels. This redefines Godot's
 * [code]height[/code] from "out of the screen" to "world up".
 */

// --- per-material: whole pass sheets ----------------------------------------------------------
// Absent passes are bound to 1x1 fallbacks by IsoLitMaterialFactory, so there is no branching here.
// UV is atlas-space for both drawables -- a Sprite2D with an AtlasTexture reports the region's UVs
// within the atlas, exactly as a TileMapLayer does -- so every pass samples with plain UV and no
// cell/region bookkeeping is needed. (Measured on 4.6.1: region (32,0,32,32) of a 64x64 atlas reports
// centre UV (0.75, 0.25), not (0.5, 0.5).)
uniform sampler2D normal_tex : filter_nearest, repeat_disable;
uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform sampler2D specular_tex : filter_nearest, repeat_disable;
uniform sampler2D emissive_tex : filter_nearest, repeat_disable;
uniform sampler2D occlusion_tex : filter_nearest, repeat_disable;


// --- project-wide knobs (Project Settings > Shader Globals) ------------------------------------
global uniform vec4 iso_ambient_color;
global uniform float iso_ambient_energy;
global uniform vec2 iso_yaw_rot;            // (cos, sin) of the residual sheet->light rotation
global uniform float iso_cos_elevation;     // height -> screen-Y displacement
global uniform float iso_sin_elevation;     // ground depth -> screen-Y displacement
global uniform float iso_terminator_low;
global uniform float iso_terminator_high;
global uniform float iso_terminator_form;   // 0 = flat toon lit side, 1 = full N.L shaping above the terminator
global uniform float iso_rim_power;
global uniform float iso_rim_strength;
global uniform float iso_specular_shininess;
global uniform float iso_specular_strength;
global uniform float iso_height_falloff;        // 0 = off, 1 = full height-based dimming
global uniform float iso_height_falloff_scale;  // px of height at which that dimming reaches half
global uniform float iso_shadow_strength;
global uniform float iso_shadow_softness;
global uniform float iso_shadow_max_length;

// Published occupancy fields from IsoGroundShadow (R=bottom, G=top, A=coverage). Four slots.
uniform float shadow_caster_count = 0.0;
uniform sampler2D shadow_caster_tex_0 : filter_nearest, repeat_disable;
uniform sampler2D shadow_caster_tex_1 : filter_nearest, repeat_disable;
uniform sampler2D shadow_caster_tex_2 : filter_nearest, repeat_disable;
uniform sampler2D shadow_caster_tex_3 : filter_nearest, repeat_disable;
uniform vec2 shadow_caster_origin_0 = vec2(0.0);
uniform vec2 shadow_caster_origin_1 = vec2(0.0);
uniform vec2 shadow_caster_origin_2 = vec2(0.0);
uniform vec2 shadow_caster_origin_3 = vec2(0.0);
uniform vec2 shadow_caster_cell_0 = vec2(1.0);
uniform vec2 shadow_caster_cell_1 = vec2(1.0);
uniform vec2 shadow_caster_cell_2 = vec2(1.0);
uniform vec2 shadow_caster_cell_3 = vec2(1.0);
uniform vec4 shadow_caster_region_0 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 shadow_caster_region_1 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 shadow_caster_region_2 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 shadow_caster_region_3 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec2 shadow_caster_sheet_0 = vec2(1.0);
uniform vec2 shadow_caster_sheet_1 = vec2(1.0);
uniform vec2 shadow_caster_sheet_2 = vec2(1.0);
uniform vec2 shadow_caster_sheet_3 = vec2(1.0);
// The part of each cell that holds anything, as (left, top, right, bottom) from the caster's origin.
uniform vec4 shadow_caster_bounds_0 = vec4(0.0);
uniform vec4 shadow_caster_bounds_1 = vec4(0.0);
uniform vec4 shadow_caster_bounds_2 = vec4(0.0);
uniform vec4 shadow_caster_bounds_3 = vec4(0.0);
// Set by LitTileMapLayer.receive_shadows: ground (height 0) fragments take shadows here, per tile,
// instead of from the IsoGroundShadow overlay.
uniform bool shadow_receive_ground = false;
// Ground origin of this drawable; a caster parked here is this receiver and must not flatten it.
uniform vec2 shadow_self_origin = vec2(1.0e20, 1.0e20);

const int SHADOW_RAYS = 8;
const int SHADOW_MAX_STEPS = 16;
const float SHADOW_STEP_PX = 3.0;
const float GOLDEN_ANGLE = 2.39996323;
const float SHADOW_SELF_EPS = 2.0;

// Casters are published in world space, but LIGHT_VERTEX and LIGHT_POSITION (its height too) are in
// screen space, which a camera shifts and zooms. These bring a fragment back to world space.
varying vec2 world_pos;
varying flat float screen_per_world;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	screen_per_world = max(length(CANVAS_MATRIX[0].xy), 0.0001);
}

// Sheet frame -> light space. Pure rotation about Z, so Z passes through.
vec3 sheet_to_light_space(vec3 n) {
	float c = iso_yaw_rot.x;
	float s = iso_yaw_rot.y;
	return vec3(n.x * c - n.y * s, -n.x * s - n.y * c, n.z);
}

// Emissive is authored as the literal screen colour, so black means "not emissive".
float emissive_coverage(vec3 em) {
	return clamp(max(max(em.r, em.g), em.b), 0.0, 1.0);
}

// Toward the viewer, in light space. Constant because the camera is orthographic.
vec3 view_dir() {
	return vec3(0.0, iso_cos_elevation, iso_sin_elevation);
}

// The part [x, y] of the ray frag -> frag + to_light that lies over a box. Empty when x >= y.
vec2 ray_over_box(vec2 box_min, vec2 box_max, vec2 frag, vec2 to_light, float s_max) {
	vec2 dir = mix(to_light, vec2(0.0001), lessThan(abs(to_light), vec2(0.0001)));
	vec2 a = (box_min - frag) / dir;
	vec2 b = (box_max - frag) / dir;
	vec2 near = min(a, b);
	vec2 far = max(a, b);
	return vec2(max(max(near.x, near.y), 0.0), min(min(far.x, far.y), s_max));
}

// Share of the light, seen as a disc, that one caster hides from this fragment. Same slab test as the
// ground overlay: does [bottom, top] contain the ray's height at this ground point?
float caster_occlusion(sampler2D tex, vec2 origin, vec4 bounds, vec2 cell, vec4 region, vec2 sheet,
		vec2 frag_ground, vec2 to_light, float start_h, float light_h) {
	if (distance(origin, shadow_self_origin) < SHADOW_SELF_EPS) {
		return 0.0;
	}
	float s_max = min(1.0, iso_shadow_max_length / max(length(to_light), 0.001));
	// Most of the floor is nowhere near the shadow: one test here saves all the rays below.
	vec2 box_min = origin + bounds.xy;
	vec2 box_max = origin + bounds.zw;
	vec2 wide = ray_over_box(box_min - iso_shadow_softness, box_max + iso_shadow_softness,
		frag_ground, to_light, s_max);
	if (wide.x >= wide.y) {
		return 0.0;
	}
	vec2 cell_safe = max(cell, vec2(0.0001));
	vec2 sheet_safe = max(sheet, vec2(0.0001));
	float blocked = 0.0;
	for (int r = 0; r < SHADOW_RAYS; r++) {
		// Vogel disc, as in iso_shadow.gdshader.
		float radius = sqrt((float(r) + 0.5) / float(SHADOW_RAYS)) * iso_shadow_softness;
		float angle = float(r) * GOLDEN_ANGLE;
		vec2 ray = to_light + vec2(cos(angle), sin(angle)) * radius;
		// Walk only the stretch that is over the caster, so no step is spent on empty floor.
		vec2 span = ray_over_box(box_min, box_max, frag_ground, ray, s_max);
		if (span.x >= span.y) {
			continue;
		}
		int steps = clamp(int(ceil((span.y - span.x) * length(ray) / SHADOW_STEP_PX)), 1, SHADOW_MAX_STEPS);
		float ds = (span.y - span.x) / float(steps);
		for (int i = 0; i < steps; i++) {
			float s = span.x + ds * (float(i) + 0.5);
			vec2 cell_uv = (frag_ground + ray * s - origin) / cell_safe + 0.5;
			vec4 field = texture(tex, (region.xy + cell_uv * region.zw) / sheet_safe);
			float ray_h = mix(start_h, light_h, s);
			if (field.a >= 0.5 && ray_h >= field.r * 255.0 && ray_h <= field.g * 255.0) {
				blocked += 1.0;
				break;
			}
		}
	}
	return blocked / float(SHADOW_RAYS);
}

float shadow_occlusion(vec2 frag_ground, vec2 to_light, float start_h, float light_h) {
	float blocked = 0.0;
	if (shadow_caster_count > 0.5) {
		blocked = max(blocked, caster_occlusion(shadow_caster_tex_0, shadow_caster_origin_0,
			shadow_caster_bounds_0, shadow_caster_cell_0, shadow_caster_region_0, shadow_caster_sheet_0,
			frag_ground, to_light, start_h, light_h));
	}
	if (shadow_caster_count > 1.5) {
		blocked = max(blocked, caster_occlusion(shadow_caster_tex_1, shadow_caster_origin_1,
			shadow_caster_bounds_1, shadow_caster_cell_1, shadow_caster_region_1, shadow_caster_sheet_1,
			frag_ground, to_light, start_h, light_h));
	}
	if (shadow_caster_count > 2.5) {
		blocked = max(blocked, caster_occlusion(shadow_caster_tex_2, shadow_caster_origin_2,
			shadow_caster_bounds_2, shadow_caster_cell_2, shadow_caster_region_2, shadow_caster_sheet_2,
			frag_ground, to_light, start_h, light_h));
	}
	if (shadow_caster_count > 3.5) {
		blocked = max(blocked, caster_occlusion(shadow_caster_tex_3, shadow_caster_origin_3,
			shadow_caster_bounds_3, shadow_caster_cell_3, shadow_caster_region_3, shadow_caster_sheet_3,
			frag_ground, to_light, start_h, light_h));
	}
	return blocked;
}

void fragment() {
	vec4 albedo = texture(TEXTURE, UV);

	NORMAL = normalize(sheet_to_light_space(texture(normal_tex, UV).rgb * 2.0 - 1.0));

	// height.png R channel: 1 step = 1 pixel of height above the ground plane.
	float height_px = texture(height_tex, UV).r * 255.0;
	// Screen-Y grows downward, so shifting DOWN by the projected height lands on the ground point.
	LIGHT_VERTEX = vec3(VERTEX, 0.0) + vec3(0.0, iso_cos_elevation, 1.0) * height_px * screen_per_world;

	float ao = texture(occlusion_tex, UV).r;
	vec3 em = texture(emissive_tex, UV).rgb;
	float cov = emissive_coverage(em);

	// Ambient lives here rather than in a CanvasModulate so emissive can sit on top of it untouched.
	vec3 ambient = iso_ambient_color.rgb * iso_ambient_energy * ao;
	COLOR = vec4(mix(albedo.rgb * ambient, em, cov), albedo.a);
}

void light() {
	// Locals do not carry over from fragment(), so re-sample what we need.
	vec4 diffuse = texture(TEXTURE, UV);
	float cov = emissive_coverage(texture(emissive_tex, UV).rgb);

	vec3 V = view_dir();
	float inv_sin = 1.0 / max(iso_sin_elevation, 0.0001);

	// Ground depth is squashed by the projection; undo it so the vector is proportional to world space.
	vec3 d;
	float atten = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		// LIGHT_DIRECTION points TOWARD the light, same as the positional vector, so no sign flip.
		// Measured on 4.6.1: DirectionalLight2D at rotation 90° lights a screen-right-facing normal,
		// 270° lights screen-left. Its `height` becomes the sun's elevation.
		d = vec3(LIGHT_DIRECTION.xy * vec2(1.0, inv_sin), LIGHT_DIRECTION.z);
	} else {
		d = LIGHT_POSITION - LIGHT_VERTEX;
		d.y *= inv_sin;
		// Godot samples the light's falloff texture in SCREEN space, so the light's height never
		// enters it: raising a light straight up changes its brightness not at all. This optionally
		// re-dims by the height difference. Referenced against a scale rather than the ground
		// distance, so a light directly overhead stays bright instead of falling to zero.
		float k = max(iso_height_falloff_scale, 0.0001);
		float up = d.z / screen_per_world;
		atten = mix(1.0, (k * k) / (k * k + up * up), iso_height_falloff);
	}
	vec3 L = normalize(d);

	float ndl = dot(NORMAL, L);
	// Harsh terminator: a narrow band instead of a soft Lambert ramp. Below it, nothing is added and
	// the pixel falls through to pure ambient from fragment().
	float lit = smoothstep(iso_terminator_low, iso_terminator_high, ndl);
	// ...but a bare step flattens the lit side to one value, so all the form disappears. Keep the
	// N.L gradient *inside* the lit region: hard cut at the terminator, shape above it.
	float form = mix(1.0, clamp(ndl, 0.0, 1.0), iso_terminator_form);
	float lambert = lit * form;

	vec3 H = normalize(L + V);
	float spec = pow(max(dot(NORMAL, H), 0.0), max(iso_specular_shininess, 0.001));
	spec *= texture(specular_tex, UV).r * iso_specular_strength * lambert;

	// Rim needs no authored mask: with the light behind, the pixels facing it are exactly the ones
	// facing away from the camera, so fresnel and N.L peak together at the silhouette.
	float fresnel = pow(1.0 - clamp(dot(NORMAL, V), 0.0, 1.0), max(iso_rim_power, 0.001));
	float backlit = clamp(-dot(L, V), 0.0, 1.0);
	float rim = fresnel * backlit * clamp(ndl, 0.0, 1.0) * iso_rim_strength;

	// LIGHT_COLOR carries the light's colour and its texture falloff, but NOT its energy -- measured,
	// not assumed: sweeping energy 0.5 to 4.0 moved the result not at all until this was added.
	// Emissive pixels take no light at all, which keeps them at exactly their authored colour.
	vec3 contribution = LIGHT_COLOR.rgb * LIGHT_ENERGY * (1.0 - cov) * atten
		* (diffuse.rgb * lambert + vec3(spec + rim));

	// Receive: same occupancy slab as the ground overlay, but the ray starts at this fragment's height.
	// Height 0 stays on that overlay unless this layer asks for its own shadows.
	float receiver_h = LIGHT_VERTEX.z / screen_per_world;
	if ((receiver_h >= 0.5 || shadow_receive_ground) && shadow_caster_count > 0.5) {
		vec2 frag_ground = world_pos + vec2(0.0, receiver_h * iso_cos_elevation);
		vec2 to_shadow_light;
		float shadow_light_h;
		if (LIGHT_IS_DIRECTIONAL) {
			float inv_sin_dir = 1.0 / max(iso_sin_elevation, 0.0001);
			vec3 world_dir = normalize(vec3(LIGHT_DIRECTION.x, LIGHT_DIRECTION.y * inv_sin_dir, LIGHT_DIRECTION.z));
			vec2 ground_dir = world_dir.xy;
			float ground_len = max(length(ground_dir), 0.0001);
			float reach = iso_shadow_max_length;
			vec2 world_offset = normalize(ground_dir) * reach;
			to_shadow_light = vec2(world_offset.x, world_offset.y * iso_sin_elevation);
			shadow_light_h = reach * world_dir.z / ground_len;
		} else {
			to_shadow_light = (LIGHT_POSITION.xy - LIGHT_VERTEX.xy) / screen_per_world;
			shadow_light_h = LIGHT_POSITION.z / screen_per_world;
		}
		float occ = 0.0;
		if (shadow_light_h > 0.0) {
			occ = shadow_occlusion(frag_ground, to_shadow_light, receiver_h, shadow_light_h);
		}
		contribution *= 1.0 - occ * iso_shadow_strength;
	}

	LIGHT = vec4(contribution, diffuse.a);
}
