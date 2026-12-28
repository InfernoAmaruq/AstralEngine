#include "Misc/Conversions.glsl"
uniform sampler2D ColorTex;
uniform sampler2D AO;
uniform sampler2D Bloom;

uniform float exposure;
uniform float gamma;
uniform float saturation;

uniform bool DoBloom;

vec4 lovrmain(){
    vec3 c = getPixel(ColorTex,UV).rgb;

    float ao = getPixel(AO,UV).r;

    return vec4(c,1);

    c *= ao;

    if (DoBloom){
        vec3 bloomColor = getPixel(Bloom,UV).rgb;
        c += bloomColor;
    }

    vec3 result = vec3(1.0) - exp(-c * exposure);

    result = pow(result, vec3(1.0 / gamma));

    if (saturation != 1.0){
        vec3 hsv = rgb2hsv(result);
        hsv.g *= saturation;
        result = hsv2rgb(hsv);
    }

    return vec4(result,1);
}
