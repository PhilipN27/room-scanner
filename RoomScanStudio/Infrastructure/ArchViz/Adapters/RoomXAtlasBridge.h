#ifndef ROOM_XATLAS_BRIDGE_H
#define ROOM_XATLAS_BRIDGE_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum RoomXAtlasStatus {
    RoomXAtlasStatusSuccess = 0,
    RoomXAtlasStatusInvalidInput = 1,
    RoomXAtlasStatusIndexOutOfRange = 2,
    RoomXAtlasStatusInvalidIndexCount = 3,
    RoomXAtlasStatusInvalidFaceVertexCount = 4,
    RoomXAtlasStatusAtlasCreateFailed = 5,
    RoomXAtlasStatusAllocationFailed = 6,
    RoomXAtlasStatusAddMeshFailed = 7,
    RoomXAtlasStatusEmptyOutput = 8,
    RoomXAtlasStatusNonFiniteOutput = 9,
    RoomXAtlasStatusCancelled = 10,
    RoomXAtlasStatusInternalError = 11
} RoomXAtlasStatus;

typedef enum RoomXAtlasFaultInjection {
    RoomXAtlasFaultNone = 0,
    RoomXAtlasFaultAtlasCreateNull = 1,
    RoomXAtlasFaultAddMeshFailure = 2,
    RoomXAtlasFaultOutputAllocationFailure = 3,
    RoomXAtlasFaultEmptyOutput = 4,
    RoomXAtlasFaultNonFiniteOutput = 5,
    RoomXAtlasFaultCancelled = 6,
    RoomXAtlasFaultThrowCppException = 7
} RoomXAtlasFaultInjection;

typedef struct RoomXAtlasOptions {
    uint32_t resolution;
    uint32_t padding;
    float texelsPerUnit;
    uint32_t maxChartSize;
    uint32_t maxIterations;
    float maxCost;
    float normalDeviationWeight;
    float normalSeamWeight;
    bool bilinear;
    bool blockAlign;
    bool bruteForce;
    bool rotateChartsToAxis;
    bool rotateCharts;
} RoomXAtlasOptions;

typedef struct RoomXAtlasOwnedOutput {
    uint32_t atlasWidth;
    uint32_t atlasHeight;
    uint32_t atlasCount;
    uint32_t chartCount;
    uint32_t vertexCount;
    uint32_t indexCount;
    float texelsPerUnit;
    uint32_t *sourceVertexIndices;
    float *uvCoordinates;
    int32_t *chartIndices;
    uint32_t *indices;
} RoomXAtlasOwnedOutput;

RoomXAtlasStatus room_xatlas_parameterize(
    const float *positionsXYZ,
    const float *normalsXYZ,
    uint32_t vertexCount,
    const uint32_t *indices,
    uint32_t indexCount,
    const RoomXAtlasOptions *options,
    RoomXAtlasFaultInjection faultInjection,
    RoomXAtlasOwnedOutput *outResult
);

void room_xatlas_free_output(RoomXAtlasOwnedOutput *output);

#ifdef __cplusplus
}
#endif

#endif /* ROOM_XATLAS_BRIDGE_H */
