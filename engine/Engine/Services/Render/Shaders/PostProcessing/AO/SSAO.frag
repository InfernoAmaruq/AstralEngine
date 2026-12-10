uniform mat4 Proj;

uniform mat4 ProjInv;

uniform mat4 ViewMatrix;

layout(constant_id = 101) const int SSAO_Samples = 16;
layout(constant_id = 102) const float SSAO_Bias = 0.025;
layout(constant_id = 103) const float SSAO_Radius = 0.35;
layout(constant_id = 104) const float SSAO_Color_Floor = 0;
layout(constant_id = 105) const float SSAO_Color_Strength = 1.3;

uniform sampler2D SSAO_Noise;
layout(std140) buffer readonly SSAO_Kernel { vec4 Kernel[SSAO_Samples]; };

layout(location = 1) out vec4 SSAO_OUTPUT;

vec3 ReconstructViewPos(vec2 UV, float z){
    vec4 clip = vec4(UV * 2.0 - 1.0, z, 1.0);
    vec4 view = ProjInv * clip;
    vec3 pos = view.xyz / view.w;
    return pos;
}

#define LIN(d) d / CamNear

void SSAO_GetValue(vec3 normal, float mul){
  float ao = 0.0f;

  ivec2 texSize = textureSize(OIT_TexDepth);

  ivec2 iUV = ivec2(UV * texSize);

  float depth = LIN(texelFetch(OIT_TexDepth, iUV, 0).r);

  vec3 P = ReconstructViewPos(UV, depth);
  vec3 N = normalize(mat3(ViewMatrix) * normal);

  vec2 noiseScale = vec2(texSize) / 4.0f;
  vec3 randomVec = vec3(texture(SSAO_Noise, UV * noiseScale).xy * 2 - 1,0);

  vec3 T = normalize(randomVec - N * dot(randomVec, N));
  vec3 B = cross(N, T);
  mat3 TBN = mat3(T, B, N);

  for (int i = 0; i < SSAO_Samples; ++i)
  {
    vec3 samplePos = P + TBN * Kernel[i].xyz * SSAO_Radius;

    vec4 offset = Proj * vec4(samplePos, 1.0);
    offset.xyz /= offset.w;
    vec2 sampleUV = offset.xy * 0.5 + 0.5;

    sampleUV = clamp(sampleUV,vec2(0,0),vec2(1,1));
    
    ivec2 sampleiUV = ivec2(sampleUV * texSize);

    float sceneDepth = LIN(texelFetch(OIT_TexDepth, sampleiUV, 0).r);
    float sceneZ = ReconstructViewPos(sampleUV, sceneDepth).z;

    float rangeCheck = smoothstep(0.0, 1.0, SSAO_Radius / abs(P.z - sceneZ));

    ao += (sceneZ >= samplePos.z + SSAO_Bias ? 1.0 : 0.0) * rangeCheck;
  }

  ao /= SSAO_Samples;

  // remap blacks for a darker look

  ao = clamp((ao - SSAO_Color_Floor) / (1.0 - SSAO_Color_Floor), 0.0, 1.0);
  ao = clamp(1.0 - 1/SSAO_Color_Strength * (1.0 - ao), 0.0, 1.0);
  ao = smoothstep(0,1,ao);

  ao *= mul;

  SSAO_OUTPUT = vec4(1-ao);
}
