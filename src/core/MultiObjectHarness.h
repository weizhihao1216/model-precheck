#ifndef MULTI_OBJECT_HARNESS_H
#define MULTI_OBJECT_HARNESS_H

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <string>
#include <vector>
#include "UserCodeHarness.h"
#include "SingleThreadMultiObjectTester.h"
#include "../utils/SehHelper.h"

class MultiObjectHarness {
public:
    MultiObjectHarness();
    ~MultiObjectHarness();

    CompileResult CompileUserPool(const UserHarnessConfig& config);
    bool LoadCompiledDll(const std::string& path, std::string& error);
    void Unload();
    void SetEnabledRandomVars(const std::vector<RandomVarDef>& vars);
    bool IsLoaded() const {
        return m_hModule != NULL && m_pfnRun != nullptr;
    }
    std::string DllPath() const { return m_dllPath; }
    const std::vector<RandomVarDef>& EnabledVars() const { return m_enabledVars; }
    RandomValueBlob Sample(uint32_t seed, int objectCount = 1) const;

    bool Run(const MultiObjectTestConfig& config, const RandomValueBlob& values,
             MultiObjectTestReport& report, std::string& error) const;

    /// Host-driven object session (for cross-model interleaving).
    /// Requires MoPool_* exports from the unified Harness DLL.
    bool SupportsObjectSession() const;
    bool PrepareObjectSession(const RandomValueBlob& values, int objectCount, double dt,
                              std::string& error);
    void* CreateLiveObject(int objectId, unsigned long* exceptionCode) const;
    int InitLiveObject(void* object, int objectId, unsigned long* exceptionCode) const;
    int StepLiveObject(void* object, int objectId, int stepIndex,
                       double* outLat, double* outLon,
                       unsigned long* exceptionCode) const;
    void DestroyLiveObject(void* object, int objectId, unsigned long* exceptionCode) const;

private:
    typedef int (*FnRunMultiObject)(const double*, int, const int*, int,
                                    int, int, double, double, int, unsigned int);
    typedef int (*FnGetObjectResult)(int, int*, int*, int*, unsigned long*,
                                     int*, double*, const char**, int*, int*);
    typedef int (*FnGetTrackPoint)(int, int, int, double*, double*);
    typedef double (*FnGetMetric)();
    typedef int (*FnMoPoolPrepare)(const double*, int, const int*, int, int, double);
    typedef void* (*FnMoPoolCreate)(int);
    typedef void* (*FnMoPoolCreateEx)(int, unsigned long*);
    typedef int (*FnMoPoolInit)(void*, int, unsigned long*);
    typedef int (*FnMoPoolStep)(void*, int, int, double*, double*, unsigned long*);
    typedef void (*FnMoPoolDestroy)(void*, int, unsigned long*);

    HMODULE m_hModule = NULL;
    std::string m_dllPath;
    std::vector<RandomVarDef> m_enabledVars;
    std::vector<std::string> m_searchDirs;
    FnRunMultiObject m_pfnRun = nullptr;
    FnGetObjectResult m_pfnGetResult = nullptr;
    FnGetTrackPoint m_pfnGetTrackPoint = nullptr;
    FnGetMetric m_pfnGetMaxFrameMs = nullptr;
    FnMoPoolPrepare m_pfnMoPoolPrepare = nullptr;
    FnMoPoolCreate m_pfnMoPoolCreate = nullptr;
    FnMoPoolCreateEx m_pfnMoPoolCreateEx = nullptr;
    FnMoPoolInit m_pfnMoPoolInit = nullptr;
    FnMoPoolStep m_pfnMoPoolStep = nullptr;
    FnMoPoolDestroy m_pfnMoPoolDestroy = nullptr;

    mutable RandomValueBlob m_sessionValues;
    mutable int m_sessionObjectCount = 0;
    mutable double m_sessionDt = 0.02;
};

#endif // MULTI_OBJECT_HARNESS_H
