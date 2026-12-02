shader_type canvas_item;
// Fond animé par masque :
//   rouge = eau qui coule vite (cascades : ondulation + reflets qui descendent)
//   alpha = eau paresseuse (rivière : lente dérive, reflets qui glissent doucement)
//   vert  = lueur : pulsation (mode 0, cristaux), clignement (mode 1, yeux), vacillement (mode 2, torches)
//   bleu  = flamme qui ondule vers le haut et vacille (torches)

uniform sampler2D masque : filter_linear;
uniform sampler2D bruit : repeat_enable, filter_linear;
uniform float force_eau = 1.0;
uniform vec3 couleur_lueur = vec3(0.6, 0.1, 0.1);
uniform int mode_lueur = 0;
uniform vec2 point_de_fuite = vec2(0.48, 0.47);   // la rivière coule vers le fond de l'image
uniform float vitesse_riviere = 0.025;
uniform float force_lueur = 0.6;

void fragment() {
	vec4 m = texture(masque, UV);
	float t = TIME;
	// eau : deux couches de bruit, l'une descend (cascades), l'autre glisse (surface)
	vec2 n1 = texture(bruit, UV * vec2(3.0, 1.2) + vec2(0.0, -t * 0.233)).rg - 0.5;
	vec2 n2 = texture(bruit, UV * vec2(2.0, 5.0) + vec2(t * 0.04, t * 0.02)).rg - 0.5;
	vec2 decalage = m.r * force_eau * (n1 * 0.007 + n2 * 0.004);
	// rivière : le motif glisse vers le point de fuite (le fond du tunnel)
	vec2 vers_fond = normalize(point_de_fuite - UV + vec2(0.0001));
	// deux couches à des échelles et vitesses différentes pour casser la répétition
	vec2 depl = vers_fond * t * vitesse_riviere;
	vec2 nr = texture(bruit, UV * vec2(1.1, 2.2) - depl * vec2(1.1, 2.2)).rg - 0.5;
	vec2 nr2 = texture(bruit, (UV + vec2(0.37, 0.11)) * vec2(0.7, 1.6) - depl * 0.6 * vec2(0.7, 1.6)).rg - 0.5;
	decalage += m.a * (nr * 0.008 + nr2 * 0.006);
	// flamme : ondulation qui monte
	vec2 nf = texture(bruit, UV * vec2(8.0, 4.0) + vec2(0.0, t * 0.9)).rg - 0.5;
	decalage += m.b * vec2(nf.x * 0.006, nf.y * 0.004 + 0.002);
	vec4 c = texture(TEXTURE, UV + decalage);
	float reflet = texture(bruit, UV * vec2(5.0, 8.0) + vec2(t * 0.04, -t * 0.267)).r;
	c.rgb += m.r * force_eau * smoothstep(0.55, 0.8, reflet) * 0.18 * vec3(0.7, 1.0, 0.4);
	float reflet_riv = texture(bruit, UV * vec2(2.2, 4.5) - depl * vec2(2.2, 4.5)).r
		* texture(bruit, (UV + vec2(0.61, 0.29)) * vec2(1.3, 2.6) - depl * 0.7 * vec2(1.3, 2.6)).g * 1.8;
	c.rgb += m.a * smoothstep(0.5, 0.85, reflet_riv) * 0.18 * vec3(0.7, 1.0, 0.4);
	// lueur
	float puls = 0.55 + 0.45 * sin(t * 1.7 + UV.x * 6.0 + UV.y * 3.0);
	if (mode_lueur == 1) {
		float cycle = fract(t / 4.5);
		puls = 1.0 - step(0.93, cycle) * step(cycle, 0.97);   // les yeux se ferment brièvement
		c.rgb *= mix(1.0, 0.25, m.g * (1.0 - puls));
	} else if (mode_lueur == 2) {
		puls = 0.35 + 0.65 * texture(bruit, vec2(t * 1.3, 0.71)).r;   // lumière de torche irrégulière
	}
	c.rgb += m.g * couleur_lueur * puls * force_lueur;
	// flamme
	float fl = texture(bruit, vec2(t * 0.9, 0.37)).r;
	c.rgb *= 1.0 + m.b * (fl - 0.45) * 0.6;
	COLOR = c;
}
