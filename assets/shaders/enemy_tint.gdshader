shader_type spatial;
// Enemy heroes: a red glow over the model, strongest at the feet and fading toward the head,
// so they are told apart from the player's own heroes at a glance. Used as material_overlay.
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform vec4 tint_color : source_color = vec4(0.95, 0.1, 0.08, 1.0);
// Opacity of the red at the feet and at the top of the model.
uniform float bottom_alpha : hint_range(0.0, 1.0) = 0.7;
uniform float top_alpha : hint_range(0.0, 1.0) = 0.25;
// Height (meters above the unit's feet) where the gradient reaches top_alpha.
uniform float model_height = 2.0;

varying float height_share;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	height_share = clamp((world.y - NODE_POSITION_WORLD.y) / model_height, 0.0, 1.0);
}

void fragment() {
	ALBEDO = tint_color.rgb;
	ALPHA = mix(bottom_alpha, top_alpha, height_share);
}
