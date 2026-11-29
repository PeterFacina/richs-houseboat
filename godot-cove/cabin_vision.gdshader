shader_type canvas_item;

uniform sampler2D view : hint_screen_texture, filter_linear, repeat_disable;
uniform float high = 0.0;
uniform float high_distortion = 0.0;
uniform float high_fringe = 0.0;
uniform float drunk = 0.0;
uniform float hangover = 0.0;
uniform float clock = 0.0;

void fragment() {
	vec2 at = SCREEN_UV;
	vec2 offset = at - .5;
	float radius = length(offset * vec2(1.25, 1.0));
	vec2 drift = vec2(cos(clock * .89 + at.y * 3.2), sin(clock * 1.16 + at.x * 4.3));
	at += drift * (.0035 * drunk + .011 * high_distortion * radius) * (.38 + radius);
	at += offset * high_distortion * .074 * sin(clock * 1.32 + radius * 3.4);
	vec2 fringe = (offset + drift * .11) * (.007 * drunk + .023 * high_fringe);
	vec3 world = texture(view, at).rgb;
	float separation = min(1.0, drunk * .68 + high_fringe * .85);
	if (separation > 0.001) {
		world.r = mix(world.r, texture(view, at + fringe).r, separation);
		world.b = mix(world.b, texture(view, at - fringe).b, separation);
	}
	float gray = dot(world, vec3(.2126, .7152, .0722));
	world = mix(vec3(gray), world, 1.0 + high * .90 - hangover * .26);
	world += high * vec3(.095, .045, -.025) * (1.0 - gray);
	world += world * high * .16 * smoothstep(.48, 1.0, gray);
	float corners = smoothstep(.31, .78, radius);
	world *= 1.0 - corners * (.25 * drunk + .12 * high + .22 * hangover);
	COLOR = vec4(world, 1.0);
}
