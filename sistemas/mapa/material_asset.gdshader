// Material dos assets (móveis, barris, pedras): a textura e a cor do modelo, mais a cor de cada parte.
// Cada superfície do modelo é uma parte (0..3). A cor vem da PaletaCores: o lote (MultiMesh) guarda no
// INSTANCE_CUSTOM o número da cor de cada parte (0 = como veio). "Colorir" mantém a luz e a sombra da
// textura e troca a cor: a cor escolhida vira a cor média da parte (lum_media). Funciona no Compatibility.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 cor_base : source_color = vec4(1.0);
uniform sampler2D textura : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D textura_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool com_normal = false;
uniform float aspereza : hint_range(0.0, 1.0) = 0.85;
uniform float metalico : hint_range(0.0, 1.0) = 0.0;
uniform float corte_alfa = 0.0;  // > 0: folhas com recorte pelo alfa da textura
uniform int parte = 0;
uniform float lum_media = 0.5;  // luminância média da parte como veio (textura x cor_base)
uniform sampler2D paleta : filter_nearest, repeat_disable;
uniform vec4 cor_unica = vec4(0.0);  // fora de lote (fantasma ao colocar): a cor da parte direto

varying flat vec4 cor_parte;

void vertex() {
	float i = parte == 0 ? INSTANCE_CUSTOM.x : (parte == 1 ? INSTANCE_CUSTOM.y : (parte == 2 ? INSTANCE_CUSTOM.z : INSTANCE_CUSTOM.w));
	int k = int(i + 0.5);
	cor_parte = k > 0 ? texelFetch(paleta, ivec2(k % 256, k / 256), 0) : cor_unica;
}

void fragment() {
	vec4 t = texture(textura, UV);
	if (corte_alfa > 0.0 && t.a < corte_alfa) {
		discard;
	}
	vec3 base = t.rgb * cor_base.rgb;
	if (cor_parte.a > 0.0) {
		float l = dot(base, vec3(0.299, 0.587, 0.114));
		vec3 cor_lin = pow(cor_parte.rgb, vec3(2.2));  // a paleta guarda sRGB (como o seletor de cor)
		vec3 nova = cor_lin * (l / max(lum_media, 0.02));
		base = mix(base, nova, cor_parte.a);
	}
	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));
	if (com_normal) {
		NORMAL_MAP = texture(textura_normal, UV).rgb;
	}
	ROUGHNESS = aspereza;
	METALLIC = metalico;
	SPECULAR = 0.4;
}
