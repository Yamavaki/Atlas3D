// Decals próprios (Etapa 8B, B7): o Compatibility não tem nó Decal. Cada decal é um quadrado fino a 1 cm da
// superfície, numa MultiMesh por região: INSTANCE_CUSTOM.x = quadro do atlas, .y = camada do corte de andar
// (a mesma textura "camadas" dos LotesDesenho: andar cortado leva o decal junto); COLOR = tinta.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_disabled, shadows_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float lado_atlas = 8.0;
uniform sampler2D camadas : filter_nearest, repeat_disable;
uniform bool com_camadas = false;
varying float escondido;
varying vec2 canto;

void vertex() {
	float k = INSTANCE_CUSTOM.x;
	canto = vec2(mod(k, lado_atlas), floor(k / lado_atlas + 0.001));
	escondido = 0.0;
	int c = int(INSTANCE_CUSTOM.y + 0.5);
	if (com_camadas && c > 0) {
		escondido = texelFetch(camadas, ivec2(c % 256, c / 256), 0).r < 0.5 ? 1.0 : 0.0;
	}
}

void fragment() {
	if (escondido > 0.5) {
		discard;
	}
	vec2 uv = (canto + clamp(UV, vec2(0.004), vec2(0.996))) / lado_atlas;
	vec4 t = texture(atlas, uv);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a * COLOR.a;
	ROUGHNESS = 0.95;
}
