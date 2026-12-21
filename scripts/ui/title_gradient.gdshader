shader_type canvas_item;
// 標題字的上下漸層（0.11.2：REN 要字體有特色）。
// 只染「字本體」：Label 畫字本體時頂點色是白色，描邊和陰影是深色，不受影響。
// height 是 Label 高度（由程式設定），漸層從上到下。
uniform vec4 top_color : source_color = vec4(1.0, 0.98, 0.78, 1.0);
uniform vec4 bottom_color : source_color = vec4(1.0, 0.72, 0.18, 1.0);
uniform float height = 60.0;
uniform float top_pad = 0.18;
varying float vy;
varying vec4 vcol;

void vertex() {
	vy = VERTEX.y;
	vcol = COLOR;
}

void fragment() {
	if (vcol.r > 0.95 && vcol.g > 0.95 && vcol.b > 0.95) {
		float t = clamp((vy / max(height, 1.0) - top_pad) / (1.0 - 2.0 * top_pad), 0.0, 1.0);
		COLOR.rgb = mix(top_color.rgb, bottom_color.rgb, t);
	}
}
