shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;

uniform sampler2D tex : hint_default_white, source_color;
// 整体透明度
uniform float trail_alpha : hint_range(0.0, 1.0) = 1.0;
// 颜色
uniform vec4 trail_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec4 T = texture(tex, UV);
	// UV.x：0 是靠近玩家的一端，1 是尾巴；尾巴逐渐消失
	float fade = 1.0 - UV.x;
	ALBEDO = T.rgb * trail_color.rgb * trail_color.a;
	ALPHA = T.a * trail_alpha * fade;
}
