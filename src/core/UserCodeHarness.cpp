#include "UserCodeHarness.h"
#include "../utils/SehHelper.h"
#include "../utils/QtEncoding.h"
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStringList>
#include <fstream>
#include <sstream>
#include <random>
#include <chrono>
#include <algorithm>
#include <cmath>
#include <cctype>
#include <cstring>
#include <set>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <malloc.h>

namespace {

// 与多对象 Harness 使用同一份 ModelObjectKit.h，保证同一段用户代码两边都能编译。
// 注意：必须优先读「打进资源的副本」。早期版本用 __FILE__ 去源码目录取这个头文件，
// 只在“运行机器的源码路径和编译机相同”时才读得到；换一台机器（例如部署到
// F:\huaru\tools\dist(9)\dist）就会生成 #error "ModelObjectKit.h not found"，
// 导致所有型号都编译失败。
std::string LoadModelObjectKitHeader() {
    QStringList candidates;
    candidates << QStringLiteral(":/core/ModelObjectKit.h")
               << QDir(QCoreApplication::applicationDirPath())
                      .filePath(QStringLiteral("ModelObjectKit.h"))
               << QStringLiteral("src/core/ModelObjectKit.h")
               << QDir(QCoreApplication::applicationDirPath() + "/../../src/core")
                      .filePath(QStringLiteral("ModelObjectKit.h"));
    for (const QString& path : candidates) {
        QFile file(path);
        if (file.open(QIODevice::ReadOnly))
            return file.readAll().toStdString();
    }
    return std::string("#error \"ModelObjectKit.h not found\"\n");
}

} // namespace

std::string UserCodeHarness::BuildPerObjectRandomPreamble(const std::vector<RandomVarDef>& enabled) {
    int doubleVarsPerObject = 0;
    int intVarsPerObject = 0;
    for (const auto& variable : enabled) {
        if (variable.type == RandomVarType::Int) ++intVarsPerObject;
        else ++doubleVarsPerObject;
    }
    std::ostringstream source;
    source << "    static const int kDoubleVarsPerObject = " << doubleVarsPerObject << ";\n"
           << "    static const int kIntVarsPerObject = " << intVarsPerObject << ";\n"
           << "    auto fillObjectRandom = [&](int objectId, RandomBag& bag) {\n";
    int doubleIndex = 0;
    int intIndex = 0;
    for (const auto& variable : enabled) {
        if (variable.type == RandomVarType::Int) {
            source << "        if (objectId * kIntVarsPerObject + " << intIndex
                   << " < ni) bag." << variable.name
                   << " = ivals[objectId * kIntVarsPerObject + " << intIndex << "];\n";
            ++intIndex;
        } else {
            source << "        if (objectId * kDoubleVarsPerObject + " << doubleIndex
                   << " < nd) bag." << variable.name
                   << " = dvals[objectId * kDoubleVarsPerObject + " << doubleIndex << "];\n";
            ++doubleIndex;
        }
    }
    source << "    };\n"
           << "    std::vector<RandomBag> objectRandoms(static_cast<size_t>(objectCount));\n"
           << "    for (int objectId = 0; objectId < objectCount; ++objectId)\n"
           << "        fillObjectRandom(objectId, objectRandoms[static_cast<size_t>(objectId)]);\n";
    return source.str();
}

UserCodeHarness::UserCodeHarness() = default;

UserCodeHarness::~UserCodeHarness() {
    Unload();
}

std::string UserCodeHarness::DefaultUserMainTemplate() {
    return
        "// ========== 使用说明（可删除） ==========\n"
        "// 一个型号只写这一份代码，预检 / 性能压测 / 并发 / 单线程多对象 / 专项测试全部共用。\n"
        "// 你只需写「单个对象」的生命周期：创建、初始化、推进一步、销毁。\n"
        "// 步数、步长由工具控制（与单线程多对象页面设置一致），无需自己写循环。\n"
        "// 每个对象独立抽样一份随机变量包 R，同一对象的 MoInit / MoStep 共用该 R。\n"
        "// objectId：对象下标（单对象测试时恒为 0）。\n"
        "// MoStep 的 out_lat / out_lon 由工具自动采集为二维轨迹，不必再调用采集函数。\n"
        "// 模型包目录结构：根目录/include（头文件）、根目录/lib（.lib）、根目录/models（.dll）。\n"
        "// 授权文件请与 models/ 下的第三方 .dll 同级放置。\n"
        "// ==========================================\n"
        "\n"
        "// 将 WeaponObject 换成你的第三方封装类（需在型号页勾选对应头文件）\n"
        "using MoModelType = WeaponObject;\n"
        "\n"
        "// 【创建】只写 new 一个对象\n"
        "static MoModelType* MoCreate(int objectId, const RandomBag& R) {\n"
        "    (void)objectId;\n"
        "    (void)R;\n"
        "    return new MoModelType();\n"
        "}\n"
        "\n"
        "// 【初始化】只写对一个对象的 init\n"
        "static int MoInit(MoModelType* obj, int objectId, const RandomBag& R, double dt) {\n"
        "    return obj->Initialize(objectId, R.lat, R.lon, R.alt, R.speed, dt);\n"
        "}\n"
        "\n"
        "// 【步进】只写对一个对象推进一步（如 obj->run()）\n"
        "// out_lat / out_lon：本步经纬度，工具自动记录并用于二维轨迹预览\n"
        "static int MoStep(MoModelType* obj, int objectId, int stepIndex, double dt,\n"
        "                  const RandomBag& R,\n"
        "                  double& out_lat, double& out_lon) {\n"
        "    (void)objectId;\n"
        "    (void)stepIndex;\n"
        "    (void)dt;\n"
        "    (void)R;\n"
        "    int rc = obj->Step(out_lat, out_lon);\n"
        "    return rc;\n"
        "}\n"
        "\n"
        "// 【销毁】只写销毁一个对象\n"
        "static void MoDestroy(MoModelType* obj, int objectId) {\n"
        "    (void)objectId;\n"
        "    obj->Shutdown();\n"
        "    delete obj;\n"
        "}\n";
}

std::string UserCodeHarness::FindVcVars64Bat() {
    // 1. Probe via environment variable VCINSTALLDIR
    wchar_t* envVc = nullptr;
    size_t envVcLen = 0;
    _wdupenv_s(&envVc, &envVcLen, L"VCINSTALLDIR");
    if (envVc) {
        std::wstring p = envVc;
        free(envVc);
        while (!p.empty() && (p.back() == L'\\' || p.back() == L'/')) p.pop_back();
        p += L"\\Auxiliary\\Build\\vcvars64.bat";
        if (GetFileAttributesW(p.c_str()) != INVALID_FILE_ATTRIBUTES) {
            int n = WideCharToMultiByte(CP_UTF8, 0, p.c_str(), -1, nullptr, 0, nullptr, nullptr);
            std::string s(n > 0 ? n - 1 : 0, '\0');
            if (n > 1) WideCharToMultiByte(CP_UTF8, 0, p.c_str(), -1, &s[0], n, nullptr, nullptr);
            return s;
        }
    }

    // 2. Probe vswhere.exe via ProgramFiles / ProgramFiles(x86)
    wchar_t* pf86 = nullptr;
    wchar_t* pf64 = nullptr;
    size_t len86 = 0, len64 = 0;
    _wdupenv_s(&pf86, &len86, L"ProgramFiles(x86)");
    _wdupenv_s(&pf64, &len64, L"ProgramFiles");
    std::wstring base86 = pf86 ? pf86 : L"C:\\Program Files (x86)";
    std::wstring base64 = pf64 ? pf64 : L"C:\\Program Files";
    if (pf86) free(pf86);
    if (pf64) free(pf64);

    std::wstring vswhere = base86 + L"\\Microsoft Visual Studio\\Installer\\vswhere.exe";
    if (GetFileAttributesW(vswhere.c_str()) == INVALID_FILE_ATTRIBUTES) {
        // Fallback common paths relative to %ProgramFiles% and %ProgramFiles(x86)%
        std::vector<std::wstring> candidates = {
            base64 + L"\\Microsoft Visual Studio\\2022\\Community\\VC\\Auxiliary\\Build\\vcvars64.bat",
            base64 + L"\\Microsoft Visual Studio\\2022\\Professional\\VC\\Auxiliary\\Build\\vcvars64.bat",
            base64 + L"\\Microsoft Visual Studio\\2022\\Enterprise\\VC\\Auxiliary\\Build\\vcvars64.bat",
            base64 + L"\\Microsoft Visual Studio\\2022\\BuildTools\\VC\\Auxiliary\\Build\\vcvars64.bat",
            base86 + L"\\Microsoft Visual Studio\\2022\\BuildTools\\VC\\Auxiliary\\Build\\vcvars64.bat",
            base64 + L"\\Microsoft Visual Studio\\18\\Community\\VC\\Auxiliary\\Build\\vcvars64.bat",
            base64 + L"\\Microsoft Visual Studio\\18\\Professional\\VC\\Auxiliary\\Build\\vcvars64.bat",
            base64 + L"\\Microsoft Visual Studio\\18\\Enterprise\\VC\\Auxiliary\\Build\\vcvars64.bat",
            base64 + L"\\Microsoft Visual Studio\\18\\BuildTools\\VC\\Auxiliary\\Build\\vcvars64.bat",
            base86 + L"\\Microsoft Visual Studio\\18\\BuildTools\\VC\\Auxiliary\\Build\\vcvars64.bat"
        };
        for (const auto& c : candidates) {
            if (GetFileAttributesW(c.c_str()) != INVALID_FILE_ATTRIBUTES) {
                int n = WideCharToMultiByte(CP_UTF8, 0, c.c_str(), -1, nullptr, 0, nullptr, nullptr);
                std::string s(n > 0 ? n - 1 : 0, '\0');
                if (n > 1) WideCharToMultiByte(CP_UTF8, 0, c.c_str(), -1, &s[0], n, nullptr, nullptr);
                return s;
            }
        }
        return {};
    }
    auto queryVsWhere = [&](const std::wstring& versionRange) -> std::string {
        SECURITY_ATTRIBUTES sa{};
        sa.nLength = sizeof(sa);
        sa.bInheritHandle = TRUE;
        HANDLE hRead = NULL, hWrite = NULL;
        if (!CreatePipe(&hRead, &hWrite, &sa, 0)) {
            return {};
        }
        SetHandleInformation(hRead, HANDLE_FLAG_INHERIT, 0);

        std::wstring cmd = L"\"" + vswhere + L"\" -utf8 -version \"" + versionRange
            + L"\" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath";
        STARTUPINFOW si{};
        si.cb = sizeof(si);
        si.dwFlags = STARTF_USESTDHANDLES;
        si.hStdOutput = hWrite;
        si.hStdError = hWrite;
        PROCESS_INFORMATION pi{};
        std::wstring mutableCmd = cmd;
        if (!CreateProcessW(nullptr, &mutableCmd[0], nullptr, nullptr, TRUE, CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi)) {
            CloseHandle(hRead); CloseHandle(hWrite);
            return {};
        }
        CloseHandle(hWrite);
        std::string out;
        char buf[512];
        const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(15);
        for (;;) {
            DWORD available = 0;
            if (!PeekNamedPipe(hRead, nullptr, 0, nullptr, &available, nullptr)) break;
            if (available > 0) {
                DWORD rd = 0;
                const DWORD want = available < sizeof(buf) ? available : static_cast<DWORD>(sizeof(buf));
                if (!ReadFile(hRead, buf, want, &rd, nullptr) || rd == 0) break;
                out.append(buf, buf + rd);
            } else if (WaitForSingleObject(pi.hProcess, 50) == WAIT_OBJECT_0) {
                while (PeekNamedPipe(hRead, nullptr, 0, nullptr, &available, nullptr) && available > 0) {
                    DWORD rd = 0;
                    const DWORD want = available < sizeof(buf) ? available : static_cast<DWORD>(sizeof(buf));
                    if (!ReadFile(hRead, buf, want, &rd, nullptr) || rd == 0) break;
                    out.append(buf, buf + rd);
                }
                break;
            }
            if (std::chrono::steady_clock::now() >= deadline) {
                TerminateProcess(pi.hProcess, 1);
                WaitForSingleObject(pi.hProcess, 2000);
                out.clear();
                break;
            }
        }
        CloseHandle(pi.hProcess); CloseHandle(pi.hThread); CloseHandle(hRead);

        // trim
        while (!out.empty() && (out.back() == '\n' || out.back() == '\r' || out.back() == ' ')) out.pop_back();
        size_t b = 0;
        while (b < out.size() && (out[b] == ' ' || out[b] == '\n' || out[b] == '\r')) ++b;
        out = out.substr(b);
        if (!out.empty()) {
            std::string candidate = out + "\\VC\\Auxiliary\\Build\\vcvars64.bat";
            if (GetFileAttributesW(Utf8ToWidePath(candidate).c_str()) != INVALID_FILE_ATTRIBUTES) {
                return candidate;
            }
        }
        return {};
    };

    // Prioritize VS 2022 (17.x); fallback to newer VS (17.0+) carrying v143, never VS 2017 (15.x).
    std::string found = queryVsWhere(L"[17.0,18.0)");
    if (!found.empty()) return found;
    return queryVsWhere(L"[17.0,");
}

std::string UserCodeHarness::GenerateSource(const UserHarnessConfig& config, const std::vector<RandomVarDef>& enabled) const {
    return GenerateUnifiedSource(config, enabled);
}

// 单对象与多对象共用同一个 Harness：一份用户代码、一个 DLL、一次编译
std::string UserCodeHarness::GenerateUnifiedSource(const UserHarnessConfig& config, const std::vector<RandomVarDef>& enabled) {
    std::ostringstream ss;
    ss << "// Auto-generated by ModelPrecheck UserCodeHarness — do not edit permanently\n";
    ss << "#ifndef NOMINMAX\n#define NOMINMAX\n#endif\n";
    ss << "#include <windows.h>\n";
    ss << "#include <malloc.h>\n";
    ss << "#include <cstdint>\n";
    ss << "#include <cstring>\n";
    ss << "#include <cmath>\n";
    ss << "#include <limits>\n";
    ss << "#include <algorithm>\n";
    ss << "#include <atomic>\n";
    ss << "#include <chrono>\n";
    ss << "#include <functional>\n";
    ss << "#include <mutex>\n";
    ss << "#include <numeric>\n";
    ss << "#include <random>\n";
    ss << "#include <string>\n";
    ss << "#include <utility>\n";
    ss << "#include <vector>\n\n";
    ss << LoadModelObjectKitHeader() << "\n";

    for (const auto& h : config.headerPaths) {
        // Use forward slashes in include string
        std::string p = h;
        for (char& c : p) if (c == '\\') c = '/';
        ss << "#include \"" << p << "\"\n";
    }
    ss << "\n";

    ss << "struct RandomBag {\n";
    for (const auto& v : enabled) {
        if (v.type == RandomVarType::Int)
            ss << "    int " << v.name << ";\n";
        else
            ss << "    double " << v.name << ";\n";
    }
    if (enabled.empty()) {
        ss << "    int _placeholder;\n";
    }
    ss << "};\n\n";

    // 用户代码：MoModelType / MoCreate / MoInit / MoStep / MoDestroy
    ss << config.userMainBody << "\n\n";

    // Trajectory buffer available to the harness via RecordTrajectoryPoint(lat, lon)
    ss << "static std::mutex g_trajMutex;\n";
    ss << "static std::vector<double> g_trajLat;\n";
    ss << "static std::vector<double> g_trajLon;\n";
    ss << "static std::atomic<int> g_trajCapture{0};\n\n";
    ss << "static void RecordTrajectoryPoint(double lat, double lon) {\n";
    ss << "    if (!g_trajCapture.load(std::memory_order_relaxed)) return;\n";
    ss << "    std::lock_guard<std::mutex> lock(g_trajMutex);\n";
    ss << "    g_trajLat.push_back(lat);\n";
    ss << "    g_trajLon.push_back(lon);\n";
    ss << "}\n\n";
    ss << "extern \"C\" __declspec(dllexport) void SetTrajectoryCapture(int on) {\n";
    ss << "    std::lock_guard<std::mutex> lock(g_trajMutex);\n";
    ss << "    g_trajCapture.store(on ? 1 : 0, std::memory_order_release);\n";
    ss << "    if (on) { g_trajLat.clear(); g_trajLon.clear(); }\n";
    ss << "}\n\n";
    ss << "extern \"C\" __declspec(dllexport) int GetTrajectoryCount() {\n";
    ss << "    std::lock_guard<std::mutex> lock(g_trajMutex);\n";
    ss << "    return static_cast<int>(g_trajLat.size());\n";
    ss << "}\n\n";
    ss << "extern \"C\" __declspec(dllexport) int GetTrajectoryPoint(int i, double* lat, double* lon) {\n";
    ss << "    std::lock_guard<std::mutex> lock(g_trajMutex);\n";
    ss << "    if (i < 0 || i >= static_cast<int>(g_trajLat.size())) return 0;\n";
    ss << "    if (lat) *lat = g_trajLat[static_cast<size_t>(i)];\n";
    ss << "    if (lon) *lon = g_trajLon[static_cast<size_t>(i)];\n";
    ss << "    return 1;\n";
    ss << "}\n\n";

    // 与多对象 Harness 完全相同的分阶段 SEH 包装
    ss << "using UserMoObject = decltype(MoCreate(0, std::declval<const RandomBag&>()));\n\n";
    ss << "static UserMoObject SafeMoCreate(int objectId, const RandomBag* random,\n";
    ss << "                                 unsigned long* exceptionCode) {\n";
    ss << "    __try {\n";
    ss << "        *exceptionCode = 0;\n";
    ss << "        return MoCreate(objectId, *random);\n";
    ss << "    } __except (EXCEPTION_EXECUTE_HANDLER) {\n";
    ss << "        unsigned long c = GetExceptionCode();\n";
    ss << "        if (c == 0xC00000FD) _resetstkoflw();\n";
    ss << "        *exceptionCode = c;\n";
    ss << "        return UserMoObject{};\n";
    ss << "    }\n";
    ss << "}\n\n";
    ss << "static int SafeMoInit(UserMoObject object, int objectId, const RandomBag* random,\n";
    ss << "                      double dt, unsigned long* exceptionCode) {\n";
    ss << "    __try {\n";
    ss << "        *exceptionCode = 0;\n";
    ss << "        return MoInit(object, objectId, *random, dt);\n";
    ss << "    } __except (EXCEPTION_EXECUTE_HANDLER) {\n";
    ss << "        unsigned long c = GetExceptionCode();\n";
    ss << "        if (c == 0xC00000FD) _resetstkoflw();\n";
    ss << "        *exceptionCode = c;\n";
    ss << "        return -32000;\n";
    ss << "    }\n";
    ss << "}\n\n";
    ss << "static int SafeMoStep(UserMoObject object, int objectId, int step, double dt,\n";
    ss << "                      const RandomBag* random,\n";
    ss << "                      double* lat, double* lon, unsigned long* exceptionCode) {\n";
    ss << "    __try {\n";
    ss << "        *exceptionCode = 0;\n";
    ss << "        return MoStep(object, objectId, step, dt, *random, *lat, *lon);\n";
    ss << "    } __except (EXCEPTION_EXECUTE_HANDLER) {\n";
    ss << "        unsigned long c = GetExceptionCode();\n";
    ss << "        if (c == 0xC00000FD) _resetstkoflw();\n";
    ss << "        *exceptionCode = c;\n";
    ss << "        return -32000;\n";
    ss << "    }\n";
    ss << "}\n\n";
    ss << "static void SafeMoDestroy(UserMoObject object, int objectId,\n";
    ss << "                          unsigned long* exceptionCode) {\n";
    ss << "    __try {\n";
    ss << "        *exceptionCode = 0;\n";
    ss << "        MoDestroy(object, objectId);\n";
    ss << "    } __except (EXCEPTION_EXECUTE_HANDLER) {\n";
    ss << "        unsigned long c = GetExceptionCode();\n";
    ss << "        if (c == 0xC00000FD) _resetstkoflw();\n";
    ss << "        *exceptionCode = c;\n";
    ss << "    }\n";
    ss << "}\n\n";

    // ---------- 单对象生命周期（步数/步长运行期传入，与多对象语义一致） ----------
    ss << "extern \"C\" __declspec(dllexport) int RunUserTestEx(\n";
    ss << "    const double* dvals, int nd,\n";
    ss << "    const int* ivals, int ni,\n";
    ss << "    int stepCount, double dt,\n";
    ss << "    double* outFinalLat, double* outFinalLon, double* outChecksum,\n";
    ss << "    unsigned long* outSehCode)\n";
    ss << "{\n";
    ss << "    if (outSehCode) *outSehCode = 0;\n";
    ss << "    if (stepCount < 1) stepCount = 1;\n";
    ss << "    if (!std::isfinite(dt) || dt <= 0.0) dt = 0.02;\n";
    ss << "    RandomBag R{};\n";
    int di = 0, ii = 0;
    for (const auto& v : enabled) {
        if (v.type == RandomVarType::Int) {
            ss << "    if (" << ii << " < ni) R." << v.name << " = ivals[" << ii << "];\n";
            ++ii;
        } else {
            ss << "    if (" << di << " < nd) R." << v.name << " = dvals[" << di << "];\n";
            ++di;
        }
    }
    ss << "    unsigned long firstSeh = 0;\n";
    ss << "    unsigned long createCode = 0;\n";
    ss << "    UserMoObject object = SafeMoCreate(0, &R, &createCode);\n";
    ss << "    if (createCode != 0) {\n";
    ss << "        if (outSehCode) *outSehCode = createCode;\n";
    ss << "        return -32000;\n";
    ss << "    }\n";
    ss << "    if (!object) return -1003;\n";
    ss << "    unsigned long exceptionCode = 0;\n";
    ss << "    int rc = SafeMoInit(object, 0, &R, dt, &exceptionCode);\n";
    ss << "    if (exceptionCode != 0 && firstSeh == 0) firstSeh = exceptionCode;\n";
    ss << "    if (rc != 0 || exceptionCode != 0) {\n";
    ss << "        unsigned long destroyCode = 0;\n";
    ss << "        SafeMoDestroy(object, 0, &destroyCode);\n";
    ss << "        if (destroyCode != 0 && firstSeh == 0) firstSeh = destroyCode;\n";
    ss << "        if (outSehCode) *outSehCode = firstSeh;\n";
    ss << "        return firstSeh != 0 ? -32000 : rc;\n";
    ss << "    }\n";
    ss << "    double lastLat = 0.0, lastLon = 0.0, checksum = 0.0;\n";
    ss << "    for (int step = 0; step < stepCount; ++step) {\n";
    ss << "        double lat = 0.0;\n";
    ss << "        double lon = 0.0;\n";
    ss << "        rc = SafeMoStep(object, 0, step, dt, &R, &lat, &lon, &exceptionCode);\n";
    ss << "        if (exceptionCode != 0 && firstSeh == 0) firstSeh = exceptionCode;\n";
    ss << "        if (rc != 0 || exceptionCode != 0) break;\n";
    ss << "        RecordTrajectoryPoint(lat, lon);\n";
    ss << "        lastLat = lat;\n";
    ss << "        lastLon = lon;\n";
    ss << "        checksum += (lat * 1000.0 + lon) * static_cast<double>(step + 1);\n";
    ss << "    }\n";
    ss << "    unsigned long destroyCode = 0;\n";
    ss << "    SafeMoDestroy(object, 0, &destroyCode);\n";
    ss << "    if (destroyCode != 0 && firstSeh == 0) firstSeh = destroyCode;\n";
    ss << "    if (outFinalLat) *outFinalLat = lastLat;\n";
    ss << "    if (outFinalLon) *outFinalLon = lastLon;\n";
    ss << "    if (outChecksum) *outChecksum = checksum;\n";
    ss << "    if (outSehCode) *outSehCode = firstSeh;\n";
    ss << "    if (firstSeh != 0) return -32000;\n";
    ss << "    return rc;\n";
    ss << "}\n\n";
    ss << "extern \"C\" __declspec(dllexport) int RunUserTest(\n";
    ss << "    const double* dvals, int nd,\n";
    ss << "    const int* ivals, int ni,\n";
    ss << "    int stepCount, double dt,\n";
    ss << "    double* outFinalLat, double* outFinalLon, double* outChecksum)\n";
    ss << "{\n";
    ss << "    unsigned long localSeh = 0;\n";
    ss << "    return RunUserTestEx(dvals, nd, ivals, ni, stepCount, dt,\n";
    ss << "                         outFinalLat, outFinalLon, outChecksum, &localSeh);\n";
    ss << "}\n\n";

    // ---------- 多对象：基线 + 单线程交错 ----------
    ss << R"CPP(
struct TrackPoint { double lat; double lon; };
struct ObjectResult {
    int baselineRc = 0;
    int interleavedRc = 0;
    int exception = 0;
    unsigned long exceptionCode = 0;
    int faultStep = -1;
    double maxDeviation = 0.0;
    std::string detail;
    std::vector<TrackPoint> baseline;
    std::vector<TrackPoint> interleaved;
};
static std::vector<ObjectResult> g_results;
static double g_maxFrameMs = 0.0;

extern "C" __declspec(dllexport) int RunInterleavedMultiObjectTest(
    const double* dvals, int nd, const int* ivals, int ni,
    int objectCount, int stepCount, double dt, double tolerance,
    int schedule, unsigned int randomSeed) {
    if (objectCount < 1 || stepCount < 1 || !std::isfinite(dt) || dt <= 0.0) return -1;
    (void)randomSeed;
)CPP";
    ss << BuildPerObjectRandomPreamble(enabled);
    ss << R"CPP(
    g_results.assign(static_cast<size_t>(objectCount), ObjectResult{});
    g_maxFrameMs = 0.0;

    auto setObjSeh = [](ObjectResult& r, unsigned long code) {
        if (code != 0) {
            r.exception = 1;
            if (r.exceptionCode == 0) r.exceptionCode = code;
        }
    };

    for (int objectId = 0; objectId < objectCount; ++objectId) {
        ObjectResult& res = g_results[objectId];
        res.baseline.reserve(static_cast<size_t>(stepCount));
        unsigned long exceptionCode = 0;
        auto object = SafeMoCreate(objectId, &objectRandoms[static_cast<size_t>(objectId)], &exceptionCode);
        if (exceptionCode != 0 || !object) {
            res.baselineRc = exceptionCode != 0 ? -32000 : -1003;
            setObjSeh(res, exceptionCode);
            if (res.detail.empty()) res.detail = "创建对象失败";
            continue;
        }
        int rc = SafeMoInit(object, objectId, &objectRandoms[static_cast<size_t>(objectId)], dt, &exceptionCode);
        if (rc != 0 || exceptionCode != 0) {
            res.baselineRc = rc != 0 ? rc : -32000;
            setObjSeh(res, exceptionCode);
            if (res.detail.empty()) res.detail = "基线初始化失败";
            unsigned long destroyCode = 0;
            SafeMoDestroy(object, objectId, &destroyCode);
            setObjSeh(res, destroyCode);
            continue;
        }
        for (int step = 0; step < stepCount; ++step) {
            double lat = 0.0, lon = 0.0;
            rc = SafeMoStep(object, objectId, step, dt,
                            &objectRandoms[static_cast<size_t>(objectId)], &lat, &lon, &exceptionCode);
            if (rc != 0 || exceptionCode != 0) {
                res.baselineRc = rc != 0 ? rc : -32000;
                setObjSeh(res, exceptionCode);
                if (res.faultStep < 0) res.faultStep = step;
                if (res.detail.empty()) res.detail = "基线步进失败";
                break;
            }
            res.baseline.push_back({lat, lon});
        }
        unsigned long destroyCode = 0;
        SafeMoDestroy(object, objectId, &destroyCode);
        if (destroyCode != 0) {
            setObjSeh(res, destroyCode);
            if (res.detail.empty()) res.detail = "基线销毁对象时发生异常";
        }
    }

    std::vector<UserMoObject> objects(static_cast<size_t>(objectCount), UserMoObject{});
    std::vector<bool> interleavedFailed(static_cast<size_t>(objectCount), false);
    for (int objectId = 0; objectId < objectCount; ++objectId) {
        ObjectResult& res = g_results[objectId];
        res.interleaved.reserve(static_cast<size_t>(stepCount));
        unsigned long exceptionCode = 0;
        objects[objectId] = SafeMoCreate(objectId, &objectRandoms[static_cast<size_t>(objectId)], &exceptionCode);
        if (exceptionCode != 0 || !objects[objectId]) {
            interleavedFailed[static_cast<size_t>(objectId)] = true;
            res.interleavedRc = exceptionCode != 0 ? -32000 : -1003;
            setObjSeh(res, exceptionCode);
            if (res.detail.empty()) res.detail = "交错创建对象失败";
            continue;
        }
        int rc = SafeMoInit(objects[objectId], objectId,
                             &objectRandoms[static_cast<size_t>(objectId)], dt, &exceptionCode);
        if (rc != 0 || exceptionCode != 0) {
            interleavedFailed[static_cast<size_t>(objectId)] = true;
            res.interleavedRc = rc != 0 ? rc : -32000;
            setObjSeh(res, exceptionCode);
            if (res.detail.empty()) res.detail = "交错初始化失败";
        }
    }

    std::vector<int> order(static_cast<size_t>(objectCount));
    std::iota(order.begin(), order.end(), 0);
    if (schedule == 1) std::reverse(order.begin(), order.end());
    std::mt19937 random(randomSeed);
    for (int step = 0; step < stepCount; ++step) {
        if (schedule == 2) std::shuffle(order.begin(), order.end(), random);
        const auto frameStart = std::chrono::steady_clock::now();
        for (int objectId : order) {
            ObjectResult& result = g_results[objectId];
            if (interleavedFailed[static_cast<size_t>(objectId)] || !objects[objectId]) continue;
            double lat = 0.0, lon = 0.0;
            unsigned long exceptionCode = 0;
            const int rc = SafeMoStep(objects[objectId], objectId, step, dt,
                                      &objectRandoms[static_cast<size_t>(objectId)],
                                      &lat, &lon, &exceptionCode);
            if (rc != 0 || exceptionCode != 0) {
                interleavedFailed[static_cast<size_t>(objectId)] = true;
                result.interleavedRc = rc != 0 ? rc : -32000;
                setObjSeh(result, exceptionCode);
                if (result.faultStep < 0) result.faultStep = step;
                if (result.detail.empty()) result.detail = "交错步进失败";
                continue;
            }
            result.interleaved.push_back({lat, lon});
        }
        const auto frameEnd = std::chrono::steady_clock::now();
        const double frameMs = std::chrono::duration<double, std::milli>(frameEnd - frameStart).count();
        if (frameMs > g_maxFrameMs) g_maxFrameMs = frameMs;
    }

    for (int objectId = 0; objectId < objectCount; ++objectId) {
        if (!objects[objectId]) continue;
        unsigned long exceptionCode = 0;
        SafeMoDestroy(objects[objectId], objectId, &exceptionCode);
        if (exceptionCode != 0) {
            setObjSeh(g_results[objectId], exceptionCode);
            if (g_results[objectId].detail.empty())
                g_results[objectId].detail = "销毁对象时发生异常";
        }
        const size_t count = (std::min)(g_results[objectId].baseline.size(),
                                        g_results[objectId].interleaved.size());
        bool nonFinite = false;
        for (size_t i = 0; i < count; ++i) {
            const double bLat = g_results[objectId].baseline[i].lat;
            const double bLon = g_results[objectId].baseline[i].lon;
            const double iLat = g_results[objectId].interleaved[i].lat;
            const double iLon = g_results[objectId].interleaved[i].lon;
            const double dLat = bLat - iLat;
            const double dLon = bLon - iLon;
            const double deviation = std::sqrt(dLat * dLat + dLon * dLon);
            if (!std::isfinite(bLat) || !std::isfinite(bLon)
                || !std::isfinite(iLat) || !std::isfinite(iLon)
                || !std::isfinite(deviation)) {
                nonFinite = true;
                g_results[objectId].maxDeviation = std::numeric_limits<double>::infinity();
                break;
            }
            if (deviation > g_results[objectId].maxDeviation)
                g_results[objectId].maxDeviation = deviation;
        }
        if (nonFinite && g_results[objectId].detail.empty()) {
            g_results[objectId].detail = "检测到非有限轨迹输出 (NaN/Inf)";
        }
        if (g_results[objectId].detail.empty()) {
            if (g_results[objectId].baseline.size() != g_results[objectId].interleaved.size())
                g_results[objectId].detail = "基线与交错轨迹点数不一致";
            else if (g_results[objectId].maxDeviation > tolerance)
                g_results[objectId].detail = "交错运行结果偏离单独运行基线";
            else
                g_results[objectId].detail = "状态隔离正常";
        }
    }
    return 0;
}

extern "C" __declspec(dllexport) int GetMultiObjectResult(
    int index, int* baselineRc, int* interleavedRc, int* exception,
    unsigned long* exceptionCode, int* faultStep, double* maxDeviation,
    const char** detail, int* baselineCount, int* interleavedCount) {
    if (index < 0 || index >= static_cast<int>(g_results.size())) return 0;
    const ObjectResult& result = g_results[static_cast<size_t>(index)];
    *baselineRc = result.baselineRc;
    *interleavedRc = result.interleavedRc;
    *exception = result.exception;
    *exceptionCode = result.exceptionCode;
    *faultStep = result.faultStep;
    *maxDeviation = result.maxDeviation;
    *detail = result.detail.c_str();
    *baselineCount = static_cast<int>(result.baseline.size());
    *interleavedCount = static_cast<int>(result.interleaved.size());
    return 1;
}
extern "C" __declspec(dllexport) int GetMultiObjectTrackPoint(
    int objectId, int baseline, int pointIndex, double* lat, double* lon) {
    if (objectId < 0 || objectId >= static_cast<int>(g_results.size())) return 0;
    const auto& points = baseline ? g_results[objectId].baseline : g_results[objectId].interleaved;
    if (pointIndex < 0 || pointIndex >= static_cast<int>(points.size())) return 0;
    *lat = points[pointIndex].lat;
    *lon = points[pointIndex].lon;
    return 1;
}
extern "C" __declspec(dllexport) double GetMultiObjectMaxFrameMs() {
    return g_maxFrameMs;
}

static std::vector<RandomBag> g_sessionRandoms;
static double g_sessionDt = 0.02;

extern "C" __declspec(dllexport) int MoPool_Prepare(
    const double* dvals, int nd, const int* ivals, int ni,
    int objectCount, double dt) {
    if (objectCount < 1 || !std::isfinite(dt) || dt <= 0.0) return -1;
    g_sessionDt = dt;
)CPP";
    ss << BuildPerObjectRandomPreamble(enabled);
    ss << R"CPP(
    g_sessionRandoms = std::move(objectRandoms);
    return 0;
}

extern "C" __declspec(dllexport) void* MoPool_CreateEx(int objectId, unsigned long* exceptionCode) {
    if (exceptionCode) *exceptionCode = 0;
    if (objectId < 0 || objectId >= static_cast<int>(g_sessionRandoms.size())) return nullptr;
    unsigned long localSeh = 0;
    void* obj = SafeMoCreate(objectId, &g_sessionRandoms[static_cast<size_t>(objectId)], &localSeh);
    if (exceptionCode) *exceptionCode = localSeh;
    return obj;
}

extern "C" __declspec(dllexport) void* MoPool_Create(int objectId) {
    unsigned long localSeh = 0;
    return MoPool_CreateEx(objectId, &localSeh);
}

extern "C" __declspec(dllexport) int MoPool_Init(void* object, int objectId,
                                                 unsigned long* exceptionCode) {
    if (exceptionCode) *exceptionCode = 0;
    if (!object || objectId < 0 || objectId >= static_cast<int>(g_sessionRandoms.size()))
        return -1;
    unsigned long localSeh = 0;
    const int rc = SafeMoInit(reinterpret_cast<UserMoObject>(object), objectId,
                              &g_sessionRandoms[static_cast<size_t>(objectId)],
                              g_sessionDt, &localSeh);
    if (exceptionCode) *exceptionCode = localSeh;
    return rc;
}

extern "C" __declspec(dllexport) int MoPool_Step(
    void* object, int objectId, int step, double* lat, double* lon,
    unsigned long* exceptionCode) {
    if (exceptionCode) *exceptionCode = 0;
    if (!object || !lat || !lon
        || objectId < 0 || objectId >= static_cast<int>(g_sessionRandoms.size()))
        return -1;
    unsigned long localSeh = 0;
    const int rc = SafeMoStep(reinterpret_cast<UserMoObject>(object), objectId, step, g_sessionDt,
                              &g_sessionRandoms[static_cast<size_t>(objectId)],
                              lat, lon, &localSeh);
    if (exceptionCode) *exceptionCode = localSeh;
    return rc;
}

extern "C" __declspec(dllexport) void MoPool_Destroy(void* object, int objectId,
                                                     unsigned long* exceptionCode) {
    if (exceptionCode) *exceptionCode = 0;
    if (!object) return;
    unsigned long localSeh = 0;
    SafeMoDestroy(reinterpret_cast<UserMoObject>(object), objectId, &localSeh);
    if (exceptionCode) *exceptionCode = localSeh;
}
)CPP";
    return ss.str();
}

static std::wstring Utf8ToWide(const std::string& utf8) {
    if (utf8.empty()) return std::wstring();
    int n = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
    if (n <= 1) return std::wstring();
    std::wstring w(static_cast<size_t>(n - 1), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, &w[0], n);
    return w;
}

static bool IsDebugDllCandidate(const std::string& fullPath,
                                const std::string& rootDir,
                                const std::string& fileName,
                                const std::set<std::string>& allLowerStems) {
    std::string rel = fullPath;
    if (!rootDir.empty() && fullPath.size() > rootDir.size()) {
        std::string lowFull = fullPath;
        std::string lowRoot = rootDir;
        std::transform(lowFull.begin(), lowFull.end(), lowFull.begin(),
                       [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
        std::transform(lowRoot.begin(), lowRoot.end(), lowRoot.begin(),
                       [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
        if (lowFull.compare(0, lowRoot.size(), lowRoot) == 0) {
            rel = fullPath.substr(lowRoot.size());
        }
    }
    std::string relLow = rel;
    std::transform(relLow.begin(), relLow.end(), relLow.begin(),
                   [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    for (char& ch : relLow) if (ch == '/') ch = '\\';
    if (!relLow.empty() && relLow.front() != '\\') relLow = "\\" + relLow;
    if (relLow.find("\\debug\\") != std::string::npos) return true;

    std::string stem = fileName;
    const size_t dot = stem.find_last_of('.');
    if (dot != std::string::npos) stem.resize(dot);
    std::transform(stem.begin(), stem.end(), stem.begin(),
                   [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    if (stem.size() > 2 && (stem.compare(stem.size() - 2, 2, "_d") == 0
                            || stem.compare(stem.size() - 2, 2, "-d") == 0)) return true;
    if (stem.size() > 6 && (stem.compare(stem.size() - 6, 6, "_debug") == 0
                            || stem.compare(stem.size() - 6, 6, "-debug") == 0)) return true;
    if (stem.size() > 1 && stem.back() == 'd'
        && allLowerStems.count(stem.substr(0, stem.size() - 1)) > 0) return true;
    return false;
}

bool UserCodeHarness::IsValidRandomVarName(const std::string& name, std::string* outReason) {
    if (name.empty()) {
        if (outReason) *outReason = "变量名不能为空";
        return false;
    }
    if (!std::isalpha(static_cast<unsigned char>(name[0])) && name[0] != '_') {
        if (outReason) *outReason = "变量名只能包含英文字母、数字和下划线，且不能以数字开头";
        return false;
    }
    for (char c : name) {
        if (!std::isalnum(static_cast<unsigned char>(c)) && c != '_') {
            if (outReason) *outReason = "变量名只能包含英文字母、数字和下划线，且不能以数字开头";
            return false;
        }
    }
    static const std::set<std::string> kCpp14Keywords = {
        "alignas", "alignof", "and", "and_eq", "asm", "auto", "bitand", "bitor",
        "bool", "break", "case", "catch", "char", "char16_t", "char32_t", "class",
        "compl", "const", "constexpr", "const_cast", "continue", "decltype",
        "default", "delete", "do", "double", "dynamic_cast", "else", "enum",
        "explicit", "export", "extern", "false", "float", "for", "friend", "goto",
        "if", "inline", "int", "long", "mutable", "namespace", "new", "noexcept",
        "not", "not_eq", "nullptr", "operator", "or", "or_eq", "private",
        "protected", "public", "register", "reinterpret_cast", "return", "short",
        "signed", "sizeof", "static", "static_assert", "static_cast", "struct",
        "switch", "template", "this", "thread_local", "throw", "true", "try",
        "typedef", "typeid", "typename", "union", "unsigned", "using", "virtual",
        "void", "volatile", "wchar_t", "while", "xor", "xor_eq"
    };
    if (kCpp14Keywords.count(name) > 0) {
        if (outReason) *outReason = "变量名不能是 C++ 保留关键字: " + name;
        return false;
    }
    return true;
}

RandomValueBlob UserCodeHarness::SampleVars(const std::vector<RandomVarDef>& enabledVars,
                                            uint32_t seed, int objectCount) {
    RandomValueBlob blob;
    if (objectCount < 1) objectCount = 1;
    blob.objectCount = objectCount;
    std::mt19937 rng(seed);
    std::ostringstream sum;
    for (int objectId = 0; objectId < objectCount; ++objectId) {
        if (objectCount > 1) sum << "obj" << objectId << ":{";
        for (const auto& v : enabledVars) {
            if (v.type == RandomVarType::Int) {
                double loD = std::isfinite(v.minValue) ? std::floor(v.minValue) : 0.0;
                double hiD = std::isfinite(v.maxValue) ? std::floor(v.maxValue) : 0.0;
                if (hiD < loD) std::swap(hiD, loD);
                loD = (std::max)(static_cast<double>(INT_MIN), (std::min)(loD, static_cast<double>(INT_MAX)));
                hiD = (std::max)(static_cast<double>(INT_MIN), (std::min)(hiD, static_cast<double>(INT_MAX)));
                std::uniform_int_distribution<int> dist(static_cast<int>(loD), static_cast<int>(hiD));
                int x = dist(rng);
                blob.ints.push_back(x);
                sum << v.name << "=" << x << " ";
            } else {
                double lo = std::isfinite(v.minValue) ? v.minValue : 0.0;
                double hi = std::isfinite(v.maxValue) ? v.maxValue : 1.0;
                if (hi < lo) std::swap(hi, lo);
                std::uniform_real_distribution<double> dist(lo, hi);
                double x = dist(rng);
                blob.doubles.push_back(x);
                sum << v.name << "=" << x << " ";
            }
        }
        if (objectCount > 1) sum << "} ";
    }
    blob.summary = sum.str();
    return blob;
}

/** Copy Release *.dll under searchDirs into destDir so LoadLibrary(ALTERED_PATH) finds deps.
 *  Skips debug/ subdirectories and Debug-named DLLs; never overwrites harnessDllPath. */
void UserCodeHarness::CopyReleaseDependencyDlls(const std::vector<std::string>& searchDirs,
                                                const std::string& destDir,
                                                const std::string& harnessDllPath,
                                                std::string& log) {
    if (destDir.empty()) return;
    struct FoundDll {
        std::string fullPath;
        std::string rootDir;
        std::string fileName;
        std::string lowerName;
        std::string lowerStem;
    };
    std::vector<FoundDll> discovered;
    std::set<std::string> allLowerStems;

    for (const auto& root : searchDirs) {
        if (root.empty()) continue;
        std::vector<std::string> stack;
        stack.push_back(root);
        int visited = 0;
        while (!stack.empty() && visited < 64) {
            const std::string dir = stack.back();
            stack.pop_back();
            ++visited;
            WIN32_FIND_DATAW data{};
            const std::wstring pattern = Utf8ToWide(dir) + L"\\*";
            HANDLE find = FindFirstFileW(pattern.c_str(), &data);
            if (find == INVALID_HANDLE_VALUE) continue;
            do {
                if (wcscmp(data.cFileName, L".") == 0 || wcscmp(data.cFileName, L"..") == 0)
                    continue;
                int nName = WideCharToMultiByte(CP_UTF8, 0, data.cFileName, -1, nullptr, 0, nullptr, nullptr);
                std::string u8Name(nName > 1 ? nName - 1 : 0, '\0');
                if (nName > 1) WideCharToMultiByte(CP_UTF8, 0, data.cFileName, -1, &u8Name[0], nName, nullptr, nullptr);

                const std::string full = dir + "\\" + u8Name;
                if (data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
                    if (visited < 64) stack.push_back(full);
                    continue;
                }
                const wchar_t* ext = wcsrchr(data.cFileName, L'.');
                if (!ext || _wcsicmp(ext, L".dll") != 0) continue;
                if (wcsstr(data.cFileName, L"__run") != nullptr) continue;

                std::string lowerName = u8Name;
                std::transform(lowerName.begin(), lowerName.end(), lowerName.begin(),
                               [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
                std::string lowerStem = lowerName;
                const size_t dot = lowerStem.find_last_of('.');
                if (dot != std::string::npos) lowerStem.resize(dot);

                allLowerStems.insert(lowerStem);
                discovered.push_back({ full, root, u8Name, lowerName, lowerStem });
            } while (FindNextFileW(find, &data));
            FindClose(find);
        }
    }

    // Sort deterministically so Release/ paths always take precedence over ambiguous ones.
    std::sort(discovered.begin(), discovered.end(), [](const FoundDll& a, const FoundDll& b) {
        return a.fullPath < b.fullPath;
    });

    std::string harnessName;
    {
        const size_t slash = harnessDllPath.find_last_of("/\\");
        harnessName = (slash == std::string::npos)
            ? harnessDllPath : harnessDllPath.substr(slash + 1);
    }

    std::set<std::string> copiedNames;
    // Pass 1: copy only non-Debug DLLs (Release / neutral).
    for (const auto& dll : discovered) {
        if (IsDebugDllCandidate(dll.fullPath, dll.rootDir, dll.fileName, allLowerStems)) {
            log += "INFO: 跳过 Debug 依赖 DLL（避免混入 Release Harness）: " + dll.fileName + "\n";
            continue;
        }
        if (!harnessName.empty() && _stricmp(dll.fileName.c_str(), harnessName.c_str()) == 0) {
            log += "INFO: 跳过与 Harness 同名的模型 DLL（避免覆盖）: " + dll.fileName + "\n";
            continue;
        }
        if (!copiedNames.insert(dll.lowerName).second) continue;
        const std::string dest = destDir + "\\" + dll.fileName;
        if (_stricmp(dll.fullPath.c_str(), dest.c_str()) == 0) continue;
        if (!harnessDllPath.empty() && _stricmp(dest.c_str(), harnessDllPath.c_str()) == 0) continue;
        if (CopyFileW(Utf8ToWide(dll.fullPath).c_str(), Utf8ToWide(dest).c_str(), FALSE)) {
            log += "INFO: 已复制 Release 依赖 DLL 到 Harness 目录: " + dll.fileName + "\n";
        }
    }
}
void UserCodeHarness::ApplyDllSearchPaths() const {
    // Prefer a directory that actually contains .dll (models/), not only .lib.
    for (const auto& dir : m_dllSearchDirs) {
        WIN32_FIND_DATAW data{};
        const std::wstring pattern = Utf8ToWide(dir) + L"\\*.dll";
        HANDLE find = FindFirstFileW(pattern.c_str(), &data);
        if (find != INVALID_HANDLE_VALUE) {
            FindClose(find);
            SetDllDirectoryW(Utf8ToWide(dir).c_str());
            return;
        }
    }
    if (!m_dllSearchDirs.empty()) {
        SetDllDirectoryW(Utf8ToWide(m_dllSearchDirs.front()).c_str());
    }
}

static std::string StripTrailingSlashForQuote(std::string p) {
    while (p.size() > 1 && (p.back() == '\\' || p.back() == '/')) {
        if (p.size() == 3 && p[1] == ':') {
            p.push_back('.'); // "C:\" -> "C:\." so closing quote is not escaped
            return p;
        }
        p.pop_back();
    }
    return p;
}

static std::string DetectV143ToolsetVersion(const std::string& vcvarsPath) {
    const std::string normVcvars = NormalizeWinPath(vcvarsPath);
    const size_t slash = normVcvars.find_last_of("\\/");
    if (slash == std::string::npos) return {};
    const std::string verFile = normVcvars.substr(0, slash) + "\\Microsoft.VCToolsVersion.v143.default.txt";
    std::ifstream ifs(Utf8ToWidePath(verFile).c_str());
    if (!ifs.is_open()) return {};
    std::string line;
    if (!std::getline(ifs, line)) return {};
    // Trim whitespace / CR / LF / UTF-8 BOM
    if (line.size() >= 3
        && static_cast<unsigned char>(line[0]) == 0xEF
        && static_cast<unsigned char>(line[1]) == 0xBB
        && static_cast<unsigned char>(line[2]) == 0xBF) {
        line.erase(0, 3);
    }
    while (!line.empty() && std::isspace(static_cast<unsigned char>(line.back()))) line.pop_back();
    size_t begin = 0;
    while (begin < line.size() && std::isspace(static_cast<unsigned char>(line[begin]))) ++begin;
    line.erase(0, begin);
    if (line.empty()) return {};
    bool hasDot = false;
    bool prevDot = true;
    for (char ch : line) {
        if (ch == '.') {
            if (prevDot) return {};
            hasDot = true;
            prevDot = true;
        } else if (std::isdigit(static_cast<unsigned char>(ch))) {
            prevDot = false;
        } else {
            return {};
        }
    }
    if (!hasDot || prevDot) return {};
    return line;
}

static bool EnsureDirTreeUtf8(const std::string& utf8Dir);
static bool WriteTextFileUtf8Path(const std::string& utf8Path, const std::string& content, std::string& err);

bool UserCodeHarness::InvokeCl(const UserHarnessConfig& config, const std::string& srcPath,
                               const std::string& outDll, std::string& log,
                               std::shared_ptr<std::atomic<bool>> cancelFlag) const {
    std::string vcvars = FindVcVars64Bat();
    if (vcvars.empty()) {
        log += "ERROR: 未找到 vcvars64.bat，请确认已安装 Visual Studio C++ 工具集。\n";
        return false;
    }

    const std::string work = config.workDir.empty()
        ? qToUtf8(QFileInfo(qUtf8(outDll)).absolutePath())
        : config.workDir;
    const std::string base = config.outputBaseName.empty() ? "UserHarness" : config.outputBaseName;
    const std::string objPath = NormalizeWinPath(work + "\\" + base + ".obj");
    const std::string rspPath = NormalizeWinPath(work + "\\" + base + ".rsp");
    const std::string linkRspPath = NormalizeWinPath(work + "\\" + base + "_link.rsp");
    const std::string batPath = NormalizeWinPath(work + "\\" + base + "_build.bat");

    // Separate compiler and linker response files via cl.exe /c + link.exe /DLL so long
    // /I, /LIBPATH, and .lib lists never hit cmd.exe 8191-char limits or D9002 warnings.
    std::ostringstream rsp;
    rsp << "/nologo\n"
        << "/c\n"
        << "/EHa\n"
        << "/std:c++14\n"
        << "/O2\n"
        << "/utf-8\n"
        << "/DNOMINMAX\n"
        << "/wd4819\n"
        << "/Fo\"" << StripTrailingSlashForQuote(objPath) << "\"\n";
    for (const auto& inc : config.includeDirs) {
        rsp << "/I\"" << StripTrailingSlashForQuote(NormalizeWinPath(inc)) << "\"\n";
    }
    for (const auto& h : config.headerPaths) {
        const std::string normH = NormalizeWinPath(h);
        size_t pos = normH.find_last_of("\\/");
        if (pos != std::string::npos) {
            rsp << "/I\"" << StripTrailingSlashForQuote(normH.substr(0, pos)) << "\"\n";
        }
    }
    rsp << "\"" << StripTrailingSlashForQuote(NormalizeWinPath(srcPath)) << "\"\n";

    std::ostringstream linkRsp;
    linkRsp << "/nologo\n"
            << "/DLL\n"
            << "/OUT:\"" << StripTrailingSlashForQuote(NormalizeWinPath(outDll)) << "\"\n"
            << "\"" << StripTrailingSlashForQuote(objPath) << "\"\n";
    for (const auto& lp : config.libPaths) {
        linkRsp << "/LIBPATH:\"" << StripTrailingSlashForQuote(NormalizeWinPath(lp)) << "\"\n";
    }
    for (const auto& lib : config.linkLibs) {
        linkRsp << "\"" << StripTrailingSlashForQuote(NormalizeWinPath(lib)) << "\"\n";
    }

    std::string writeErr;
    if (!WriteTextFileUtf8Path(rspPath, rsp.str(), writeErr)) {
        log += "ERROR: 写入编译响应文件失败: " + writeErr;
        return false;
    }
    if (!WriteTextFileUtf8Path(linkRspPath, linkRsp.str(), writeErr)) {
        log += "ERROR: 写入链接响应文件失败: " + writeErr;
        return false;
    }

    const std::string normVcvars = NormalizeWinPath(vcvars);
    const std::string v143Ver = DetectV143ToolsetVersion(normVcvars);
    std::ostringstream bat;
    bat << "@echo off\r\n"
        << "chcp 65001 >nul\r\n";
    if (!v143Ver.empty()) {
        bat << "call \"" << normVcvars << "\" -vcvars_ver=" << v143Ver << " >nul\r\n";
        log += "INFO: 使用 MSVC v143 (VS 2022) 工具集: " + v143Ver + "\n";
    } else {
        bat << "call \"" << normVcvars << "\" >nul\r\n";
    }
    bat << "if errorlevel 1 exit /b %errorlevel%\r\n"
        << "cl.exe @\"" << rspPath << "\"\r\n"
        << "if errorlevel 1 exit /b %errorlevel%\r\n"
        << "link.exe @\"" << linkRspPath << "\"\r\n";
    if (!WriteTextFileUtf8Path(batPath, bat.str(), writeErr)) {
        log += "ERROR: 写入编译脚本失败: " + writeErr;
        return false;
    }

    SECURITY_ATTRIBUTES sa{};
    sa.nLength = sizeof(sa);
    sa.bInheritHandle = TRUE;
    HANDLE hRead = NULL, hWrite = NULL;
    if (!CreatePipe(&hRead, &hWrite, &sa, 0)) {
        log += "ERROR: CreatePipe 失败，GetLastError=" + std::to_string(GetLastError()) + "\n";
        return false;
    }
    SetHandleInformation(hRead, HANDLE_FLAG_INHERIT, 0);

    HANDLE hNullIn = CreateFileW(L"NUL", GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                 &sa, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);

    // Attach spawned cmd.exe + cl.exe/link.exe tree to a Job Object so cancel/timeout kills child tools too.
    HANDLE hJob = CreateJobObjectW(nullptr, nullptr);
    if (hJob) {
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION jeli{};
        jeli.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
        SetInformationJobObject(hJob, JobObjectExtendedLimitInformation, &jeli, sizeof(jeli));
    }

    STARTUPINFOW si{};
    si.cb = sizeof(si);
    si.dwFlags = STARTF_USESTDHANDLES;
    si.hStdInput = (hNullIn != INVALID_HANDLE_VALUE) ? hNullIn : nullptr;
    si.hStdOutput = hWrite;
    si.hStdError = hWrite;
    PROCESS_INFORMATION pi{};
    std::string mutableCmd = "cmd.exe /D /C \"" + batPath + "\"";
    log += "CMD: cl.exe @\"" + rspPath + "\"\n";

    std::wstring wCmd = Utf8ToWide(mutableCmd);
    std::wstring wDir = work.empty() ? std::wstring() : Utf8ToWide(NormalizeWinPath(work));
    BOOL ok = CreateProcessW(nullptr, wCmd.empty() ? nullptr : &wCmd[0], nullptr, nullptr, TRUE,
                             CREATE_NO_WINDOW | CREATE_SUSPENDED, nullptr,
                             wDir.empty() ? nullptr : wDir.c_str(),
                             &si, &pi);
    CloseHandle(hWrite);
    if (hNullIn != INVALID_HANDLE_VALUE) CloseHandle(hNullIn);
    if (!ok) {
        log += "ERROR: CreateProcess 失败，GetLastError=" + std::to_string(GetLastError()) + "\n";
        if (hJob) CloseHandle(hJob);
        CloseHandle(hRead);
        return false;
    }
    if (hJob) {
        AssignProcessToJobObject(hJob, pi.hProcess);
    }
    ResumeThread(pi.hThread);

    std::string rawOutput;
    char buf[1024];
    const DWORD waitSliceMs = 50;
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(120);
    bool timedOut = false;
    bool cancelled = false;
    for (;;) {
        if (cancelFlag && cancelFlag->load()) {
            cancelled = true;
            if (hJob) TerminateJobObject(hJob, 1);
            TerminateProcess(pi.hProcess, 1);
            break;
        }
        DWORD available = 0;
        if (!PeekNamedPipe(hRead, nullptr, 0, nullptr, &available, nullptr))
            break;
        if (available > 0) {
            const DWORD want = available < sizeof(buf) ? available : static_cast<DWORD>(sizeof(buf));
            DWORD rd = 0;
            if (!ReadFile(hRead, buf, want, &rd, nullptr) || rd == 0) break;
            rawOutput.append(buf, static_cast<size_t>(rd));
        } else if (WaitForSingleObject(pi.hProcess, waitSliceMs) == WAIT_OBJECT_0) {
            while (PeekNamedPipe(hRead, nullptr, 0, nullptr, &available, nullptr)
                   && available > 0) {
                const DWORD rest = available < sizeof(buf) ? available : static_cast<DWORD>(sizeof(buf));
                DWORD rd = 0;
                if (!ReadFile(hRead, buf, rest, &rd, nullptr) || rd == 0) break;
                rawOutput.append(buf, static_cast<size_t>(rd));
            }
            break;
        }
        if (std::chrono::steady_clock::now() >= deadline) {
            timedOut = true;
            if (hJob) TerminateJobObject(hJob, 1);
            TerminateProcess(pi.hProcess, 1);
            break;
        }
    }
    log += qToUtf8(qDecodeLog(rawOutput));
    if (cancelled) {
        log += "ERROR: 编译已取消\n";
    } else if (timedOut) {
        log += "ERROR: cl.exe 编译超时（120 秒）\n";
    }
    WaitForSingleObject(pi.hProcess, 5000);
    DWORD exitCode = 1;
    GetExitCodeProcess(pi.hProcess, &exitCode);
    CloseHandle(pi.hProcess);
    CloseHandle(pi.hThread);
    if (hJob) CloseHandle(hJob);
    CloseHandle(hRead);

    if (cancelled || timedOut || exitCode != 0) {
        log += "ERROR: cl.exe 退出码 " + std::to_string(exitCode) + "\n";
        if (log.find("LNK1104") != std::string::npos)
            log += "提示：输出 DLL 无法覆盖，通常是该型号的模块在卸载时卡死导致文件仍被占用，"
                   "重启工具后即可重新编译。\n";
        return false;
    }
    std::wstring wOut = Utf8ToWide(outDll);
    if (wOut.empty() || GetFileAttributesW(wOut.c_str()) == INVALID_FILE_ATTRIBUTES) {
        log += "ERROR: 未生成 DLL: " + outDll + "\n";
        return false;
    }
    return true;
}

static bool EnsureDirTreeUtf8(const std::string& utf8Dir) {
    std::wstring w = Utf8ToWide(utf8Dir);
    if (w.empty()) return false;
    // Create intermediate directories
    for (size_t i = 0; i < w.size(); ++i) {
        if (w[i] == L'\\' || w[i] == L'/') {
            if (i == 0) continue;
            // skip "D:" drive root
            if (i == 2 && w[1] == L':') continue;
            wchar_t old = w[i];
            w[i] = L'\0';
            CreateDirectoryW(w.c_str(), nullptr);
            w[i] = old;
        }
    }
    return CreateDirectoryW(w.c_str(), nullptr) != 0 || GetLastError() == ERROR_ALREADY_EXISTS;
}

static bool WriteTextFileUtf8Path(const std::string& utf8Path, const std::string& content, std::string& err) {
    std::wstring w = Utf8ToWide(utf8Path);
    if (w.empty()) {
        err = "路径无效\n";
        return false;
    }
    HANDLE h = CreateFileW(w.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        err = "无法写入文件, GetLastError=" + std::to_string(GetLastError()) + "\n";
        return false;
    }
    DWORD written = 0;
    BOOL ok = WriteFile(h, content.data(), static_cast<DWORD>(content.size()), &written, nullptr);
    CloseHandle(h);
    if (!ok) {
        err = "WriteFile 失败, GetLastError=" + std::to_string(GetLastError()) + "\n";
        return false;
    }
    return true;
}

CompileResult UserCodeHarness::Compile(const UserHarnessConfig& config,
                                        std::shared_ptr<std::atomic<bool>> cancelFlag) {
    CompileResult result;
    Unload();

    if (config.userMainBody.find_first_not_of(" \t\r\n") == std::string::npos) {
        result.log = "ERROR: 用户 main 代码为空。\n";
        return result;
    }

    // 所有测试项共用同一份对象生命周期代码：必须定义 MoModelType 与四个 Mo* 函数
    if (config.userMainBody.find("MoModelType") == std::string::npos
        || config.userMainBody.find("MoCreate") == std::string::npos
        || config.userMainBody.find("MoInit") == std::string::npos
        || config.userMainBody.find("MoStep") == std::string::npos
        || config.userMainBody.find("MoDestroy") == std::string::npos) {
        result.log =
            "ERROR: 代码须定义 MoModelType、MoCreate、MoInit、MoStep、MoDestroy\n";
        return result;
    }

    m_enabledVars.clear();
    std::set<std::string> seenVarNames;
    for (const auto& v : config.randomVars) {
        if (!v.enabled || v.name.empty()) continue;
        std::string varReason;
        if (!IsValidRandomVarName(v.name, &varReason)) {
            result.log += "ERROR: " + varReason + "\n";
            return result;
        }
        if (!seenVarNames.insert(v.name).second) {
            result.log += "ERROR: 存在重复的随机变量名: " + v.name + "\n";
            return result;
        }
        m_enabledVars.push_back(v);
    }
    SetStepParams(config.stepCount, config.stepDt);

    std::string work = config.workDir;
    if (work.empty()) {
        work = qToUtf8(QDir::toNativeSeparators(QDir::tempPath())) + "\\ModelPrecheck_Harness";
    }
    work = qToUtf8(QDir::toNativeSeparators(QFileInfo(qUtf8(work)).absoluteFilePath()));
    if (!EnsureDirTreeUtf8(work)) {
        result.log = "ERROR: 无法创建输出目录: " + work + " (GetLastError=" + std::to_string(GetLastError()) + ")\n";
        // still try if already exists
        std::wstring ww = Utf8ToWide(work);
        DWORD attr = GetFileAttributesW(ww.c_str());
        if (attr == INVALID_FILE_ATTRIBUTES || !(attr & FILE_ATTRIBUTE_DIRECTORY)) {
            return result;
        }
        result.log.clear();
    }

    std::string base = config.outputBaseName.empty() ? "UserHarness" : config.outputBaseName;
    std::string srcPath = work + "\\" + base + ".cpp";
    std::string dllPath = work + "\\" + base + ".dll";
    result.sourcePath = srcPath;

    UserHarnessConfig cfg = config;
    cfg.workDir = work;
    auto makeAbsolute = [](std::vector<std::string>& paths) {
        for (auto& path : paths) {
            path = qToUtf8(QDir::toNativeSeparators(
                QFileInfo(qUtf8(path)).absoluteFilePath()));
        }
    };
    makeAbsolute(cfg.headerPaths);
    makeAbsolute(cfg.includeDirs);
    makeAbsolute(cfg.libPaths);
    for (auto& lib : cfg.linkLibs) {
        const bool hasSlash = lib.find('/') != std::string::npos || lib.find('\\') != std::string::npos;
        if (hasSlash || QFileInfo::exists(qUtf8(lib))) {
            lib = qToUtf8(QDir::toNativeSeparators(QFileInfo(qUtf8(lib)).absoluteFilePath()));
        }
    }

    m_dllSearchDirs.clear();
    std::set<std::string> seen;
    auto addDir = [&](const std::string& d) {
        if (d.empty() || !seen.insert(d).second) return;
        m_dllSearchDirs.push_back(d);
    };
    for (const auto& d : cfg.libPaths) addDir(d);
    for (const auto& d : cfg.includeDirs) addDir(d);
    for (const auto& lib : cfg.linkLibs) {
        size_t pos = lib.find_last_of("/\\");
        if (pos != std::string::npos) addDir(lib.substr(0, pos));
    }

    std::string src = GenerateSource(cfg, m_enabledVars);
    {
        std::string werr;
        if (!WriteTextFileUtf8Path(srcPath, src, werr)) {
            result.log = "ERROR: " + werr;
            return result;
        }
    }

    {
        std::wstring wDll = Utf8ToWide(dllPath);
        if (!wDll.empty()) DeleteFileW(wDll.c_str());
    }
    if (!InvokeCl(cfg, srcPath, dllPath, result.log, cancelFlag)) {
        return result;
    }

    CopyReleaseDependencyDlls(m_dllSearchDirs, work, dllPath, result.log);

    std::string err;
    if (!LoadCompiledDll(dllPath, err)) {
        result.log += err;
        return result;
    }

    result.success = true;
    result.dllPath = dllPath;
    result.log += "SUCCESS: 编译并加载 " + base + ".dll\n";
    return result;
}

bool UserCodeHarness::LoadCompiledDll(const std::string& dllPath, std::string& err) {
    Unload();
    std::string loadError;
    // 加载私有副本且从不卸载：既保证每次都是全新的模块状态，又不会执行被测模块的 DETACH。
    // extraSearchDirs 与 SetDllDirectoryW 在 SehHelper 内受全局互斥锁保护，避免多线程竞态。
    m_hModule = LoadPrivateModuleCopy(dllPath, std::string(), nullptr, &loadError, m_dllSearchDirs);
    if (!m_hModule) {
        err = loadError + "（请确认 models/ 下的第三方 .dll 存在；工具会尝试复制到 Harness 输出目录）\n";
        return false;
    }
    m_pfnRun = reinterpret_cast<FnRunUserTest>(GetProcAddress(m_hModule, "RunUserTest"));
    m_pfnRunEx = reinterpret_cast<FnRunUserTestEx>(GetProcAddress(m_hModule, "RunUserTestEx"));
    if (!m_pfnRun && !m_pfnRunEx) {
        err = "GetProcAddress(RunUserTest) 失败\n";
        Unload();
        return false;
    }
    m_pfnSetTraj = reinterpret_cast<FnSetTrajectoryCapture>(GetProcAddress(m_hModule, "SetTrajectoryCapture"));
    m_pfnGetTrajCount = reinterpret_cast<FnGetTrajectoryCount>(GetProcAddress(m_hModule, "GetTrajectoryCount"));
    m_pfnGetTrajPoint = reinterpret_cast<FnGetTrajectoryPoint>(GetProcAddress(m_hModule, "GetTrajectoryPoint"));
    m_dllPath = dllPath;
    return true;
}

void UserCodeHarness::Unload() {
    // 不调用 FreeLibrary：被测模块的 DETACH 可能死循环并永久占用装载锁（详见 LoadPrivateModuleCopy 注释）。
    m_hModule = NULL;
    m_pfnRun = nullptr;
    m_pfnRunEx = nullptr;
    m_pfnSetTraj = nullptr;
    m_pfnGetTrajCount = nullptr;
    m_pfnGetTrajPoint = nullptr;
    m_dllPath.clear();
}

void UserCodeHarness::SetEnabledRandomVars(const std::vector<RandomVarDef>& vars) {
    m_enabledVars.clear();
    for (const auto& v : vars) {
        if (!v.enabled || v.name.empty()) continue;
        m_enabledVars.push_back(v);
    }
}

RandomValueBlob UserCodeHarness::Sample(uint32_t seed) const {
    return SampleVars(m_enabledVars, seed, 1);
}

typedef int (*FnRunUserTestRaw)(const double*, int, const int*, int, int, double,
                                double*, double*, double*);
typedef int (*FnRunUserTestExRaw)(const double*, int, const int*, int, int, double,
                                  double*, double*, double*, unsigned long*);

static int InvokeRunUserTestRaw(FnRunUserTestRaw fn, const double* d, int nd, const int* iv, int ni,
                                int stepCount, double dt,
                                double* outLat, double* outLon, double* outChecksum,
                                DWORD* outExc) {
    if (!fn) {
        if (outExc) *outExc = static_cast<DWORD>(-1);
        return 0;
    }
    __try {
        if (outExc) *outExc = 0;
        return fn(d, nd, iv, ni, stepCount, dt, outLat, outLon, outChecksum);
    }
    __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        if (outExc) *outExc = c;
        return 0;
    }
}

static int InvokeRunUserTestExRaw(FnRunUserTestExRaw fn, const double* d, int nd, const int* iv, int ni,
                                  int stepCount, double dt,
                                  double* outLat, double* outLon, double* outChecksum,
                                  unsigned long* outInnerSeh, DWORD* outExc) {
    if (!fn) {
        if (outExc) *outExc = static_cast<DWORD>(-1);
        return 0;
    }
    __try {
        if (outExc) *outExc = 0;
        if (outInnerSeh) *outInnerSeh = 0;
        return fn(d, nd, iv, ni, stepCount, dt, outLat, outLon, outChecksum, outInnerSeh);
    }
    __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        if (outExc) *outExc = c;
        return 0;
    }
}

static bool SafeSetTraj(void (*fn)(int), int on) {
    __try {
        fn(on);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        return false;
    }
}

static bool SafeGetTrajCount(int (*fn)(), int* outCount) {
    __try {
        *outCount = fn();
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        *outCount = 0;
        return false;
    }
}

static bool SafeGetTrajPoint(int (*fn)(int, double*, double*), int idx, double* lat, double* lon) {
    __try {
        return fn(idx, lat, lon) != 0;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        DWORD c = GetExceptionCode();
        if (c == EXCEPTION_STACK_OVERFLOW) _resetstkoflw();
        return false;
    }
}

void UserCodeHarness::SetStepParams(int stepCount, double stepDt) {
    m_stepCount = stepCount > 0 ? stepCount : 1;
    m_stepDt = (std::isfinite(stepDt) && stepDt > 0.0) ? stepDt : 0.02;
}

bool UserCodeHarness::RunOnce(const RandomValueBlob& values,
                             int* outUserReturn,
                             bool* outSeh,
                             std::string& err,
                             double* outFinalLat,
                             double* outFinalLon,
                             double* outChecksum) const {
    if (!m_pfnRun && !m_pfnRunEx) {
        err = "Harness DLL 未加载";
        return false;
    }
    DWORD exc = 0;
    unsigned long innerSeh = 0;
    int ret = 0;
    if (m_pfnRunEx) {
        ret = InvokeRunUserTestExRaw(
            reinterpret_cast<FnRunUserTestExRaw>(m_pfnRunEx),
            values.doubles.empty() ? nullptr : values.doubles.data(),
            static_cast<int>(values.doubles.size()),
            values.ints.empty() ? nullptr : values.ints.data(),
            static_cast<int>(values.ints.size()),
            m_stepCount, m_stepDt,
            outFinalLat, outFinalLon, outChecksum,
            &innerSeh, &exc);
    } else {
        ret = InvokeRunUserTestRaw(
            reinterpret_cast<FnRunUserTestRaw>(m_pfnRun),
            values.doubles.empty() ? nullptr : values.doubles.data(),
            static_cast<int>(values.doubles.size()),
            values.ints.empty() ? nullptr : values.ints.data(),
            static_cast<int>(values.ints.size()),
            m_stepCount, m_stepDt,
            outFinalLat, outFinalLon, outChecksum,
            &exc);
    }

    const unsigned long effectiveSeh = (exc != 0) ? static_cast<unsigned long>(exc) : innerSeh;
    if (effectiveSeh != 0) {
        if (outSeh) *outSeh = true;
        char hexBuf[32];
        std::snprintf(hexBuf, sizeof(hexBuf), "0x%08lX", effectiveSeh);
        err = std::string("SEH 异常 ") + hexBuf;
        return false;
    }
    if (outSeh) *outSeh = false;
    if (outUserReturn) *outUserReturn = ret;
    return true;
}

bool UserCodeHarness::SetTrajectoryCapture(bool enabled) const {
    if (!m_pfnSetTraj) return false;
    return SafeSetTraj(m_pfnSetTraj, enabled ? 1 : 0);
}

bool UserCodeHarness::FetchTrajectory(std::vector<TrajectorySample>& out) const {
    out.clear();
    if (!m_pfnGetTrajCount || !m_pfnGetTrajPoint) return false;
    int n = 0;
    if (!SafeGetTrajCount(m_pfnGetTrajCount, &n) || n <= 0) return true;
    out.reserve(static_cast<size_t>(n));
    for (int i = 0; i < n; ++i) {
        TrajectorySample s;
        if (!SafeGetTrajPoint(m_pfnGetTrajPoint, i, &s.lat, &s.lon)) continue;
        out.push_back(s);
    }
    return true;
}
