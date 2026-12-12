#include <metal_stdlib>
using namespace metal;

constant float PI = 3.14159265358979323846f;
constant float TWO_PI = 6.28318530717958647692f;
constant float HALF_PI = 1.57079632679489661923f;

struct ArchVizGPUVertex {
    float4 position;   // xyz = world position, w = 1
    float4 normal;     // xyz = unit world normal, w = 0
    float4 tangent;    // xyz = unit world tangent, w = handedness (+/- 1)
    float4 uvAndAux;   // xy = uv0 in meters, zw = unused
};

struct ArchVizGPUGhostVertex {
    float4 position;   // xyz = world position, w = 1
    float4 normal;     // xyz = unit normal, w = 0
    float4 color;      // rgb = linear RGB, a = 1
};

struct ArchVizGPUFrameUniforms {
    float4x4 viewProjection;
    float4x4 viewMatrix;
    float4x4 invViewProjection;
    float4x4 sunViewProjection;
    float4 cameraPosition;          // xyz = camera world pos, w = exposureMultiplier
    float4 sunDirectionAndEnabled;  // xyz = dir TO sun, w = sunEnabled (0 or 1)
    float4 sunColorAndIntensity;    // rgb = linear sun color, w = intensity
    float4 environmentParams;       // x = envIntensity, y = envRotationRadians, z = toneMapMode (0=AgX,1=ACES,2=Linear), w = bloomStrength
    float4 viewportAndCounts;       // x = width, y = height, z = trofferCount, w = stripCount
    float4 auxCounts;               // x = pendantCount, y = emissiveEmitterCount, z = sunShadowBias, w = sunShadowRadiusTexels
    float4 ghostParams;             // x = ghostOpacity, yzw = unused
};

struct ArchVizGPUMaterialUniforms {
    float4 baseColorTintAndOpacity; // rgb = linear baseColorTint, w = opacity
    float4 pbrFactors;              // x = roughnessFactor, y = metallicFactor, z = normalStrength, w = hasNormalMap
    float4 transmissionParams;      // x = amount, y = ior, z = roughness, w = hasRoughnessMap
    float4 emissionColorAndNits;    // rgb = linear emission color, w = scaled emission radiance
    float4 uvScaleAndFlags;         // x = 1/uvScaleW, y = 1/uvScaleH, z = hasAlbedoMap, w = unused
};

struct ArchVizGPUTrofferLight {
    float4x4 shadowViewProjection;
    float4 centerAndHalfWidth;      // xyz = center, w = halfWidth
    float4 rightAndHalfLength;      // xyz = rightAxis, w = halfLength
    float4 forwardAndPower;         // xyz = forwardAxis, w = luminousPower
    float4 colorAndShadowIndex;     // rgb = linear RGB, w = shadowSliceIndex (< 0 means no shadow)
    float4 shadowParams;            // x = nearPlane, y = farPlane, z = lightAreaSizeMeters, w = unused
};

struct ArchVizGPUStripLight {
    float4 startAndPower;           // xyz = start, w = luminousPower
    float4 endAndRadius;            // xyz = end, w = radius
    float4 colorAndUnused;          // rgb = linear RGB, w = 0
};

struct ArchVizGPUPendantLight {
    float4 positionAndPower;        // xyz = light center, w = luminousPower
    float4 colorAndRadius;          // rgb = linear RGB, w = radius
};

struct ArchVizGPUEmissiveEmitter {
    float4 positionAndRadius;       // xyz = emitter center, w = radius
    float4 radianceAndUnused;       // rgb = linear radiance, w = 0
};

struct ArchVizPBRVertexOut {
    float4 clipPosition [[position]];
    float3 worldPosition;
    float3 worldNormal;
    float3 worldTangent;
    float tangentSign;
    float2 uv0Meters;
};

struct ArchVizFullscreenOut {
    float4 position [[position]];
    float2 uv;
};

struct ArchVizGhostVertexOut {
    float4 clipPosition [[position]];
    float3 worldNormal;
    float3 linearColor;
};

// MARK: - Math & Environment Helpers

static inline float3 sanitizeFinite(float3 value, float maxVal) {
    float3 result = float3(
        isfinite(value.x) ? value.x : 0.0f,
        isfinite(value.y) ? value.y : 0.0f,
        isfinite(value.z) ? value.z : 0.0f
    );
    return clamp(result, float3(0.0f), float3(maxVal));
}

static inline float2 directionToEquirectUV(float3 dir, float rotationRadians) {
    float3 d = normalize(dir);
    float c = cos(rotationRadians);
    float s = sin(rotationRadians);
    float3 rotated = float3(d.x * c - d.z * s, d.y, d.x * s + d.z * c);
    float phi = atan2(rotated.z, rotated.x);
    float theta = asin(clamp(rotated.y, -1.0f, 1.0f));
    float u = fract(phi / TWO_PI + 0.5f);
    float v = 0.5f - theta / PI;
    return float2(u, clamp(v, 0.001f, 0.999f));
}

static inline float3 equirectUVToDirection(float2 uv) {
    float phi = (uv.x - 0.5f) * TWO_PI;
    float theta = (0.5f - uv.y) * PI;
    float cosTheta = cos(theta);
    return float3(cosTheta * cos(phi), sin(theta), cosTheta * sin(phi));
}

static inline float radicalInverseVdC(uint bits) {
    bits = (bits << 16u) | (bits >> 16u);
    bits = ((bits & 0x55555555u) << 1u) | ((bits & 0xAAAAAAAAu) >> 1u);
    bits = ((bits & 0x33333333u) << 2u) | ((bits & 0xCCCCCCCCu) >> 2u);
    bits = ((bits & 0x0F0F0F0Fu) << 4u) | ((bits & 0xF0F0F0F0u) >> 4u);
    bits = ((bits & 0x00FF00FFu) << 8u) | ((bits & 0xFF00FF00u) >> 8u);
    return float(bits) * 2.3283064365386963e-10f;
}

static inline float2 hammersley(uint i, uint n) {
    return float2(float(i) / float(n), radicalInverseVdC(i));
}

static inline float3 importanceSampleGGX(float2 xi, float3 N, float roughness) {
    float a = roughness * roughness;
    float phi = TWO_PI * xi.x;
    float cosTheta = sqrt((1.0f - xi.y) / max(1.0f + (a * a - 1.0f) * xi.y, 1e-6f));
    float sinTheta = sqrt(max(1.0f - cosTheta * cosTheta, 0.0f));

    float3 H = float3(cos(phi) * sinTheta, sin(phi) * sinTheta, cosTheta);
    float3 up = abs(N.y) < 0.999f ? float3(0.0f, 1.0f, 0.0f) : float3(1.0f, 0.0f, 0.0f);
    float3 tangent = normalize(cross(up, N));
    float3 bitangent = cross(N, tangent);
    return normalize(tangent * H.x + bitangent * H.y + N * H.z);
}

// MARK: - IBL Precomputation Compute Kernels

kernel void archviz_ibl_irradiance(
    texture2d<float, access::sample> envEquirect [[texture(0)]],
    texture2d<float, access::write> outIrradiance [[texture(1)]],
    sampler envSampler [[sampler(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = outIrradiance.get_width();
    uint height = outIrradiance.get_height();
    if (gid.x >= width || gid.y >= height) return;

    float2 uv = (float2(gid) + 0.5f) / float2(width, height);
    float3 N = normalize(equirectUVToDirection(uv));
    float3 up = abs(N.y) < 0.999f ? float3(0.0f, 1.0f, 0.0f) : float3(1.0f, 0.0f, 0.0f);
    float3 right = normalize(cross(up, N));
    float3 forward = cross(N, right);

    float3 irradiance = float3(0.0f);
    float weightSum = 0.0f;

    const int phiSteps = 24;
    const int thetaSteps = 12;
    for (int p = 0; p < phiSteps; ++p) {
        float phi = (float(p) + 0.5f) / float(phiSteps) * TWO_PI;
        float cosPhi = cos(phi);
        float sinPhi = sin(phi);
        for (int t = 0; t < thetaSteps; ++t) {
            float theta = (float(t) + 0.5f) / float(thetaSteps) * HALF_PI;
            float sinTheta = sin(theta);
            float cosTheta = cos(theta);
            float3 localDir = float3(sinTheta * cosPhi, sinTheta * sinPhi, cosTheta);
            float3 sampleDir = normalize(right * localDir.x + forward * localDir.y + N * localDir.z);
            float2 sampleUV = directionToEquirectUV(sampleDir, 0.0f);
            float3 sampleRGB = sanitizeFinite(envEquirect.sample(envSampler, sampleUV, level(0.0f)).rgb, 120.0f);
            float w = cosTheta * sinTheta;
            irradiance += sampleRGB * w;
            weightSum += w;
        }
    }

    float3 result = (weightSum > 0.0f) ? (irradiance / weightSum) : float3(0.0f);
    outIrradiance.write(float4(sanitizeFinite(result, 120.0f), 1.0f), gid);
}

kernel void archviz_ibl_prefilter(
    texture2d<float, access::sample> envEquirect [[texture(0)]],
    texture2d<float, access::write> outPrefilter [[texture(1)]],
    constant float& roughness [[buffer(0)]],
    sampler envSampler [[sampler(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = outPrefilter.get_width();
    uint height = outPrefilter.get_height();
    if (gid.x >= width || gid.y >= height) return;

    float2 uv = (float2(gid) + 0.5f) / float2(width, height);
    float3 N = normalize(equirectUVToDirection(uv));
    float3 R = N;
    float3 V = R;

    const uint sampleCount = 48u;
    float3 prefiltered = float3(0.0f);
    float totalWeight = 0.0f;
    float r = clamp(roughness, 0.02f, 1.0f);

    for (uint i = 0u; i < sampleCount; ++i) {
        float2 xi = hammersley(i, sampleCount);
        float3 H = importanceSampleGGX(xi, N, r);
        float3 L = normalize(2.0f * dot(V, H) * H - V);
        float nDotL = max(dot(N, L), 0.0f);
        if (nDotL > 0.0f) {
            float2 sampleUV = directionToEquirectUV(L, 0.0f);
            float3 sampleRGB = sanitizeFinite(envEquirect.sample(envSampler, sampleUV, level(0.0f)).rgb, 160.0f);
            prefiltered += sampleRGB * nDotL;
            totalWeight += nDotL;
        }
    }

    float3 result = (totalWeight > 0.0f) ? (prefiltered / totalWeight) : float3(0.0f);
    outPrefilter.write(float4(sanitizeFinite(result, 160.0f), 1.0f), gid);
}

// MARK: - Shadow Pass

vertex float4 archviz_shadow_vertex(
    const device ArchVizGPUVertex* vertices [[buffer(0)]],
    constant float4x4& lightViewProjection [[buffer(1)]],
    uint vertexID [[vertex_id]]
) {
    return lightViewProjection * float4(vertices[vertexID].position.xyz, 1.0f);
}

// MARK: - PBR BRDF & Soft Shadow Helpers

static inline float distributionGGX(float nDotH, float roughness) {
    float a = roughness * roughness;
    float a2 = a * a;
    float denom = nDotH * nDotH * (a2 - 1.0f) + 1.0f;
    return a2 / max(PI * denom * denom, 1e-6f);
}

static inline float geometrySchlickGGX(float nDotV, float roughness) {
    float r = roughness + 1.0f;
    float k = (r * r) * 0.125f;
    return nDotV / max(nDotV * (1.0f - k) + k, 1e-6f);
}

static inline float geometrySmith(float nDotV, float nDotL, float roughness) {
    return geometrySchlickGGX(nDotV, roughness) * geometrySchlickGGX(nDotL, roughness);
}

static inline float3 fresnelSchlick(float cosTheta, float3 F0) {
    float factor = pow(clamp(1.0f - cosTheta, 0.0f, 1.0f), 5.0f);
    return F0 + (1.0f - F0) * factor;
}

static inline float3 fresnelSchlickRoughness(float cosTheta, float3 F0, float roughness) {
    float factor = pow(clamp(1.0f - cosTheta, 0.0f, 1.0f), 5.0f);
    return F0 + (max(float3(1.0f - roughness), F0) - F0) * factor;
}

static inline float2 envBRDFApprox(float roughness, float nDotV) {
    const float4 c0 = float4(-1.0f, -0.0275f, -0.572f, 0.022f);
    const float4 c1 = float4(1.0f, 0.0425f, 1.04f, -0.04f);
    float4 r = roughness * c0 + c1;
    float a004 = min(r.x * r.x, exp2(-9.28f * nDotV)) * r.x + r.y;
    return float2(-1.04f, 1.04f) * a004 + r.zw;
}

static inline float3 evaluateDirectBRDF(
    float3 N,
    float3 V,
    float3 L,
    float3 albedo,
    float metallic,
    float roughness,
    float3 F0
) {
    float nDotL = max(dot(N, L), 0.0f);
    if (nDotL <= 0.0f) return float3(0.0f);
    float nDotV = max(dot(N, V), 1e-4f);
    float3 H = normalize(V + L);
    float nDotH = max(dot(N, H), 0.0f);
    float hDotV = max(dot(H, V), 0.0f);

    float D = distributionGGX(nDotH, roughness);
    float G = geometrySmith(nDotV, nDotL, roughness);
    float3 F = fresnelSchlick(hDotV, F0);

    float3 specular = (D * G * F) / max(4.0f * nDotV * nDotL, 1e-4f);
    float3 kD = (float3(1.0f) - F) * (1.0f - metallic);
    float3 diffuse = kD * albedo / PI;
    return (diffuse + specular) * nDotL;
}

static inline float2 vogelDiskSample(int sampleIndex, int sampleCount, float phiOffset) {
    float goldenAngle = 2.39996323f;
    float r = sqrt((float(sampleIndex) + 0.5f) / float(sampleCount));
    float theta = float(sampleIndex) * goldenAngle + phiOffset;
    return float2(r * cos(theta), r * sin(theta));
}

static inline float linearizePerspectiveDepth(float ndcDepth, float nearPlane, float farPlane) {
    return (nearPlane * farPlane) / max(farPlane - ndcDepth * (farPlane - nearPlane), 1e-5f);
}

/// Soft PCSS directional sun shadow evaluation over the orthographic sun depth map.
static inline float evaluateSunSoftShadow(
    float3 worldPos,
    float3 N,
    float3 L,
    float4x4 sunVP,
    depth2d<float> shadowMap,
    sampler shadowSampler,
    float baseBias,
    float maxRadiusTexels
) {
    float4 lightClip = sunVP * float4(worldPos, 1.0f);
    if (abs(lightClip.w) < 1e-6f) return 1.0f;
    float3 ndc = lightClip.xyz / lightClip.w;
    float2 uv = float2(ndc.x * 0.5f + 0.5f, 0.5f - ndc.y * 0.5f);
    float receiverDepth = ndc.z;

    if (uv.x < 0.002f || uv.x > 0.998f || uv.y < 0.002f || uv.y > 0.998f || receiverDepth <= 0.0f || receiverDepth >= 1.0f) {
        return 1.0f;
    }

    float slopeBias = baseBias * (1.0f + 1.5f * (1.0f - max(dot(N, L), 0.0f)));
    float2 texelSize = 1.0f / float2(float(shadowMap.get_width()), float(shadowMap.get_height()));

    // Deterministic world-space phase rotation for clean smooth filtering without temporal shimmer.
    float phase = fract(sin(dot(floor(worldPos.xz * 200.0f), float2(12.9898f, 78.233f))) * 43758.5453f) * TWO_PI;

    // 16-tap blocker search
    float blockerSum = 0.0f;
    int blockerCount = 0;
    float searchRadius = maxRadiusTexels * 1.15f;
    for (int i = 0; i < 16; ++i) {
        float2 offset = vogelDiskSample(i, 16, phase) * searchRadius * texelSize;
        float d = shadowMap.sample(shadowSampler, clamp(uv + offset, float2(0.001f), float2(0.999f)));
        if (d + slopeBias < receiverDepth) {
            blockerSum += d;
            blockerCount += 1;
        }
    }

    if (blockerCount == 0) {
        return 1.0f;
    }

    float avgBlocker = blockerSum / float(blockerCount);
    float penumbraRatio = clamp((receiverDepth - avgBlocker) * 14.0f, 0.25f, 1.5f);
    float filterRadius = maxRadiusTexels * penumbraRatio;

    // 25-tap Vogel disk PCF
    float lit = 0.0f;
    for (int i = 0; i < 25; ++i) {
        float2 offset = vogelDiskSample(i, 25, phase) * filterRadius * texelSize;
        float d = shadowMap.sample(shadowSampler, clamp(uv + offset, float2(0.001f), float2(0.999f)));
        lit += (receiverDepth - slopeBias <= d) ? 1.0f : 0.0f;
    }
    return lit / 25.0f;
}

/// Area-proportional PCSS soft shadow for rectangular recessed ACT troffer lights.
/// Penumbra width scales with the troffer's physical size and blocker-to-receiver distance ratio,
/// generating continuous nonbinary penumbra radiance values across shadow edges.
static inline float evaluateTrofferSoftShadow(
    float3 worldPos,
    float3 N,
    float3 lightDir,
    ArchVizGPUTrofferLight troffer,
    depth2d_array<float> shadowMaps,
    sampler shadowSampler
) {
    int slice = int(round(troffer.colorAndShadowIndex.w));
    if (slice < 0 || slice >= int(shadowMaps.get_array_size())) {
        return 1.0f;
    }

    float4 lightClip = troffer.shadowViewProjection * float4(worldPos, 1.0f);
    if (lightClip.w <= 1e-4f) return 1.0f;
    float3 ndc = lightClip.xyz / lightClip.w;
    float2 uv = float2(ndc.x * 0.5f + 0.5f, 0.5f - ndc.y * 0.5f);
    float receiverDepth = ndc.z;

    if (uv.x < 0.004f || uv.x > 0.996f || uv.y < 0.004f || uv.y > 0.996f || receiverDepth <= 0.0f || receiverDepth >= 1.0f) {
        return 1.0f;
    }

    float nearPlane = troffer.shadowParams.x;
    float farPlane = troffer.shadowParams.y;
    float lightSizeMeters = troffer.shadowParams.z;
    float receiverLinear = linearizePerspectiveDepth(receiverDepth, nearPlane, farPlane);
    float bias = 0.0018f + 0.0022f * (1.0f - max(dot(N, lightDir), 0.0f));

    // World-space angle proportional to physical troffer width over distance
    float searchRadiusUV = clamp(lightSizeMeters * 0.16f / max(receiverLinear, 0.25f), 0.012f, 0.11f);

    // Smooth deterministic per-point phase avoids grid banding while preserving repeatability.
    float phase = fract(sin(dot(worldPos.xz * 37.0f + worldPos.y * 19.0f, float2(12.9898f, 78.233f))) * 43758.5453f) * TWO_PI;

    // 16-tap blocker search
    float blockerLinearSum = 0.0f;
    int blockerCount = 0;
    for (int i = 0; i < 16; ++i) {
        float2 offset = vogelDiskSample(i, 16, phase) * searchRadiusUV;
        float sampleD = shadowMaps.sample(shadowSampler, clamp(uv + offset, float2(0.002f), float2(0.998f)), slice);
        if (sampleD + bias < receiverDepth) {
            blockerLinearSum += linearizePerspectiveDepth(sampleD, nearPlane, farPlane);
            blockerCount += 1;
        }
    }

    if (blockerCount == 0) {
        return 1.0f;
    }

    float avgBlockerLinear = blockerLinearSum / float(blockerCount);
    float penumbraMeters = lightSizeMeters * max(receiverLinear - avgBlockerLinear, 0.02f) / max(avgBlockerLinear, 0.10f);
    float filterRadiusUV = clamp(penumbraMeters * 0.18f / max(receiverLinear, 0.25f), 0.014f, 0.13f);

    // 25-tap Vogel disk PCF producing genuine nonbinary intermediate visibility levels.
    float lit = 0.0f;
    for (int i = 0; i < 25; ++i) {
        float2 offset = vogelDiskSample(i, 25, phase) * filterRadiusUV;
        float sampleD = shadowMaps.sample(shadowSampler, clamp(uv + offset, float2(0.002f), float2(0.998f)), slice);
        lit += (receiverDepth - bias <= sampleD) ? 1.0f : 0.0f;
    }
    return lit / 25.0f;
}

/// Evaluates rectangular area troffer lighting using 4x4 stratified emitter quadrature + soft PCSS shadow.
static inline float3 evaluateTrofferAreaLight(
    float3 worldPos,
    float3 N,
    float3 V,
    float3 albedo,
    float metallic,
    float roughness,
    float3 F0,
    ArchVizGPUTrofferLight troffer,
    depth2d_array<float> shadowMaps,
    sampler shadowSampler
) {
    float3 center = troffer.centerAndHalfWidth.xyz;
    float halfW = troffer.centerAndHalfWidth.w;
    float3 rightAxis = troffer.rightAndHalfLength.xyz;
    float halfL = troffer.rightAndHalfLength.w;
    float3 forwardAxis = troffer.forwardAndPower.xyz;
    float power = troffer.forwardAndPower.w;
    float3 lightColor = troffer.colorAndShadowIndex.rgb;

    if (power <= 0.0f) return float3(0.0f);

    float3 toCenter = center - worldPos;
    // Recessed troffer emits downward (-Y). Skip points above the ceiling plane.
    if (toCenter.y <= 0.02f) return float3(0.0f);

    float3 centerDir = normalize(toCenter);
    float shadowVis = evaluateTrofferSoftShadow(worldPos, N, centerDir, troffer, shadowMaps, shadowSampler);
    if (shadowVis <= 1e-4f) return float3(0.0f);

    // 4x4 stratified quadrature across the rectangular 2'x4' or 2'x2' emitter surface.
    float3 accum = float3(0.0f);
    const int gridN = 4;
    const float invSamples = 1.0f / float(gridN * gridN);
    for (int ix = 0; ix < gridN; ++ix) {
        float u = ((float(ix) + 0.5f) / float(gridN)) * 2.0f - 1.0f;
        for (int iz = 0; iz < gridN; ++iz) {
            float v = ((float(iz) + 0.5f) / float(gridN)) * 2.0f - 1.0f;
            float3 samplePos = center + rightAxis * (u * halfW) + forwardAxis * (v * halfL);
            float3 toLight = samplePos - worldPos;
            float distSq = max(dot(toLight, toLight), 0.04f);
            float dist = sqrt(distSq);
            float3 L = toLight / dist;
            // Troffer emits downward along (0, -1, 0): cosThetaLight = dot(-L, (0,-1,0)) = L.y
            float cosEmit = max(L.y, 0.0f);
            if (cosEmit <= 0.0f) continue;
            // Smooth commercial troffer photometric distribution (Lambertian-like recessed baffle)
            float beam = pow(cosEmit, 1.35f);
            float attenuation = (power * beam) / (distSq + 0.35f);
            accum += evaluateDirectBRDF(N, V, L, albedo, metallic, roughness, F0) * lightColor * attenuation;
        }
    }

    return accum * invSamples * shadowVis;
}

static inline float3 evaluateStripLight(
    float3 worldPos,
    float3 N,
    float3 V,
    float3 albedo,
    float metallic,
    float roughness,
    float3 F0,
    ArchVizGPUStripLight strip
) {
    float power = strip.startAndPower.w;
    if (power <= 0.0f) return float3(0.0f);
    float3 a = strip.startAndPower.xyz;
    float3 b = strip.endAndRadius.xyz;
    float3 ab = b - a;
    float abLenSq = max(dot(ab, ab), 1e-5f);
    float t = clamp(dot(worldPos - a, ab) / abLenSq, 0.0f, 1.0f);
    float3 closest = a + ab * t;
    float3 toLight = closest - worldPos;
    float distSq = max(dot(toLight, toLight), 0.03f);
    float3 L = normalize(toLight);
    float atten = power / (distSq + 0.25f);
    return evaluateDirectBRDF(N, V, L, albedo, metallic, roughness, F0) * strip.colorAndUnused.rgb * atten;
}

static inline float3 evaluatePendantLight(
    float3 worldPos,
    float3 N,
    float3 V,
    float3 albedo,
    float metallic,
    float roughness,
    float3 F0,
    ArchVizGPUPendantLight pendant
) {
    float power = pendant.positionAndPower.w;
    if (power <= 0.0f) return float3(0.0f);
    float3 toLight = pendant.positionAndPower.xyz - worldPos;
    float distSq = max(dot(toLight, toLight), 0.05f);
    float3 L = normalize(toLight);
    float downwardFactor = mix(0.35f, 1.0f, max(L.y, 0.0f));
    float atten = (power * downwardFactor) / (distSq + 0.30f);
    return evaluateDirectBRDF(N, V, L, albedo, metallic, roughness, F0) * pendant.colorAndRadius.rgb * atten;
}

static inline float3 evaluateEmissiveEmitter(
    float3 worldPos,
    float3 N,
    float3 V,
    float3 albedo,
    float metallic,
    float roughness,
    float3 F0,
    ArchVizGPUEmissiveEmitter emitter
) {
    float3 toLight = emitter.positionAndRadius.xyz - worldPos;
    float distSq = dot(toLight, toLight);
    float radius = max(emitter.positionAndRadius.w, 0.15f);
    // Avoid self-lighting spike directly on the emitter center
    if (distSq < 1e-4f) return float3(0.0f);
    float3 L = toLight * rsqrt(distSq);
    float atten = 1.0f / (distSq + radius * radius);
    return evaluateDirectBRDF(N, V, L, albedo, metallic, roughness, F0) * emitter.radianceAndUnused.rgb * atten;
}

// MARK: - Main PBR Opaque Pass

vertex ArchVizPBRVertexOut archviz_pbr_vertex(
    const device ArchVizGPUVertex* vertices [[buffer(0)]],
    constant ArchVizGPUFrameUniforms& frame [[buffer(1)]],
    uint vertexID [[vertex_id]]
) {
    ArchVizGPUVertex v = vertices[vertexID];
    ArchVizPBRVertexOut out;
    out.worldPosition = v.position.xyz;
    out.clipPosition = frame.viewProjection * float4(v.position.xyz, 1.0f);
    out.worldNormal = normalize(v.normal.xyz);
    out.worldTangent = normalize(v.tangent.xyz);
    out.tangentSign = v.tangent.w;
    out.uv0Meters = v.uvAndAux.xy;
    return out;
}

fragment float4 archviz_pbr_fragment(
    ArchVizPBRVertexOut in [[stage_in]],
    constant ArchVizGPUFrameUniforms& frame [[buffer(1)]],
    constant ArchVizGPUMaterialUniforms& mat [[buffer(2)]],
    const device ArchVizGPUTrofferLight* troffers [[buffer(3)]],
    const device ArchVizGPUStripLight* strips [[buffer(4)]],
    const device ArchVizGPUPendantLight* pendants [[buffer(5)]],
    const device ArchVizGPUEmissiveEmitter* emissiveEmitters [[buffer(6)]],
    texture2d<float> albedoMap [[texture(0)]],
    texture2d<float> normalMap [[texture(1)]],
    texture2d<float> roughnessMap [[texture(2)]],
    texture2d<float> envIrradiance [[texture(3)]],
    texture2d<float> envPrefilter [[texture(4)]],
    depth2d<float> sunShadowMap [[texture(5)]],
    depth2d_array<float> trofferShadowMaps [[texture(6)]],
    sampler surfaceSampler [[sampler(0)]],
    sampler envSampler [[sampler(1)]],
    sampler shadowSampler [[sampler(2)]]
) {
    float2 uv = in.uv0Meters * mat.uvScaleAndFlags.xy;

    // Albedo (hardware sRGB -> linear via rgba8Unorm_srgb)
    float3 sampledAlbedo = (mat.uvScaleAndFlags.z > 0.5f)
        ? albedoMap.sample(surfaceSampler, uv).rgb
        : float3(1.0f);
    float3 albedo = sampledAlbedo * mat.baseColorTintAndOpacity.rgb;

    // Roughness & metallic
    float roughTex = (mat.transmissionParams.w > 0.5f) ? roughnessMap.sample(surfaceSampler, uv).r : 1.0f;
    float roughness = clamp(mat.pbrFactors.x * roughTex, 0.045f, 1.0f);
    float metallic = clamp(mat.pbrFactors.y, 0.0f, 1.0f);

    // TBN Normal Mapping
    float3 geomN = normalize(in.worldNormal);
    float3 T = normalize(in.worldTangent - geomN * dot(geomN, in.worldTangent));
    float3 B = cross(geomN, T) * (in.tangentSign < 0.0f ? -1.0f : 1.0f);
    float3 N = geomN;
    if (mat.pbrFactors.w > 0.5f && mat.pbrFactors.z > 0.0f) {
        float3 nSample = normalMap.sample(surfaceSampler, uv).xyz * 2.0f - 1.0f;
        nSample.xy *= mat.pbrFactors.z;
        N = normalize(T * nSample.x + B * nSample.y + geomN * max(nSample.z, 0.05f));
    }

    float3 V = normalize(frame.cameraPosition.xyz - in.worldPosition);
    // Flip normal cleanly for double-sided open surfaces (e.g. exposed plenum) when viewed from back
    if (dot(N, V) < 0.0f) {
        N = -N;
    }

    float nDotV = max(dot(N, V), 1e-4f);
    float3 F0 = mix(float3(0.04f), albedo, metallic);

    // Image-Based Lighting (IBL)
    float envIntensity = frame.environmentParams.x;
    float envRotation = frame.environmentParams.y;
    float3 F_ibl = fresnelSchlickRoughness(nDotV, F0, roughness);
    float3 kD_ibl = (float3(1.0f) - F_ibl) * (1.0f - metallic);

    float2 irrUV = directionToEquirectUV(N, envRotation);
    float3 irradiance = sanitizeFinite(envIrradiance.sample(envSampler, irrUV).rgb, 80.0f);
    float3 diffuseIBL = kD_ibl * irradiance * albedo;

    float3 R = reflect(-V, N);
    float2 refUV = directionToEquirectUV(R, envRotation);
    float maxMip = max(float(envPrefilter.get_num_mip_levels()) - 1.0f, 0.0f);
    float3 prefiltered = sanitizeFinite(envPrefilter.sample(envSampler, refUV, level(roughness * maxMip)).rgb, 120.0f);
    float2 brdf = envBRDFApprox(roughness, nDotV);
    float3 specularIBL = prefiltered * (F0 * brdf.x + brdf.y);

    float3 radiance = (diffuseIBL + specularIBL) * (envIntensity * 0.45f);

    // Directional Sunlight with PCSS soft shadows
    if (frame.sunDirectionAndEnabled.w > 0.5f) {
        float3 L = normalize(frame.sunDirectionAndEnabled.xyz);
        float sunVis = evaluateSunSoftShadow(
            in.worldPosition,
            N,
            L,
            frame.sunViewProjection,
            sunShadowMap,
            shadowSampler,
            frame.auxCounts.z,
            frame.auxCounts.w
        );
        float3 sunRad = frame.sunColorAndIntensity.rgb * frame.sunColorAndIntensity.w;
        radiance += evaluateDirectBRDF(N, V, L, albedo, metallic, roughness, F0) * sunRad * sunVis;
    }

    // Rectangular Area Troffers (4x4 quadrature + area-proportional PCSS soft shadows)
    int trofferCount = int(frame.viewportAndCounts.z);
    for (int i = 0; i < trofferCount; ++i) {
        radiance += evaluateTrofferAreaLight(
            in.worldPosition, N, V, albedo, metallic, roughness, F0,
            troffers[i], trofferShadowMaps, shadowSampler
        );
    }

    // Linear Under-Shelf / Under-Cabinet Strip Lights
    int stripCount = int(frame.viewportAndCounts.w);
    for (int i = 0; i < stripCount; ++i) {
        radiance += evaluateStripLight(in.worldPosition, N, V, albedo, metallic, roughness, F0, strips[i]);
    }

    // Suspended Pendants
    int pendantCount = int(frame.auxCounts.x);
    for (int i = 0; i < pendantCount; ++i) {
        radiance += evaluatePendantLight(in.worldPosition, N, V, albedo, metallic, roughness, F0, pendants[i]);
    }

    // Local Emissive Fixture Emitters (casts visible radiance onto nearby surrounding surfaces)
    int emitterCount = int(frame.auxCounts.y);
    for (int i = 0; i < emitterCount; ++i) {
        radiance += evaluateEmissiveEmitter(in.worldPosition, N, V, albedo, metallic, roughness, F0, emissiveEmitters[i]);
    }

    // Self-Emission
    radiance += mat.emissionColorAndNits.rgb * mat.emissionColorAndNits.w;

    return float4(sanitizeFinite(radiance, 60000.0f), 1.0f);
}

// MARK: - HDRI Skybox Backdrop

vertex ArchVizFullscreenOut archviz_skybox_vertex(uint vertexID [[vertex_id]]) {
    float2 pos[3] = { float2(-1.0f, -1.0f), float2(3.0f, -1.0f), float2(-1.0f, 3.0f) };
    float2 uv[3]  = { float2(0.0f, 1.0f),   float2(2.0f, 1.0f),  float2(0.0f, -1.0f) };
    ArchVizFullscreenOut out;
    out.position = float4(pos[vertexID], 1.0f, 1.0f);
    out.uv = uv[vertexID];
    return out;
}

fragment float4 archviz_skybox_fragment(
    ArchVizFullscreenOut in [[stage_in]],
    constant ArchVizGPUFrameUniforms& frame [[buffer(1)]],
    texture2d<float> envEquirect [[texture(0)]],
    sampler envSampler [[sampler(0)]]
) {
    float2 ndc = float2(in.uv.x * 2.0f - 1.0f, 1.0f - in.uv.y * 2.0f);
    float4 worldFar = frame.invViewProjection * float4(ndc, 1.0f, 1.0f);
    float3 worldPos = worldFar.xyz / max(abs(worldFar.w), 1e-6f);
    float3 dir = normalize(worldPos - frame.cameraPosition.xyz);
    float2 envUV = directionToEquirectUV(dir, frame.environmentParams.y);
    float3 sky = sanitizeFinite(envEquirect.sample(envSampler, envUV).rgb, 80.0f) * frame.environmentParams.x;
    return float4(sky, 1.0f);
}

// MARK: - Transmissive Glass Pass (Clear & Frosted Refraction + Fresnel Reflection)

fragment float4 archviz_transmission_fragment(
    ArchVizPBRVertexOut in [[stage_in]],
    constant ArchVizGPUFrameUniforms& frame [[buffer(1)]],
    constant ArchVizGPUMaterialUniforms& mat [[buffer(2)]],
    const device ArchVizGPUTrofferLight* troffers [[buffer(3)]],
    const device ArchVizGPUStripLight* strips [[buffer(4)]],
    const device ArchVizGPUPendantLight* pendants [[buffer(5)]],
    const device ArchVizGPUEmissiveEmitter* emissiveEmitters [[buffer(6)]],
    texture2d<float> albedoMap [[texture(0)]],
    texture2d<float> normalMap [[texture(1)]],
    texture2d<float> roughnessMap [[texture(2)]],
    texture2d<float> envIrradiance [[texture(3)]],
    texture2d<float> envPrefilter [[texture(4)]],
    depth2d<float> sunShadowMap [[texture(5)]],
    depth2d_array<float> trofferShadowMaps [[texture(6)]],
    texture2d<float> backgroundHDR [[texture(7)]],
    sampler surfaceSampler [[sampler(0)]],
    sampler envSampler [[sampler(1)]],
    sampler shadowSampler [[sampler(2)]],
    sampler clampMipSampler [[sampler(3)]]
) {
    float2 uv = in.uv0Meters * mat.uvScaleAndFlags.xy;
    float3 sampledAlbedo = (mat.uvScaleAndFlags.z > 0.5f)
        ? albedoMap.sample(surfaceSampler, uv).rgb
        : float3(1.0f);
    float3 tint = sampledAlbedo * mat.baseColorTintAndOpacity.rgb;

    float transmissionAmount = clamp(mat.transmissionParams.x, 0.0f, 1.0f);
    float ior = clamp(mat.transmissionParams.y, 1.0f, 3.0f);
    float transRoughness = clamp(mat.transmissionParams.z, 0.0f, 1.0f);
    float surfRoughness = clamp(max(mat.pbrFactors.x, transRoughness), 0.03f, 1.0f);

    float3 N = normalize(in.worldNormal);
    float3 V = normalize(frame.cameraPosition.xyz - in.worldPosition);
    if (dot(N, V) < 0.0f) {
        N = -N;
    }

    float nDotV = max(dot(N, V), 1e-4f);
    float r0 = (ior - 1.0f) / (ior + 1.0f);
    float3 F0 = float3(r0 * r0);
    float3 F = fresnelSchlickRoughness(nDotV, F0, surfRoughness);

    // Screen-space Snell refraction through the opaque+skybox HDR backdrop
    float2 screenUV = in.clipPosition.xy / max(frame.viewportAndCounts.xy, float2(1.0f));
    float3 viewN = normalize((frame.viewMatrix * float4(N, 0.0f)).xyz);
    float iorOffsetScale = (ior - 1.0f) * 0.025f;
    float2 refractedUV = clamp(screenUV - viewN.xy * iorOffsetScale, float2(0.002f), float2(0.998f));

    float bgMaxMip = max(float(backgroundHDR.get_num_mip_levels()) - 1.0f, 0.0f);
    float blurLOD = transRoughness * min(bgMaxMip, 5.5f);
    float3 refractedBg = sanitizeFinite(backgroundHDR.sample(clampMipSampler, refractedUV, level(blurLOD)).rgb, 60000.0f);

    // Subtle frosted scatter for frosted glass (roughness > 0.05)
    if (transRoughness > 0.05f) {
        float2 spread = float2(transRoughness * 0.014f);
        float3 b1 = sanitizeFinite(backgroundHDR.sample(clampMipSampler, clamp(refractedUV + float2(spread.x, 0.0f), float2(0.002f), float2(0.998f)), level(blurLOD)).rgb, 60000.0f);
        float3 b2 = sanitizeFinite(backgroundHDR.sample(clampMipSampler, clamp(refractedUV - float2(spread.x, 0.0f), float2(0.002f), float2(0.998f)), level(blurLOD)).rgb, 60000.0f);
        float3 b3 = sanitizeFinite(backgroundHDR.sample(clampMipSampler, clamp(refractedUV + float2(0.0f, spread.y), float2(0.002f), float2(0.998f)), level(blurLOD)).rgb, 60000.0f);
        float3 b4 = sanitizeFinite(backgroundHDR.sample(clampMipSampler, clamp(refractedUV - float2(0.0f, spread.y), float2(0.002f), float2(0.998f)), level(blurLOD)).rgb, 60000.0f);
        refractedBg = (refractedBg * 2.0f + b1 + b2 + b3 + b4) / 6.0f;
    }

    // Specular environment reflection
    float envIntensity = frame.environmentParams.x;
    float envRotation = frame.environmentParams.y;
    float3 R = reflect(-V, N);
    float2 refUV = directionToEquirectUV(R, envRotation);
    float envMaxMip = max(float(envPrefilter.get_num_mip_levels()) - 1.0f, 0.0f);
    float3 envRefl = sanitizeFinite(envPrefilter.sample(envSampler, refUV, level(surfRoughness * envMaxMip)).rgb, 120.0f) * envIntensity;

    // Direct specular glints from sun + troffers
    float3 directSpec = float3(0.0f);
    if (frame.sunDirectionAndEnabled.w > 0.5f) {
        float3 L = normalize(frame.sunDirectionAndEnabled.xyz);
        directSpec += evaluateDirectBRDF(N, V, L, float3(0.0f), 0.0f, surfRoughness, F0)
            * frame.sunColorAndIntensity.rgb * frame.sunColorAndIntensity.w;
    }
    int trofferCount = int(frame.viewportAndCounts.z);
    for (int i = 0; i < trofferCount; ++i) {
        directSpec += evaluateTrofferAreaLight(
            in.worldPosition, N, V, float3(0.0f), 0.0f, surfRoughness, F0,
            troffers[i], trofferShadowMaps, shadowSampler
        );
    }

    // Diffuse fallback for non-transmissive fraction (1 - transmissionAmount)
    float2 irrUV = directionToEquirectUV(N, envRotation);
    float3 diffuseFallback = sanitizeFinite(envIrradiance.sample(envSampler, irrUV).rgb, 80.0f) * envIntensity * tint;

    float3 transmitted = refractedBg * tint;
    float3 bodyColor = mix(diffuseFallback, transmitted, transmissionAmount);
    float3 finalColor = (float3(1.0f) - F) * bodyColor + F * envRefl + directSpec + mat.emissionColorAndNits.rgb * mat.emissionColorAndNits.w;

    return float4(sanitizeFinite(finalColor, 60000.0f), 1.0f);
}

// MARK: - Emissive HDR Bloom Compute Kernels

kernel void archviz_bloom_extract(
    texture2d<float, access::sample> hdrInput [[texture(0)]],
    texture2d<float, access::write> bloomOutput [[texture(1)]],
    sampler linearSampler [[sampler(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = bloomOutput.get_width();
    uint height = bloomOutput.get_height();
    if (gid.x >= width || gid.y >= height) return;

    float2 uv = (float2(gid) + 0.5f) / float2(width, height);
    float3 c = sanitizeFinite(hdrInput.sample(linearSampler, uv, level(0.0f)).rgb, 60000.0f);
    float lum = dot(c, float3(0.2126f, 0.7152f, 0.0722f));
    float threshold = 1.6f;
    float soft = max(lum - threshold, 0.0f);
    float3 bright = (lum > 1e-4f) ? (c * (soft / lum)) : float3(0.0f);
    bloomOutput.write(float4(sanitizeFinite(bright, 250.0f), 1.0f), gid);
}

kernel void archviz_bloom_blur_h(
    texture2d<float, access::sample> srcTex [[texture(0)]],
    texture2d<float, access::write> dstTex [[texture(1)]],
    sampler linearSampler [[sampler(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = dstTex.get_width();
    uint height = dstTex.get_height();
    if (gid.x >= width || gid.y >= height) return;

    float2 texel = 1.0f / float2(width, height);
    float2 uv = (float2(gid) + 0.5f) * texel;
    const float weights[5] = { 0.227027f, 0.1945946f, 0.1216216f, 0.054054f, 0.016216f };
    float3 accum = sanitizeFinite(srcTex.sample(linearSampler, uv, level(0.0f)).rgb, 250.0f) * weights[0];
    for (int i = 1; i < 5; ++i) {
        float2 off = float2(float(i) * 1.6f * texel.x, 0.0f);
        accum += sanitizeFinite(srcTex.sample(linearSampler, clamp(uv + off, float2(0.001f), float2(0.999f)), level(0.0f)).rgb, 250.0f) * weights[i];
        accum += sanitizeFinite(srcTex.sample(linearSampler, clamp(uv - off, float2(0.001f), float2(0.999f)), level(0.0f)).rgb, 250.0f) * weights[i];
    }
    dstTex.write(float4(sanitizeFinite(accum, 250.0f), 1.0f), gid);
}

kernel void archviz_bloom_blur_v(
    texture2d<float, access::sample> srcTex [[texture(0)]],
    texture2d<float, access::write> dstTex [[texture(1)]],
    sampler linearSampler [[sampler(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint width = dstTex.get_width();
    uint height = dstTex.get_height();
    if (gid.x >= width || gid.y >= height) return;

    float2 texel = 1.0f / float2(width, height);
    float2 uv = (float2(gid) + 0.5f) * texel;
    const float weights[5] = { 0.227027f, 0.1945946f, 0.1216216f, 0.054054f, 0.016216f };
    float3 accum = sanitizeFinite(srcTex.sample(linearSampler, uv, level(0.0f)).rgb, 250.0f) * weights[0];
    for (int i = 1; i < 5; ++i) {
        float2 off = float2(0.0f, float(i) * 1.6f * texel.y);
        accum += sanitizeFinite(srcTex.sample(linearSampler, clamp(uv + off, float2(0.001f), float2(0.999f)), level(0.0f)).rgb, 250.0f) * weights[i];
        accum += sanitizeFinite(srcTex.sample(linearSampler, clamp(uv - off, float2(0.001f), float2(0.999f)), level(0.0f)).rgb, 250.0f) * weights[i];
    }
    dstTex.write(float4(sanitizeFinite(accum, 250.0f), 1.0f), gid);
}

// MARK: - Capture Ghost Underlay Pass

vertex ArchVizGhostVertexOut archviz_ghost_vertex(
    const device ArchVizGPUGhostVertex* vertices [[buffer(0)]],
    constant ArchVizGPUFrameUniforms& frame [[buffer(1)]],
    uint vertexID [[vertex_id]]
) {
    ArchVizGPUGhostVertex v = vertices[vertexID];
    ArchVizGhostVertexOut out;
    out.clipPosition = frame.viewProjection * float4(v.position.xyz, 1.0f);
    out.worldNormal = normalize(v.normal.xyz);
    out.linearColor = v.color.rgb;
    return out;
}

fragment float4 archviz_ghost_fragment(
    ArchVizGhostVertexOut in [[stage_in]],
    constant ArchVizGPUFrameUniforms& frame [[buffer(1)]]
) {
    float3 lightDir = normalize(float3(0.35f, 0.85f, 0.40f));
    float shade = 0.72f + 0.28f * abs(dot(normalize(in.worldNormal), lightDir));
    float3 color = sanitizeFinite(in.linearColor * shade, 10.0f);
    float opacity = clamp(frame.ghostParams.x, 0.0f, 1.0f);
    return float4(color, opacity);
}

// MARK: - AgX / ACES Filmic Tone Mapping Pass

static inline float3 agxDefaultContrastApprox(float3 x) {
    float3 x2 = x * x;
    float3 x4 = x2 * x2;
    return + 15.5f     * x4 * x2
           - 40.14f    * x4 * x
           + 31.96f    * x4
           - 6.868f    * x2 * x
           + 0.4298f   * x2
           + 0.1191f   * x
           - 0.00232f;
}

static inline float3 toneMapAgX(float3 val) {
    const float3x3 agxMat = float3x3(
        float3(0.842479062253094f, 0.0423282422610123f, 0.0423756549057051f),
        float3(0.0784335999999992f, 0.878468636469772f, 0.0784336f),
        float3(0.0792237451477643f, 0.0791661274605434f, 0.879142973793104f)
    );
    const float3x3 agxMatInv = float3x3(
        float3(1.19687900512017f, -0.0528968517574562f, -0.0529716355144438f),
        float3(-0.0980208811401368f, 1.15190312990417f, -0.0980434501171241f),
        float3(-0.0990297440797205f, -0.0989611768448433f, 1.15107367264116f)
    );
    const float minEv = -12.47393f;
    const float maxEv = 4.026069f;

    float3 v = agxMat * max(val, float3(1e-6f));
    v = clamp(log2(max(v, float3(1e-6f))), float3(minEv), float3(maxEv));
    v = (v - minEv) / (maxEv - minEv);
    v = agxDefaultContrastApprox(v);
    v = agxMatInv * v;
    // AgX curve outputs display-encoded [0,1]; convert back to linear for hardware bgra8Unorm_srgb encode.
    v = clamp(v, float3(0.0f), float3(1.0f));
    return pow(v, float3(2.2f));
}

static inline float3 toneMapACES(float3 color) {
    const float3x3 acesInput = float3x3(
        float3(0.59719f, 0.07600f, 0.02840f),
        float3(0.35458f, 0.90834f, 0.13383f),
        float3(0.04823f, 0.01566f, 0.83777f)
    );
    const float3x3 acesOutput = float3x3(
        float3(1.60475f, -0.10208f, -0.00327f),
        float3(-0.53108f, 1.10813f, -0.07276f),
        float3(-0.07367f, -0.00605f, 1.07602f)
    );
    float3 v = acesInput * max(color, float3(0.0f));
    float3 a = v * (v + 0.0245786f) - 0.000090537f;
    float3 b = v * (0.983729f * v + 0.4329510f) + 0.238081f;
    v = acesOutput * (a / max(b, float3(1e-6f)));
    return clamp(v, float3(0.0f), float3(1.0f));
}

vertex ArchVizFullscreenOut archviz_tonemap_vertex(uint vertexID [[vertex_id]]) {
    float2 pos[3] = { float2(-1.0f, -1.0f), float2(3.0f, -1.0f), float2(-1.0f, 3.0f) };
    float2 uv[3]  = { float2(0.0f, 1.0f),   float2(2.0f, 1.0f),  float2(0.0f, -1.0f) };
    ArchVizFullscreenOut out;
    out.position = float4(pos[vertexID], 0.0f, 1.0f);
    out.uv = uv[vertexID];
    return out;
}

fragment float4 archviz_tonemap_fragment(
    ArchVizFullscreenOut in [[stage_in]],
    constant ArchVizGPUFrameUniforms& frame [[buffer(1)]],
    texture2d<float> hdrColor [[texture(0)]],
    texture2d<float> bloomColor [[texture(1)]],
    sampler clampSampler [[sampler(0)]]
) {
    float3 hdr = sanitizeFinite(hdrColor.sample(clampSampler, in.uv).rgb, 60000.0f);
    float3 bloom = sanitizeFinite(bloomColor.sample(clampSampler, in.uv).rgb, 250.0f);
    float3 combined = (hdr + bloom * frame.environmentParams.w) * frame.cameraPosition.w;

    int mode = int(round(frame.environmentParams.z));
    float3 mapped;
    if (mode == 0) {
        mapped = toneMapAgX(combined);
    } else if (mode == 1) {
        mapped = toneMapACES(combined);
    } else {
        mapped = clamp(combined, float3(0.0f), float3(1.0f));
    }
    return float4(sanitizeFinite(mapped, 1.0f), 1.0f);
}
