shader_type spatial;

// Planar room coordinates, shared with tools/blender/bake_room.py.
uniform sampler2D diffuse : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D transfer : filter_linear, repeat_disable;
uniform float night_mix;
uniform bool linoleum;
varying vec3 pos;
varying vec3 axis;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = abs(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 tile;
	vec2 p;
	vec2 span;
	if (axis.y > 0.7) {
		tile = vec2(step(1.0,pos.y), 0.);
		p = pos.xz;
		span = vec2(5.4,4.6);
	} else if (axis.z > 0.7) {
		tile = pos.z < 0. ? vec2(2.,0.) : vec2(0.,1.);
		p = pos.xy - vec2(0.,1.425);
		span = vec2(5.4,2.85);
	} else {
		tile = vec2(1.+step(0.,pos.x),1.);
		p = pos.zy - vec2(0.,1.425);
		span = vec2(4.6,2.85);
	}
	vec2 uv = p * (linoleum ? .65 : .70);
	vec2 local = clamp(p/span+.5, vec2(.0032), vec2(.9968));
	vec3 light = texture(transfer,(tile+local)/vec2(3.,2.)).rgb;
	ALBEDO = texture(diffuse,uv).rgb * vec3(1.,.973,.922);
	NORMAL_MAP = texture(relief,uv).rgb;
	NORMAL_MAP_DEPTH = linoleum ? .31 : .28;
	ROUGHNESS = linoleum ? .49 : .71;
	AO = .22 + .78*light.r;
	AO_LIGHT_AFFECT = .36;
	vec3 sky = vec3(.69,.82,1.) * light.g * (1.-night_mix);
	vec3 lamps = vec3(1.,.63,.32) * light.b * mix(.47,.92,night_mix);
	EMISSION = ALBEDO * AO * (sky+lamps);
}
