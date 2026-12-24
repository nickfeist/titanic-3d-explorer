shader_type spatial;
render_mode cull_back;

// One material for a whole person. Indoors the diffuse lamplight is baked into the rooms,
// so people take theirs from a small grid measured from the same bake
// (tools/blender/people/build_light_grids.py). Parameter names shared with
// room_surface.gdshaderinc are driven by RoomLighting. Out on deck every light is live.
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic;  // a: .25 dyed cloth, .4 other cloth and hair, 1 skin
uniform sampler2D relief : hint_default_white, filter_linear_mipmap_anisotropic; // rg normal, b contact, a roughness
uniform vec3 tint = vec3(1.);

uniform bool baked = false;
uniform sampler3D grid_day : filter_linear, repeat_disable;   // r: root of the mean, gba: direction
uniform sampler3D grid_lamp : filter_linear, repeat_disable;
uniform mat4 room_from_world = mat4(1.);
uniform vec3 grid_low = vec3(0.);
uniform vec3 grid_size = vec3(1.);
uniform float grid_scale = 1.;
uniform float night_mix = 0.;
uniform vec3 day_light = vec3(.93, .97, 1.);
uniform vec3 lamp_light = vec3(1., .74, .47);
uniform float day_gain = 1.2;
uniform float lamp_gain = 1.75;
uniform float day_lamp_share = .42;
// Heads stand in the open, nearer to the lamps than the floor and chairs that the grid was
// measured from, so people get a little more light than those surfaces did.
uniform float room_gain = 1.3;
// White paint and pale planks send lamplight back into the shaded side of people on deck.
uniform float deck_bounce = .34;

// --- Seen from close by. Made by tools/blender/people/build_close.py ---
uniform sampler2D close_map : hint_default_black, filter_linear, repeat_disable; // r kind, g scale, b hairline, a thin flesh
uniform sampler2D fine_skin : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D fine_cloth : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float fine = 0.;       // 1 for fine work within NEAR metres, 0 at LOW
uniform float wind = 0.;       // Of skirts on deck, in metres at the hem
uniform vec3 eye_at = vec3(.03, 1.64, -.12);   // The one on +X. The other mirrors it
uniform float eye_radius = .0165;
uniform vec3 lid_upper = vec3(.19, 0., -.3);   // Curves across the opening
uniform vec3 lid_lower = vec3(-.33, 0., .3);
uniform float lid_lift = 0.;    // Radians that heavy upper lids are raised
uniform vec3 mouth_at = vec3(0., 1.58, -.16);
uniform float mouth_wide = .026;
uniform vec3 nose_at = vec3(0., 1.613, -.17);
uniform vec3 hair_pole = vec3(0., 0., 1.);
uniform vec3 iris_color : source_color = vec3(.33, .4, .4);
uniform vec3 lid_color : source_color = vec3(.8, .65, .55);
uniform vec3 hair_color : source_color = vec3(.2, .13, .08);

// Rows of the matrix from the posed model back to the head at rest. Zero when far away.
instance uniform vec4 head_x = vec4(0.);
instance uniform vec4 head_y = vec4(0.);
instance uniform vec4 head_z = vec4(0.);
instance uniform vec4 face = vec4(0.);   // Eyes right and up in radians, lids shut, mouth open
instance uniform vec4 looks = vec4(0.);  // Own shade of dyed cloth, hair and skin; width of jaw

const float NEAR = 6.;
const int SKIN = 1, EYES = 2, HAIR = 3, WOOL = 4, LINEN = 5, SILK = 6, FELT = 7, STRAW = 8, LEATHER = 9;

varying vec3 place;
varying vec3 rest;           // Place on the head at rest
varying flat float has_head;
varying vec4 stuff;          // For light(): skin, hair, thin flesh, eye
varying vec3 strand;

void vertex() {
	has_head = dot(head_x.xyz, head_x.xyz) > .5 ? 1. : 0.;
	rest = vec3(0.);
	if (has_head > .5) {
		vec4 v = vec4(VERTEX, 1.);
		rest = vec3(dot(head_x, v), dot(head_y, v), dot(head_z, v));
		vec3 d = rest - mouth_at;
		vec3 push = vec3(0.);
		float front = smoothstep(.075, .03, d.z);
		// The lower lip and chin drop, fading out under the chin
		push.y -= .0052 * face.w * smoothstep(0., -.010, d.y) * smoothstep(-.085, -.045, d.y) * front * smoothstep(.075, .03, abs(d.x));
		// The lips meet: a hair's breadth between them would show the deck behind.
		push.y -= sign(d.y) * .0009 * exp(-d.y * d.y / .000009) * front * smoothstep(mouth_wide * 1.05, mouth_wide * .8, abs(d.x)) * (1. - face.w);
		// Nor do the halves of a moustache part
		push.x -= sign(d.x) * .0013 * exp(-d.x * d.x / .000009) * front * smoothstep(.001, .004, d.y) * smoothstep(.022, .016, d.y);
		push.x += rest.x * looks.w * smoothstep(.045, .0, d.y) * smoothstep(-.075, -.035, d.y);
		if (lid_lift > 0.) {
			vec3 q = vec3(rest.x < 0. ? -rest.x : rest.x, rest.yz) - eye_at;
			float far = length(q);
			if (far > eye_radius * 1.004 && far < eye_radius + .012 && q.z < 0.) {
				float across = atan(q.x, -q.z);
				float above = asin(clamp(q.y / far, -1., 1.)) - (lid_upper.x + across * (lid_upper.y + across * lid_upper.z));
				float turn = lid_lift * max(1. - across * across / .5, 0.) * smoothstep(-.22, -.05, above) * smoothstep(1., .25, above)
						* smoothstep(eye_radius + .012, eye_radius + .004, far) * (1. - .8 * face.z);
				push.y += -q.z * turn;
				push.z += q.y * turn;
			}
		}
		VERTEX += head_x.xyz * push.x + head_y.xyz * push.y + head_z.xyz * push.z;
	}
	if (wind > 0. && VERTEX.y < .45) {
		int kind = int(texelFetch(close_map, ivec2(UV * vec2(textureSize(close_map, 0))), 0).r * 255. / 16. + .5);
		if (kind == WOOL || kind == LINEN) {
			vec3 aft = transpose(mat3(MODEL_MATRIX)) * vec3(0., 0., 1.);
			vec3 home = MODEL_MATRIX[3].xyz;
			float t = TIME * 2.1 + home.x * 1.7 + home.z * .9;
			float gust = .55 + .45 * sin(t * .31) * sin(t * .17 + 1.);
			float wave = .6 + .4 * sin(t * 1.9 + VERTEX.x * 9. + VERTEX.y * 7.) + .18 * sin(t * 4.3 + VERTEX.z * 21.);
			float low = smoothstep(.45, .04, VERTEX.y);
			VERTEX += aft * wind * low * low * gust * wave;
		}
	}
	place = ((room_from_world * (MODEL_MATRIX * vec4(VERTEX, 1.))).xyz - grid_low) / grid_size;
}

float gathered(sampler3D grid, vec3 at, vec3 n) {
	vec4 v = texture(grid, at.xzy);  // Layers of the picture are heights
	vec3 way = v.gba * 2. - 1.;
	return max(v.r * v.r * grid_scale * (1. + dot(way, n)), 0.);
}

float blob(vec3 p, vec3 at, float wide) {
	vec3 d = (p - at) / wide;
	return exp(-dot(d, d));
}

// Streaks along the hair, which runs from the pole outwards.
float streaks(vec3 p, float count) {
	vec3 q = p - vec3(0., eye_at.y + .03, eye_at.z + .10);
	vec3 side = normalize(cross(hair_pole, vec3(1., 0., 0.)));
	vec3 other = cross(side, hair_pole);
	float turn = atan(dot(q, side), dot(q, other));
	return texture(fine_skin, vec2(turn * count, acos(clamp(dot(normalize(q), hair_pole), -1., 1.)) * .35)).b;
}

void fragment() {
	vec4 c = texture(color, UV);
	vec4 r = texture(relief, UV);
	float skin = smoothstep(.45, .85, c.a);
	vec3 paint = c.rgb * mix(tint * (1. + looks.x * vec3(1.35, 1., .55)), vec3(1.), smoothstep(.29, .37, c.a)); // Dyes the main cloth only
	// Living skin returns less light than it was painted with, red least so.
	paint *= mix(vec3(1.), vec3(.85, .80, .77) * (1. + looks.z * vec3(.7, 1., 1.15)), skin);
	vec2 slope = r.rg * 2. - 1.;
	float rough = r.a;
	float contact = r.b;
	float gloss = mix(.35, .42, skin);
	float away = -VERTEX.z;
	float near = fine * smoothstep(NEAR, NEAR * .7, away) * has_head;
	bool facing_set = false;
	vec3 facing_eye = vec3(0.);
	stuff = vec4(skin, 0., 0., 0.);
	strand = vec3(0.);
	int kind = 0;
	vec4 m = vec4(0.);
	if (near > 0. || looks.y != 0.) {
		m = texture(close_map, UV);
		kind = int(texelFetch(close_map, ivec2(UV * vec2(textureSize(close_map, 0))), 0).r * 255. / 16. + .5);
		if (kind == HAIR) {
			paint *= 1. + looks.y * vec3(1., .85, .7);
		} else if (kind == SILK || kind == LINEN) {
			paint = mix(paint, mix(paint.bgr, vec3(dot(paint, vec3(.3, .5, .2))), .45), clamp(-looks.x * 2.6, 0., .9)); // Another scarf or tie; white stays white
		} else if (kind == WOOL && c.a > .33) {
			paint *= 1. - looks.x * 1.1;
		}
	}
	if (near > 0.) {
		mat3 to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * mat3(head_x.xyz, head_y.xyz, head_z.xyz); // Rows taken as columns turn the other way
		vec2 metres = UV * m.g * 4.;
		float nv = clamp(dot(NORMAL, VIEW), 0., 1.);
		if (kind == SKIN) {
			stuff.z = m.a * near;
			vec4 pore = texture(fine_skin, metres / .034);
			vec3 p = vec3(abs(rest.x), rest.yz);
			float oily = blob(p, nose_at, .020) + .7 * blob(p, vec3(0., eye_at.y + .045, nose_at.z + .02), .030);
			float cheek = blob(p, vec3(eye_at.x + .012, eye_at.y - .038, eye_at.z + .012), .022);
			slope += (pore.rg * 2. - 1.) * near * (.20 + .22 * clamp(oily + cheek, 0., 1.));
			paint *= 1. + near * .20 * (pore.b - .62);
			rough = clamp(rough + near * (.10 * (.6 - pore.b) - .13 * oily), .26, 1.);
			// Blood near the surface: cheeks, nose, ears and knuckles, more so in cold air.
			float blood = clamp(.8 * cheek + .75 * blob(p, nose_at, .015) + .55 * m.a, 0., 1.) * (baked ? .28 : .40);
			blood *= .7 + .6 * texture(fine_skin, metres / .21).b;
			paint = mix(paint, paint * vec3(1.0, .74, .70), blood * near);
			// Shade that light has crossed skin to reach is warm, and creases keep their depth.
			paint *= mix(vec3(1.), mix(vec3(.70, .56, .52), vec3(1.), smoothstep(.25, .95, contact)), near * .8);
			// Parted lips
			vec3 d = rest - mouth_at;
			float gap = smoothstep(.0021, .0009, abs(d.y + .0011)) * smoothstep(mouth_wide * .80, mouth_wide * .45, abs(d.x)) * step(d.z, .03);
			float seam = smoothstep(.0022, .0007, abs(d.y)) * smoothstep(mouth_wide, mouth_wide * .8, abs(d.x)) * step(d.z, .03) * near;
			paint *= 1. - .55 * seam;
			rough = mix(rough, 1., seam);
			gloss *= 1. - seam;
			contact *= 1. - .7 * seam;
			paint = mix(paint, vec3(.030, .008, .007), gap * smoothstep(0., .35, face.w) * near);
			// Fine hairs cross the edge of the hair.
			if (m.b > .02) {
				float hairs = streaks(rest, 9.) * .6 + streaks(rest, 3.7) * .4;
				float edge = m.b * 1.25 - .12;
				float wisp = smoothstep(-.30, .30, edge - hairs * .85);
				paint = mix(paint, hair_color * (1. + looks.y) * (.45 + 1.3 * hairs), wisp * near * .92);
				rough = mix(rough, .75, wisp * near);
				gloss *= 1. - .6 * wisp * near;
				stuff.x *= 1. - wisp * near * .9;
			}
		} else if (kind == EYES) {
			// Everything here is worked out from the shape of the eye, in metres and radians.
			float side = rest.x < 0. ? -1. : 1.;
			vec3 q = rest - vec3(eye_at.x * side, eye_at.yz);
			vec3 out_way = normalize(q);
			float across = atan(out_way.x * side, -out_way.z);
			float up = asin(clamp(out_way.y, -1., 1.));
			float top = lid_upper.x + across * (lid_upper.y + across * lid_upper.z);
			top += lid_lift * max(1. - across * across / .5, 0.);
			float low = lid_lower.x + across * (lid_lower.y + across * lid_lower.z);
			float line = mix(top - .035 + min(face.y, 0.) * .55, low + .02, face.z);
			// At rest they look through the middle of the opening, a little nearer to the upper lid.
			float level = mix(lid_upper.x + lid_lift, lid_lower.x, .42);
			vec3 gaze = normalize(vec3(sin(face.x) - side * .012, tan(face.y + level), -cos(face.x)));
			// The iris lies behind the clear front of the eye, so it shifts as you move round it.
			vec3 look_in = normalize(transpose(to_view) * VIEW);
			vec3 flat_at = q - dot(q, gaze) * gaze;
			vec3 bend = look_in - dot(look_in, gaze) * gaze;
			vec3 iris_at = flat_at - bend * .0016 / max(dot(look_in, gaze), .35);
			bool front = dot(q, gaze) > 0.;
			float ir = length(iris_at);
			float px = max(fwidth(ir), .00012);
			float turn = atan(iris_at.y, iris_at.x);
			float fibre = texture(fine_skin, vec2(turn * .95, ir * 14.)).b;
			vec3 white = vec3(.56, .49, .44);
			white = mix(white, vec3(.46, .20, .16), smoothstep(.45, .85, abs(across)) * .55);
			vec3 iris = iris_color * mix(.55, 1.65, fibre);
			iris = mix(iris, iris * 1.5 + vec3(.02, .012, .0), smoothstep(.0044, .0026, ir) * .6);
			iris *= mix(1., .22, smoothstep(.0046, .0060, ir));
			float wide = mix(.0019, .0026, night_mix);
			iris = mix(iris, vec3(.004), smoothstep(wide + px, wide - px, ir));
			vec3 ball = mix(white, iris, front ? smoothstep(.0060 + px, .0060 - px * 1.5, ir) : 0.);
			// Shade under the lid and its lashes, and a wet edge below.
			float under = (line - up) * eye_radius;
			float over = (up - low) * eye_radius;
			ball *= mix(.22, 1., smoothstep(-.0002, .0034, under)) * mix(.62, 1., smoothstep(0., .0014, over));
			ball = mix(ball, vec3(.40, .17, .14), smoothstep(.0008, .0002, over) * .7);
			float lid = smoothstep(px, -px, under);
			vec3 shut = lid_color * vec3(.70, .52, .45);
			shut = mix(shut, vec3(.018, .010, .008), smoothstep(-.0016, -.0004, under) * .92);
			paint = mix(paint, mix(ball, shut, lid), near);
			float clear = front ? smoothstep(.0066, .0056, length(flat_at)) : 0.;
			vec3 bulge = normalize(out_way + flat_at / .0060 * .22 * clear);
			facing_eye = normalize(to_view * mix(bulge, out_way, lid));
			facing_set = true;
			rough = mix(rough, mix(mix(.17, .06, clear), .5, lid), near);
			gloss = mix(gloss, mix(.55, .4, lid), near);
			contact = mix(contact, mix(.45, 1., smoothstep(0., .004, under)), near);
			stuff = vec4(mix(.35, 1., lid), 0., 0., (1. - lid) * near);
		} else if (kind == HAIR) {
			float s = streaks(rest, 5.);
			vec3 n0 = transpose(to_view) * NORMAL;
			strand = normalize(to_view * (hair_pole - dot(hair_pole, n0) * n0) + NORMAL * (s - .55) * .35);
			float scalp = near * smoothstep(.035, .055, length(rest - mouth_at)); // Not the moustache
			paint *= mix(1., .62 + .75 * s, scalp * .75);
			float hem = smoothstep(.72, 1., m.b) * smoothstep(.62, .40, s);
			paint = mix(paint, lid_color * vec3(.62, .48, .42), hem * near * .55);
			rough = mix(rough, .62, near);
			float parted = near * (1. - scalp / max(near, .001)) * smoothstep(.0045, .002, abs(rest.x));
			paint = mix(paint, max(paint, hair_color * 1.5), parted);
			contact = mix(contact, 1., parted);
			stuff.y = scalp;
			gloss = .3;
		} else if (kind >= WOOL) {
			bool woven = kind <= SILK;
			vec4 weave = woven ? texture(fine_cloth, metres / (kind == WOOL ? .044 : (kind == SILK ? .020 : .030))) : texture(fine_skin, metres / .024);
			float deep = kind == WOOL ? .34 : (kind == LINEN ? .22 : (kind == SILK ? .08 : (kind == FELT ? .22 : .05)));
			slope += (weave.rg * 2. - 1.) * deep * near;
			paint *= 1. + (weave.b - .5) * near * (kind == WOOL ? .34 : (kind == LINEN ? .13 : (kind == FELT ? .22 : .06)));
			// Fibres that stand up catch the light at the edges of wool and felt.
			float fuzz = kind == WOOL ? .75 : (kind == FELT ? .95 : (kind == LINEN ? .18 : 0.));
			float rim = 1. - nv;
			paint += (paint * 1.1 + .012) * fuzz * rim * rim * rim * near;
			if (kind == SILK) {
				rough = mix(rough, .56, near);
				gloss = .36;
			} else if (kind == STRAW) {
				rough = mix(rough, .44, near);
				gloss = .45;
			} else if (kind == LEATHER) {
				gloss = .5;
			} else {
				rough = mix(rough, .94, near);
				gloss = .22;
			}
		}
	}
	ALBEDO = max(paint, vec3(0.));
	vec3 n;
	if (facing_set) {
		NORMAL = facing_eye;
		n = facing_eye;
	} else {
		slope *= min(1., .97 / max(length(slope), .001));
		NORMAL_MAP = vec3(.5 + .5 * slope, .5 + .5 * sqrt(max(1. - dot(slope, slope), 0.)));
		NORMAL_MAP_DEPTH = 1.;
		n = NORMAL;
	}
	ROUGHNESS = rough;
	SPECULAR = gloss;
	AO = pow(contact, mix(.75, .4, skin)); // Hats would hide faces in a dim room
	AO_LIGHT_AFFECT = .25;
	n = normalize((INV_VIEW_MATRIX * vec4(n, 0.)).xyz);
	if (baked) {
		vec3 local = normalize(mat3(room_from_world) * n);
		float d = gathered(grid_day, place, local);
		float l = gathered(grid_lamp, place, local);
		IRRADIANCE = vec4((day_light * d * day_gain * (1. - night_mix)
				+ lamp_light * l * lamp_gain * mix(day_lamp_share, 1., night_mix)) * room_gain, 1.);
	} else {
		IRRADIANCE = vec4(0.);
	}
}

float glint(float nh, float a) {
	float d = nh * nh * (a * a - 1.) + 1.;
	return a * a / (PI * d * d) * .25;
}

void light() {
	float skin = stuff.x;
	float raw = dot(NORMAL, LIGHT);
	float facing = max(raw, 0.);
	vec3 h = normalize(VIEW + LIGHT);
	float a = max(ROUGHNESS * ROUGHNESS, mix(.012, .04, stuff.w));
	float nh = max(dot(NORMAL, h), 0.);
	float lobe = glint(nh, a) / max(mix(1., dot(VIEW, h), .7), .1);
	if (stuff.y > 0.) {
		// Light runs across the strands in two soft bands, the lower one in the hair's own colour.
		float first = dot(normalize(strand + NORMAL * .10), h);
		float second = dot(normalize(strand - NORMAL * .16), h);
		float open = smoothstep(-.2, .5, raw);
		vec3 bands = vec3(.022) * pow(max(1. - first * first, 0.), 70.) + ALBEDO * .24 * pow(max(1. - second * second, 0.), 16.);
		SPECULAR_LIGHT += bands * open * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT * stuff.y;
		lobe *= 1. - stuff.y;
	}
	SPECULAR_LIGHT += .04 * lobe * facing * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
	// Room lamps are already in the grid. Only sunlight is added there.
	if (!baked || LIGHT_IS_DIRECTIONAL) {
		// Light bleeds a little past the shadow line in skin, red furthest.
		vec3 wrap = vec3(.25, .12, .08) * skin;
		vec3 soft = clamp((raw + wrap) / ((1. + wrap) * (1. + wrap)), 0., 1.);
		if (!LIGHT_IS_DIRECTIONAL) {
			soft += deck_bounce * (.75 - .25 * raw);
		}
		// The edge of a cast shadow glows red on skin for the same reason.
		vec3 lit = mix(vec3(ATTENUATION), pow(vec3(ATTENUATION), vec3(.72, 1., 1.08)), skin);
		// Ears, fingers and nostrils let light through from behind.
		vec3 through = vec3(.62, .13, .06) * stuff.z * clamp(-raw * .8 + .25, 0., 1.);
		DIFFUSE_LIGHT += (soft * lit + through * ATTENUATION) * LIGHT_COLOR / PI;
	}
}
