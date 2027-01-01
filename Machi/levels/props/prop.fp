#version 140

in mediump vec3 var_normal;
in mediump vec2 var_texcoord0;

out vec4 out_fragColor;

uniform mediump sampler2D tex0;

// Shaded by direction like the blocks (levels/blocks/block.fp): the level only
// has ambient light, which would leave these flat-colored models without form.
const vec3 LIGHT = vec3(-0.36, -0.8, 0.48);

void main()
{
    vec3 n = normalize(var_normal);
    float light = n.z > 0.7 ? 1.0 : 0.7 + 0.3 * dot(n, LIGHT);
    out_fragColor = vec4(texture(tex0, var_texcoord0).rgb * light, 1.0);
}
