#include "MultiObjectHarness.h"
#include "../utils/MemoryUtils.h"
#include "../utils/QtEncoding.h"
#include <QFileInfo>
#include <cmath>
#include <sstream>
#include <malloc.h>

namespace {

int safeMoPoolPrepare(int (*fn)(const double*, int, const int*, int, int, double),
                      const double* d, int nd, const int* iv, int ni,
                      int objectCount, double dt, unsigned long* outSeh) {
    __try {
        if (outSeh) *outSeh = 0;
        return fn(d, nd, iv, ni, objectCount, dt);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        if (outSeh) *outSeh = c;
        return -32000;
    }
}

void* safeMoPoolCreate(void* (*fn)(int), int objectId, unsigned long* outSeh) {
    __try {
        if (outSeh) *outSeh = 0;
        return fn(objectId);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        if (outSeh) *outSeh = c;
        return nullptr;
    }
}

void* safeMoPoolCreateEx(void* (*fn)(int, unsigned long*), int objectId, unsigned long* outSeh) {
    __try {
        if (outSeh) *outSeh = 0;
        return fn(objectId, outSeh);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        if (outSeh) *outSeh = c;
        return nullptr;
    }
}

int safeMoPoolInit(int (*fn)(void*, int, unsigned long*), void* object, int objectId,
                   unsigned long* outSeh) {
    __try {
        if (outSeh) *outSeh = 0;
        return fn(object, objectId, outSeh);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        if (outSeh) *outSeh = c;
        return -32000;
    }
}

int safeMoPoolStep(int (*fn)(void*, int, int, double*, double*, unsigned long*),
                   void* object, int objectId, int stepIndex,
                   double* outLat, double* outLon, unsigned long* outSeh) {
    __try {
        if (outSeh) *outSeh = 0;
        return fn(object, objectId, stepIndex, outLat, outLon, outSeh);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        if (outSeh) *outSeh = c;
        return -32000;
    }
}

void safeMoPoolDestroy(void (*fn)(void*, int, unsigned long*), void* object, int objectId,
                       unsigned long* outSeh) {
    __try {
        if (outSeh) *outSeh = 0;
        fn(object, objectId, outSeh);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        if (outSeh) *outSeh = c;
    }
}

typedef int (*RunRaw)(const double*, int, const int*, int,
                      int, int, double, double, int, unsigned int);
typedef int (*GetResultRaw)(int, int*, int*, int*, unsigned long*,
                            int*, double*, const char**, int*, int*);
typedef int (*GetTrackRaw)(int, int, int, double*, double*);
typedef double (*GetMetricRaw)();

int safeRun(RunRaw fn, const double* doubles, int doubleCount,
            const int* ints, int intCount, const MultiObjectTestConfig& config,
            DWORD* exceptionCode) {
    __try {
        if (exceptionCode) *exceptionCode = 0;
        return fn(doubles, doubleCount, ints, intCount,
                  config.objectCount, config.stepCount, config.stepDt,
                  config.tolerance, static_cast<int>(config.schedule),
                  config.randomSeed);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        if (exceptionCode) *exceptionCode = c;
        return -1;
    }
}

int safeGetResult(GetResultRaw fn, int objectId, int* baselineRc,
                  int* interleavedRc, int* exception, unsigned long* exceptionCode,
                  int* faultStep, double* deviation, const char** detail,
                  int* baselineCount, int* interleavedCount) {
    __try {
        return fn(objectId, baselineRc, interleavedRc, exception, exceptionCode,
                  faultStep, deviation, detail, baselineCount, interleavedCount);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return 0;
    }
}

int safeGetTrack(GetTrackRaw fn, int objectId, int baseline, int pointIndex,
                 double* latitude, double* longitude) {
    __try {
        return fn(objectId, baseline, pointIndex, latitude, longitude);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return 0;
    }
}

double safeGetMetric(GetMetricRaw fn) {
    __try {
        return fn();
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return 0.0;
    }
}

} // namespace

MultiObjectHarness::MultiObjectHarness() = default;
MultiObjectHarness::~MultiObjectHarness() { Unload(); }

CompileResult MultiObjectHarness::CompileUserPool(const UserHarnessConfig& config) {
    Unload();
    UserCodeHarness compiler;
    CompileResult result = compiler.Compile(config);
    if (!result.success) return result;

    m_searchDirs = config.libPaths;
    for (const auto& lib : config.linkLibs) {
        const QString directory = QFileInfo(qUtf8(lib)).absolutePath();
        if (!directory.isEmpty()) m_searchDirs.push_back(qToUtf8(directory));
    }

    std::string error;
    if (!LoadCompiledDll(result.dllPath, error)) {
        result.success = false;
        result.log += error;
        return result;
    }
    SetEnabledRandomVars(config.randomVars);
    return result;
}

bool MultiObjectHarness::LoadCompiledDll(const std::string& path, std::string& error) {
    Unload();
    std::string loadError;
    // 加载私有副本且从不卸载：既保证每次都是全新的模块状态，又不会执行被测模块的 DETACH。
    // 路径规范化与 SetDllDirectoryW 均在 SehHelper 内受全局互斥锁保护。
    m_hModule = LoadPrivateModuleCopy(path, std::string(), nullptr, &loadError, m_searchDirs);
    if (!m_hModule) {
        error = "ERROR: 无法加载多对象 Harness DLL：" + loadError
              + "（请确认 models/ 下的第三方 .dll 可被找到，或已复制到 Harness 输出目录）\n";
        return false;
    }
    m_pfnRun = reinterpret_cast<FnRunMultiObject>(
        GetProcAddress(m_hModule, "RunInterleavedMultiObjectTest"));
    m_pfnGetResult = reinterpret_cast<FnGetObjectResult>(
        GetProcAddress(m_hModule, "GetMultiObjectResult"));
    m_pfnGetTrackPoint = reinterpret_cast<FnGetTrackPoint>(
        GetProcAddress(m_hModule, "GetMultiObjectTrackPoint"));
    m_pfnGetMaxFrameMs = reinterpret_cast<FnGetMetric>(
        GetProcAddress(m_hModule, "GetMultiObjectMaxFrameMs"));
    if (!m_pfnRun || !m_pfnGetResult || !m_pfnGetTrackPoint || !m_pfnGetMaxFrameMs) {
        error = "ERROR: 多对象 Harness 缺少必需导出接口\n";
        Unload();
        return false;
    }
    m_pfnMoPoolPrepare = reinterpret_cast<FnMoPoolPrepare>(
        GetProcAddress(m_hModule, "MoPool_Prepare"));
    m_pfnMoPoolCreateEx = reinterpret_cast<FnMoPoolCreateEx>(
        GetProcAddress(m_hModule, "MoPool_CreateEx"));
    m_pfnMoPoolCreate = reinterpret_cast<FnMoPoolCreate>(
        GetProcAddress(m_hModule, "MoPool_Create"));
    m_pfnMoPoolInit = reinterpret_cast<FnMoPoolInit>(
        GetProcAddress(m_hModule, "MoPool_Init"));
    m_pfnMoPoolStep = reinterpret_cast<FnMoPoolStep>(
        GetProcAddress(m_hModule, "MoPool_Step"));
    m_pfnMoPoolDestroy = reinterpret_cast<FnMoPoolDestroy>(
        GetProcAddress(m_hModule, "MoPool_Destroy"));
    m_dllPath = path;
    return true;
}

void MultiObjectHarness::Unload() {
    // 不调用 FreeLibrary：被测模块的 DETACH 可能死循环并永久占用装载锁（详见 LoadPrivateModuleCopy 注释）。
    m_hModule = NULL;
    m_pfnRun = nullptr;
    m_pfnGetResult = nullptr;
    m_pfnGetTrackPoint = nullptr;
    m_pfnGetMaxFrameMs = nullptr;
    m_pfnMoPoolPrepare = nullptr;
    m_pfnMoPoolCreate = nullptr;
    m_pfnMoPoolCreateEx = nullptr;
    m_pfnMoPoolInit = nullptr;
    m_pfnMoPoolStep = nullptr;
    m_pfnMoPoolDestroy = nullptr;
    m_dllPath.clear();
    m_sessionValues = RandomValueBlob();
    m_sessionObjectCount = 0;
    m_sessionDt = 0.02;
    m_searchDirs.clear();
}

void MultiObjectHarness::SetEnabledRandomVars(const std::vector<RandomVarDef>& vars) {
    m_enabledVars.clear();
    for (const auto& variable : vars)
        if (variable.enabled && !variable.name.empty())
            m_enabledVars.push_back(variable);
}

RandomValueBlob MultiObjectHarness::Sample(uint32_t seed, int objectCount) const {
    return UserCodeHarness::SampleVars(m_enabledVars, seed, objectCount);
}

bool MultiObjectHarness::Run(const MultiObjectTestConfig& config,
                             const RandomValueBlob& values,
                             MultiObjectTestReport& report,
                             std::string& error) const {
    if (!IsLoaded()) {
        error = "多对象 Harness 尚未编译或加载";
        return false;
    }
    const ProcessMemoryStats before = MemoryUtils::GetCurrentProcessMemory();
    DWORD exceptionCode = 0;
    const int returnCode = safeRun(
        reinterpret_cast<RunRaw>(m_pfnRun),
        values.doubles.empty() ? nullptr : values.doubles.data(),
        static_cast<int>(values.doubles.size()),
        values.ints.empty() ? nullptr : values.ints.data(),
        static_cast<int>(values.ints.size()), config, &exceptionCode);
    const ProcessMemoryStats after = MemoryUtils::GetCurrentProcessMemory();
    if (exceptionCode != 0 || returnCode != 0) {
        std::ostringstream stream;
        stream << "多对象 Harness 执行失败，返回码=" << returnCode
               << "，SEH=0x" << std::hex << exceptionCode;
        error = stream.str();
        return false;
    }

    report = MultiObjectTestReport();
    report.objectCount = config.objectCount;
    report.stepCount = config.stepCount;
    report.tolerance = config.tolerance;
    report.maxFrameTimeMs = safeGetMetric(
        reinterpret_cast<GetMetricRaw>(m_pfnGetMaxFrameMs));
    report.memoryDeltaMB = MemoryUtils::BytesToMB(after.workingSetBytes)
                         - MemoryUtils::BytesToMB(before.workingSetBytes);
    for (int objectId = 0; objectId < config.objectCount; ++objectId) {
        MultiObjectResult result;
        result.objectId = objectId;
        int exception = 0, baselineCount = 0, interleavedCount = 0;
        const char* detail = nullptr;
        if (!safeGetResult(
                reinterpret_cast<GetResultRaw>(m_pfnGetResult), objectId,
                &result.baselineReturnCode, &result.interleavedReturnCode,
                &exception, &result.exceptionCode, &result.faultStep,
                &result.maxPositionDeviation, &detail,
                &baselineCount, &interleavedCount)) continue;
        result.exceptionOccurred = exception != 0;
        result.detail = detail ? detail : "";
        for (int i = 0; i < baselineCount; ++i) {
            TrajectorySample sample;
            if (safeGetTrack(reinterpret_cast<GetTrackRaw>(m_pfnGetTrackPoint),
                             objectId, 1, i, &sample.lat, &sample.lon))
                result.baselineTrajectory.push_back(sample);
        }
        for (int i = 0; i < interleavedCount; ++i) {
            TrajectorySample sample;
            if (safeGetTrack(reinterpret_cast<GetTrackRaw>(m_pfnGetTrackPoint),
                             objectId, 0, i, &sample.lat, &sample.lon))
                result.interleavedTrajectory.push_back(sample);
        }
        report.objectResults.push_back(result);
    }
    return true;
}

bool MultiObjectHarness::SupportsObjectSession() const {
    if (!IsLoaded()) return false;
    return m_pfnMoPoolPrepare && m_pfnMoPoolCreate && m_pfnMoPoolInit
        && m_pfnMoPoolStep && m_pfnMoPoolDestroy;
}

bool MultiObjectHarness::PrepareObjectSession(const RandomValueBlob& values,
                                              int objectCount, double dt,
                                              std::string& error) {
    if (!SupportsObjectSession()) {
        error = "当前多对象 Harness 不支持对象级调度，请重新编译多对象 Harness（需 MoPool_* 导出）";
        return false;
    }
    if (objectCount < 1 || !std::isfinite(dt) || dt <= 0.0) {
        error = "对象数与 dt 必须大于 0";
        return false;
    }
    m_sessionValues = values;
    m_sessionObjectCount = objectCount;
    m_sessionDt = dt;
    unsigned long seh = 0;
    const int rc = safeMoPoolPrepare(
        m_pfnMoPoolPrepare,
        values.doubles.empty() ? nullptr : values.doubles.data(),
        static_cast<int>(values.doubles.size()),
        values.ints.empty() ? nullptr : values.ints.data(),
        static_cast<int>(values.ints.size()),
        objectCount, dt, &seh);
    if (rc != 0 || seh != 0) {
        error = seh != 0
            ? ("MoPool_Prepare 发生 SEH 异常: " + SehCodeToString(seh))
            : ("MoPool_Prepare 失败，返回码=" + std::to_string(rc));
        return false;
    }
    error.clear();
    return true;
}

void* MultiObjectHarness::CreateLiveObject(int objectId, unsigned long* exceptionCode) const {
    if (exceptionCode) *exceptionCode = 0;
    if (objectId < 0 || objectId >= m_sessionObjectCount) return nullptr;
    unsigned long seh = 0;
    void* obj = m_pfnMoPoolCreateEx
        ? safeMoPoolCreateEx(m_pfnMoPoolCreateEx, objectId, &seh)
        : safeMoPoolCreate(m_pfnMoPoolCreate, objectId, &seh);
    if (exceptionCode) *exceptionCode = seh;
    return obj;
}

int MultiObjectHarness::InitLiveObject(void* object, int objectId,
                                       unsigned long* exceptionCode) const {
    if (exceptionCode) *exceptionCode = 0;
    if (!object) return -1;
    unsigned long seh = 0;
    const int rc = safeMoPoolInit(m_pfnMoPoolInit, object, objectId, &seh);
    if (exceptionCode) *exceptionCode = seh;
    return rc;
}

int MultiObjectHarness::StepLiveObject(void* object, int objectId, int stepIndex,
                                       double* outLat, double* outLon,
                                       unsigned long* exceptionCode) const {
    if (exceptionCode) *exceptionCode = 0;
    if (!object || !outLat || !outLon) return -1;
    unsigned long seh = 0;
    const int rc = safeMoPoolStep(m_pfnMoPoolStep, object, objectId, stepIndex, outLat, outLon, &seh);
    if (exceptionCode) *exceptionCode = seh;
    return rc;
}

void MultiObjectHarness::DestroyLiveObject(void* object, int objectId,
                                           unsigned long* exceptionCode) const {
    if (exceptionCode) *exceptionCode = 0;
    if (!object) return;
    unsigned long seh = 0;
    safeMoPoolDestroy(m_pfnMoPoolDestroy, object, objectId, &seh);
    if (exceptionCode) *exceptionCode = seh;
}
