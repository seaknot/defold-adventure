#version 140

in mediump vec3 var_normal;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 wall_color;
    mediump vec4 top_color;
};

// Placeholder shading: the level only has ambient light, so walls are shaded
// by direction here, to tell them apart.
const vec3 LIGHT = vec3(-0.36, -0.8, 0.48);

void main()
{
    vec3 n = normalize(var_normal);
    vec3 color = mix(wall_color.rgb, top_color.rgb, step(0.7, n.z));
    float light = n.z > 0.7 ? 1.0 : 0.7 + 0.3 * dot(n, LIGHT);
    out_fragColor = vec4(color * light, 1.0);
}
