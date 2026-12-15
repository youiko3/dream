shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_opaque;

// 描边宽度（米）
uniform float outline_width : hint_range(0.0, 0.2) = 0.03;
// 描边颜色
uniform vec4 outline_color : source_color = vec4(0.05, 0.05, 0.1, 1.0);

void vertex() {
	// 沿法线把模型撑大一圈，只渲染背面，形成一圈轮廓
	VERTEX += NORMAL * outline_width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
