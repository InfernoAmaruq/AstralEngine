#ifndef FLAG_LOCATION
#define FLAG_LOCATION 101
#endif

layout(location = 1) out vec4 RevealTexture;
layout(constant_id = FLAG_LOCATION) const bool PASS_TRANSPARENT = false;

#ifdef GL_FRAGMENT_SHADER
float DoTransparent(float a){
  float z = clamp(gl_FragCoord.z,0,1);
  float DepthWeight = min(pow(z,1.5),0.8);

  float Weight = a * (0.2 + 1.5 * DepthWeight);
  RevealTexture = vec4(-log(1.0-a),Weight,0,0);

  return a * Weight;
}

vec4 DoOIT(vec4 CurrentColor){
    float a = CurrentColor.a;
    if (a < 0.02) discard;

    if (PASS_TRANSPARENT){
        if (a > 0.99) discard;
        return vec4(CurrentColor.rgb * DoTransparent(a), 1);
    }
    else
    {
        if (a < 0.99) discard;
        return vec4(CurrentColor.rgb,1);
    }
}
#else
vec4 DoOIT(vec4 Pos){
    RevealTexture = Pos;
    return Pos;
}
#endif
