#pragma once
#include <stdint.h>

// Pembungkus kecil ONNX Runtime. Library dimuat saat dibutuhkan, jadi app tetap jalan tanpa OCR ini.
typedef struct COnnxModel COnnxModel;

// Mengembalikan NULL jika gagal; pesan ditulis ke `error`.
COnnxModel *_Nullable conx_open(const char *_Nonnull library, const char *_Nonnull model, char *_Nonnull error, int errorSize);
void conx_close(COnnxModel *_Nullable model);

// Input dan output float32. `output` harus dibebaskan dengan free(). `shape` diisi sampai 4 dimensi. 0 = berhasil.
int conx_run(COnnxModel *_Nonnull model, float *_Nonnull input, const int64_t *_Nonnull inputShape, int inputRank,
             float *_Nullable *_Nonnull output, int64_t *_Nonnull shape, int *_Nonnull rank, char *_Nonnull error, int errorSize);
