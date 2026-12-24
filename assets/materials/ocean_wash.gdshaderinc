// Foam that the ship makes. Part 05 replaces it.
float ship_foam(sampler2D bubbles_map, vec2 p, vec2 flow, float drift) {
	// Taper the wash to the stem and stern. Break the side waves into
	// irregular patches, with stronger turbulence behind the propellers.
	float aft = p.y + 134.5;
	float x = abs(p.x);
	float dist = x - ocean_hull_beam(p.y) + 2.0 * flow.x;
	float shoulder = exp(-abs(dist - 0.6) * 0.46);
	float breaker = exp(-abs(x - aft * 0.43 + flow.y * 4.0) * 0.54) * exp(-max(aft, 0.0) * 0.014);
	float side = (shoulder * (0.47 + 0.57 * exp(-abs(aft) * 0.019)) + breaker)
			* smoothstep(-4.0, 2.0, aft) * (1.0 - smoothstep(244.0, 270.0, aft));
	float run = max(0.0, p.y - 113.0);
	float trail = exp(-x * x / pow(8.0 + run * 0.16, 2.0)) * exp(-run * 0.007) * smoothstep(0.0, 19.0, run);
	vec2 bubbles = texture(bubbles_map, (p - vec2(0.0, drift)) * vec2(0.031, 0.018) + flow * 0.045).ba;
	return smoothstep(0.48, 0.97, bubbles.x * 0.6 + bubbles.y * 0.4 + min(1.0, side + trail) * 0.36)
		* clamp(side + trail, 0.0, 1.0);
}
