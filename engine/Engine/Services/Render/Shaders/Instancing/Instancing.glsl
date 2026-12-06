#ifndef INSTANCES
#define INSTANCING_ACTIVE
#endif

layout(constant_id = 102) const bool PIPELINE_INSTANCED = false;
layout(constant_id = 103) const bool PIPELINE_LOOKUP_INDEX = false;

#define GET_INSTANCED_VALUE(ARRAY) PIPELINE_LOOKUP_INDEX ? ARRAY[LookupIndex[InstIndex]] : ARRAY[InstIndex]

layout(set = 2, std430) readonly buffer LookupIdx {
    uint LookupIndex[];
};

#ifdef GL_FRAGMENT_SHADER
layout(location = 5) flat in int InstIndex;
#else
layout(location = 5) flat out int InstIndex;

layout(set = 2, std430) readonly buffer INSTANCE_Transform {
    mat4 InstTransformData[];
};

vec4 GetInstancedTransform(){
    InstIndex = InstanceIndex;

    mat4 TransformMat = GET_INSTANCED_VALUE(InstTransformData);

    PositionWorld = vec3(TransformMat * VertexPosition);
    Normal = mat3(transpose(inverse(TransformMat))) * VertexNormal;
    return Projection * View * TransformMat * VertexPosition;
}

mat4 GetInstancedMatrix(){
    InstIndex = InstanceIndex;
    return InstTransformData[InstIndex];
}
#endif
