#define DEF_UNIFORM(type)\
  uniform type TexSolid;\
  uniform type TexTransparent;\
  uniform type TexReveal;\
  uniform type TexDepth;\
  uniform type TexNormal;

#ifdef SHADER_IS_MS

DEF_UNIFORM(sampler2DMS)

vec4 ResolveMS(sampler2DMS InputSampler, ivec2 UV){
    vec4 AccumColor = vec4(0.0);
    const int s = textureSamples(InputSampler);
    const float mul = 1.f / float(s);
    for (int i = 0; i < s; ++i){
        AccumColor += texelFetch(InputSampler,UV,i) * mul;
    }
    return AccumColor;
}

#define ResolveTexture(t, uv) (ResolveMS(t, uv))

#else

DEF_UNIFORM(sampler2D)

#define ResolveTexture(t, uv) (texelFetch(t,uv,0))

#endif

#define ResolveTexel(t, uv) (texelFetch(t,uv,0))

vec4 OIT_Unpack(inout float Depth, inout vec3 Normal){

    ivec2 iUV = ivec2(UV.xy * Resolution);

    Normal = ResolveTexture(TexNormal,iUV).rgb * 2 - 1;
    Depth = ResolveTexture(TexDepth,iUV).r;

    vec3 Solid = ResolveTexture(TexSolid,iUV).rgb;
    vec3 Accum = ResolveTexture(TexTransparent,iUV).rgb;
    vec2 Reveal = ResolveTexture(TexReveal,iUV).rg;

    float Norm = max(Reveal.g, 1e-5);
    vec3 TransColor = Accum / Norm;
    float TransAlpha = 1.0 - exp(-Reveal.r);

    return vec4(Solid * (1.0 - TransAlpha) + TransColor * TransAlpha,1.0);
}
