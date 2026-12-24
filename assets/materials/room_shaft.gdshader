shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

// Daylight in the air of a room, below one window. The mesh is a unit box, and its transform
// lays it from the opening (z = 0) along the sunlight (z = 1). Each pixel adds up how much lit
// air the line of sight crosses down to the floor. scripts/world/room_air/room_air.gd places it.
//
// Reading the depth picture to stop at furniture cost 0.65 ms, and in air this thin nobody
// sees the difference. So the near side of the box is drawn, which things before it hide. For
// an eye inside, the box is drawn small round the eye instead, and turned inside out.

uniform float floor_y = 0.0;
uniform float day = 1.0;
uniform float clock = 0.0;
uniform vec3 sun_way = vec3(-0.61, -0.41, 0.68); // the way the light travels

varying flat vec3 eye;
varying flat vec4 look; // colour times strength, and 1 for a round opening
varying flat vec3 world_eye;
varying vec3 world_at;
varying vec3 at;

const int STEPS = 3;

void vertex() {
	mat4 to_box = inverse(MODEL_MATRIX);
	world_eye = CAMERA_POSITION_WORLD;
	eye = (to_box * vec4(world_eye, 1.0)).xyz + 0.5;
	look = COLOR;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	// Within 0.3 m the near plane could cut the side open.
	bool inside = all(lessThan(abs(eye - 0.5), vec3(0.5) + 0.3 / size));
	world_at = inside ? world_eye + VERTEX * vec3(-1.0, 1.0, 1.0) : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = (to_box * vec4(world_at, 1.0)).xyz + 0.5;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world_at, 1.0)).xyz;
	// A reflection probe has a square picture.
	if (VIEWPORT_SIZE.x == VIEWPORT_SIZE.y || day <= 0.0) {
		VERTEX = vec3(0.0);
	}
}

// A line of sight that misses the box asks for points beyond its end, where the power of a
// negative number would paint the picture black.
float lit(vec3 p) {
	// The edge softens on the way, as the sun is a disc and the air is not still.
	float soft = mix(0.10, 0.34, p.z);
	vec2 q = abs(p.xy - 0.5) * 2.0;
	float square = (1.0 - smoothstep(1.0 - soft * 2.0, 1.0, q.x)) * (1.0 - smoothstep(1.0 - soft * 2.0, 1.0, q.y));
	float disc = 1.0 - smoothstep(1.0 - soft * 2.4, 1.0, length(q));
	float drift = 0.86 + 0.14 * sin(p.x * 5.0 + clock * 0.11) * sin(p.y * 4.0 - p.z * 7.0 + clock * 0.17);
	return (look.a > 0.5 ? disc : square) * smoothstep(0.0, 0.05, p.z) * pow(max(1.0 - p.z, 0.0), 1.3) * drift;
}

void fragment() {
	vec3 line = world_at - world_eye;
	vec3 way = at - eye;
	way += vec3(lessThan(abs(way), vec3(1e-5))) * 1e-5;
	vec3 a = (vec3(0.0) - eye) / way;
	vec3 b = (vec3(1.0) - eye) / way;
	vec3 first = min(a, b);
	vec3 last = max(a, b);
	float start = max(max(first.x, first.y), max(first.z, 0.0));
	float stop = min(last.x, min(last.y, last.z));
	if (line.y < -1e-4) {
		stop = min(stop, (floor_y - world_eye.y) / line.y);
	}
	float span = stop - start;
	span = max(span, 0.0);
	float sum = 0.0;
	for (int i = 0; i < STEPS; i++) {
		sum += lit(eye + way * (start + span * (float(i) + 0.5) / float(STEPS)));
	}
	float far = length(line);
	// Dust throws light on, so it shows more towards the window than away from it.
	float ahead = dot(line / far, -sun_way);
	float phase = 0.55 + 0.45 * ahead + 0.7 * pow(max(ahead, 0.0), 6.0);
	ALBEDO = look.rgb * day * phase * (1.0 - exp(-sum / float(STEPS) * span * far * 0.55));
}
