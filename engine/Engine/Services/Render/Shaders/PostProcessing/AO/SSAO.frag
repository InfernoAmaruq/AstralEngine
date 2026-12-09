uniform mat4 Proj;

uniform mat4 ProjInv;

uniform mat4 ViewMatrix;

layout(constant_id = 101) const int SSAO_Samples = 16;

uniform sampler2D SSAO_Noise;
layout(std140) buffer readonly SSAO_Kernel { vec4 Kernel[SSAO_Samples]; };

#define SSAO_Bias 0.025
#define SSAO_Radius 0.35
#define SSAO_Power .5
#define SSAO_MaxDist 1
#define SSAO_Depth 1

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

  ao = smoothstep(0,1,ao);
  ao *= mul;
  SSAO_OUTPUT = vec4(1-ao);
}

void SSAO_GetValue_Old(vec3 normal, float depth, float mul){
    ivec2 iUV = ivec2(UV * Resolution);

    normal = normalize(mat3(ViewMatrix) * normal);

    float ao = 0;

    vec3 position = ReconstructViewPos(UV,depth);

    if (depth < 0.999){
        float posLen = length(position);

        float vFOV = 2.0 * atan(1.0 / Proj[1][1]);
        float distanceNormalized = posLen / tan(vFOV * 0.5);

        float adaptiveRadius = max(SSAO_Radius * (1.0 + distanceNormalized * 0.5),4);
        float distanceFade = exp(-posLen * 0.03);

        vec2 noiseUV = mod(iUV, vec2(4)) / vec2(4);
        vec2 randomDir = texture(SSAO_Noise, noiseUV).xy * 2 - 1;

        for (int i = 0; i < SSAO_Samples; i++){
            float angle = (float(i) / float(SSAO_Samples)) * TAU;

            vec2 dir = vec2(cos(angle), sin(angle));

            float s = sin(randomDir.x * TAU);
            float c = cos(randomDir.x * TAU);
            dir = vec2(
                dir.x * c - dir.y * s,
                dir.x * s + dir.y * c
            );

            vec2 sampleOffset = dir * adaptiveRadius;
            vec2 sampleUV = UV + sampleOffset / Resolution;

            float sampleDepth = OIT_ResolveRGB(OIT_TexDepth, ivec2(sampleUV * Resolution)).r;
            vec3 samplePos = ReconstructViewPos(sampleUV, sampleDepth);

            vec3 diff = samplePos - position;
            float dist = length(diff);

            if (dist > SSAO_MaxDist) continue;

            vec3 biasedPos = position + normal * SSAO_Bias;
            diff = samplePos - biasedPos;
            dist = length(diff);

            if(samplePos.z > position.z){
                float falloff = 1.0 - smoothstep(0.0, SSAO_MaxDist, dist);
                ao += falloff;
            }
        }

        ao /= float(SSAO_Samples);
        ao = pow(clamp(ao, 0, 1), SSAO_Power);
        ao *= distanceFade;
    }
    
    ao *= mul;

    SSAO_OUTPUT = vec4(1 - (ao * SSAO_Depth));
}
