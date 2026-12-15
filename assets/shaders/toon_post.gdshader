shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

// Style controls
uniform float contrast = 1.15;
uniform float brightness = 0.02;
uniform float saturation = 1.1;

// Posterization bands
uniform float band1 = 0.25;
uniform float band2 = 0.50;
uniform float band3 = 0.75;

// Outline controls
uniform float outline_thickness = 1.0;
uniform float outline_strength = 1.0;
// 只按物体远近（深度）画外轮廓，不受表面花纹、网格线影响
uniform float depth_edge_threshold = 0.04;
// 是否额外保留按明暗描边（会把网格线、贴图花纹也描出来，默认关闭）
uniform float color_edge_amount = 0.0;

float luminance(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

vec3 to_hsv(vec3 c) {
    float maxc = max(c.r, max(c.g, c.b));
    float minc = min(c.r, min(c.g, c.b));
    float d = maxc - minc;

    float h = 0.0;

    if (d > 0.00001) {
        if (maxc == c.r) {
            h = (c.g - c.b) / d;
        } else if (maxc == c.g) {
            h = 2.0 + (c.b - c.r) / d;
        } else {
            h = 4.0 + (c.r - c.g) / d;
        }

        h = h / 6.0;
        if (h < 0.0) h += 1.0;
    }

    float s = maxc == 0.0 ? 0.0 : d / maxc;
    float v = maxc;

    return vec3(h, s, v);
}

vec3 to_rgb(vec3 hsv) {
    float h = hsv.x * 6.0;
    float s = hsv.y;
    float v = hsv.z;

    int i = int(floor(h));
    float f = h - float(i);

    float p = v * (1.0 - s);
    float q = v * (1.0 - s * f);
    float t = v * (1.0 - s * (1.0 - f));

    if (i == 0) return vec3(v, t, p);
    if (i == 1) return vec3(q, v, p);
    if (i == 2) return vec3(p, v, t);
    if (i == 3) return vec3(p, q, v);
    if (i == 4) return vec3(t, p, v);

    return vec3(v, p, q);
}

vec3 adjust_color(vec3 color) {
    color = (color - 0.5) * contrast + 0.5 + brightness;

    vec3 hsv = to_hsv(color);
    hsv.y *= saturation;

    return to_rgb(hsv);
}

vec3 posterize_color(vec3 col, float l) {
    float band;

    if (l < band1) {
        band = 0.15;
    } else if (l < band2) {
        band = 0.40;
    } else if (l < band3) {
        band = 0.65;
    } else {
        band = 0.9;
    }

    float scale = band / max(l, 0.001);

    return col * scale;
}

// 读取深度；天空（没有物体）返回 0
float read_depth(vec2 uv) {
	float d = texture(depth_tex, uv).r;
	if (d >= 1.0) {
		return 0.0;
	}
	return d;
}

float depth_edge(vec2 uv, vec2 screen_size) {
	vec2 texel = 1.0 / screen_size;

	float dc = read_depth(uv);
	float dmax = 0.0;
	float dmin = 1e9;
	for (int i = 0; i < 8; i++) {
		vec2 off = vec2(float(i & 1) - 0.5, float(i >> 1 & 1) - 0.5) * 2.0;
		float d = read_depth(uv + off * texel * outline_thickness);
		dmax = max(dmax, d);
		dmin = min(dmin, d);
	}

	// 深度跳变（物体叠着物体，或物体对着天空）才算轮廓
	if (dc <= 0.0) {
		return 0.0;
	}
	float near_d = min(dc, dmin);
	return (dmax - near_d) / max(near_d, 0.1);
}

float sobel_edge(sampler2D tex, vec2 uv, vec2 screen_size) {
    vec2 texel = 1.0 / screen_size;

    float tl = luminance(texture(tex, uv + texel * vec2(-1.0, -1.0)).rgb);
    float l  = luminance(texture(tex, uv + texel * vec2(-1.0, 0.0)).rgb);
    float bl = luminance(texture(tex, uv + texel * vec2(-1.0, 1.0)).rgb);

    float t = luminance(texture(tex, uv + texel * vec2(0.0, -1.0)).rgb);
    float b = luminance(texture(tex, uv + texel * vec2(0.0, 1.0)).rgb);

    float tr = luminance(texture(tex, uv + texel * vec2(1.0, -1.0)).rgb);
    float r  = luminance(texture(tex, uv + texel * vec2(1.0, 0.0)).rgb);
    float br = luminance(texture(tex, uv + texel * vec2(1.0, 1.0)).rgb);

    float gx = (tr + 2.0 * r + br) - (tl + 2.0 * l + bl);
    float gy = (bl + 2.0 * b + br) - (tl + 2.0 * t + tr);

    return sqrt(gx * gx + gy * gy);
}

void fragment() {
    vec2 uv = SCREEN_UV;

    vec4 scene_col = texture(screen_tex, uv);

    // Color adjustment
    vec3 col = adjust_color(scene_col.rgb);

    // Posterization
    float l = luminance(col);
    vec3 posterized = posterize_color(col, l);

    // 外轮廓：主要看深度跳变，明暗描边默认关闭
    float edge = depth_edge(uv, VIEWPORT_SIZE)
               + sobel_edge(screen_tex, uv, VIEWPORT_SIZE) * color_edge_amount;

    float outline = smoothstep(
        depth_edge_threshold,
        depth_edge_threshold * 2.0,
        edge
    ) * clamp(outline_strength, 0.0, 1.0);

    // Final result
    vec3 final_color = mix(
        vec3(0.0),
        posterized,
        1.0 - outline
    );

    ALBEDO = final_color;
    ALPHA = 1.0;
}
