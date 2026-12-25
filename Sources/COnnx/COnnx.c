#include "COnnx.h"
#include "onnxruntime_c_api.h"
#include <dlfcn.h>
#include <malloc/malloc.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct COnnxModel {
    const OrtApi *api;
    OrtEnv *env;
    OrtSession *session;
    OrtMemoryInfo *memory;
    char *input;
    char *output;
};

static int failed(const OrtApi *api, OrtStatus *status, char *error, int size) {
    if (!status) return 0;
    snprintf(error, size, "%s", api->GetErrorMessage(status));
    api->ReleaseStatus(status);
    return 1;
}

COnnxModel *conx_open(const char *library, const char *path, char *error, int size) {
    void *handle = dlopen(library, RTLD_NOW | RTLD_LOCAL);
    const OrtApiBase *(*base)(void) = handle ? (const OrtApiBase *(*)(void))dlsym(handle, "OrtGetApiBase") : NULL;
    if (!base) { const char *e = dlerror(); snprintf(error, size, "%s", e ? e : "OrtGetApiBase tidak ditemukan"); return NULL; }
    const OrtApi *api = base()->GetApi(ORT_API_VERSION);
    if (!api) { snprintf(error, size, "Versi ONNX Runtime tidak cocok"); return NULL; }

    COnnxModel *m = calloc(1, sizeof(COnnxModel));
    OrtSessionOptions *options = NULL;
    OrtAllocator *allocator = NULL;
    m->api = api;
    int bad = failed(api, api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "SnapCraft", &m->env), error, size)
        || failed(api, api->DisableTelemetryEvents(m->env), error, size)
        || failed(api, api->CreateSessionOptions(&options), error, size)
        // Tanpa arena: memori langsung kembali ke sistem setelah OCR selesai.
        || failed(api, api->DisableCpuMemArena(options), error, size)
        || failed(api, api->DisableMemPattern(options), error, size)
        || failed(api, api->CreateSession(m->env, path, options, &m->session), error, size)
        || failed(api, api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &m->memory), error, size)
        || failed(api, api->GetAllocatorWithDefaultOptions(&allocator), error, size)
        || failed(api, api->SessionGetInputName(m->session, 0, allocator, &m->input), error, size)
        || failed(api, api->SessionGetOutputName(m->session, 0, allocator, &m->output), error, size);
    if (options) api->ReleaseSessionOptions(options);
    if (bad) { conx_close(m); return NULL; }
    return m;
}

void conx_close(COnnxModel *m) {
    if (!m) return;
    OrtAllocator *allocator = NULL;
    OrtStatus *status = m->api->GetAllocatorWithDefaultOptions(&allocator);
    if (status) m->api->ReleaseStatus(status);
    if (allocator && m->input) allocator->Free(allocator, m->input);
    if (allocator && m->output) allocator->Free(allocator, m->output);
    if (m->memory) m->api->ReleaseMemoryInfo(m->memory);
    if (m->session) m->api->ReleaseSession(m->session);
    if (m->env) m->api->ReleaseEnv(m->env);
    free(m);
    // Tanpa ini malloc menahan ratusan MB bekas pakai.
    malloc_zone_pressure_relief(NULL, 0);
}

int conx_run(COnnxModel *m, float *input, const int64_t *inputShape, int inputRank,
             float **output, int64_t *shape, int *rank, char *error, int size) {
    const OrtApi *api = m->api;
    OrtValue *in = NULL, *out = NULL;
    OrtTensorTypeAndShapeInfo *info = NULL;
    ONNXTensorElementDataType type = ONNX_TENSOR_ELEMENT_DATA_TYPE_UNDEFINED;
    size_t count = 1, dims = 0;
    float *data = NULL;
    for (int i = 0; i < inputRank; i++) count *= (size_t)inputShape[i];
    const char *inputs[] = { m->input }, *outputs[] = { m->output };
    int bad = failed(api, api->CreateTensorWithDataAsOrtValue(m->memory, input, count * sizeof(float), inputShape, inputRank,
                                                              ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &in), error, size)
        || failed(api, api->Run(m->session, NULL, inputs, (const OrtValue *const *)&in, 1, outputs, 1, &out), error, size)
        || failed(api, api->GetTensorTypeAndShape(out, &info), error, size)
        || failed(api, api->GetTensorElementType(info, &type), error, size)
        || failed(api, api->GetDimensionsCount(info, &dims), error, size)
        || failed(api, api->GetTensorShapeElementCount(info, &count), error, size);
    if (!bad && (dims > 4 || type != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT)) { snprintf(error, size, "Bentuk hasil model tidak dikenal"); bad = 1; }
    bad = bad || failed(api, api->GetDimensions(info, shape, dims), error, size)
        || failed(api, api->GetTensorMutableData(out, (void **)&data), error, size);
    if (!bad) {
        *rank = (int)dims;
        *output = malloc(count * sizeof(float));
        if (*output) memcpy(*output, data, count * sizeof(float));
        else { snprintf(error, size, "Memori tidak cukup"); bad = 1; }
    }
    if (info) api->ReleaseTensorTypeAndShapeInfo(info);
    if (out) api->ReleaseValue(out);
    if (in) api->ReleaseValue(in);
    return bad;
}
