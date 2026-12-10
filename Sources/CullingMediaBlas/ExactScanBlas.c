#include "CullingExactScanBlas.h"
#include <Accelerate/Accelerate.h>

void culling_exact_scan_sgemv(
    int blockCount,
    int dimension,
    const float *matrixRowMajor,
    int matrixLeadingDimension,
    const float *query,
    float *scores
) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    cblas_sgemv(
        CblasRowMajor,
        CblasNoTrans,
        blockCount,
        dimension,
        1.0f,
        matrixRowMajor,
        matrixLeadingDimension,
        query,
        1,
        0.0f,
        scores,
        1
    );
#pragma clang diagnostic pop
}