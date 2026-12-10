#ifndef CULLING_EXACT_SCAN_BLAS_H
#define CULLING_EXACT_SCAN_BLAS_H

void culling_exact_scan_sgemv(
    int blockCount,
    int dimension,
    const float *matrixRowMajor,
    int matrixLeadingDimension,
    const float *query,
    float *scores
);

#endif