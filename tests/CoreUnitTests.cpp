// Comprehensive unit tests for core bug fixes and regressions.
// Build: cmake --build build --config Release --target CoreUnitTests
#include "../src/core/PeAnalyzer.h"
#include "../src/core/LibAnalyzer.h"
#include "../src/core/HeaderAnalyzer.h"
#include "../src/core/FunctionalVerifier.h"
#include "../src/core/TimeScaleTester.h"
#include "../src/core/PrecheckSummary.h"
#include "../src/core/ReportGenerator.h"
#include "../src/core/UserCodeHarness.h"
#include "../src/utils/SehHelper.h"
#include "../src/utils/QtEncoding.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QTextStream>
#include <algorithm>
#include <cmath>
#include <limits>
#include <string>
#include <vector>

namespace {

int g_failures = 0;

void Check(bool cond, const QString& msg, QTextStream& out) {
    if (!cond) {
        out << "FAIL: " << msg << Qt::endl;
        ++g_failures;
    } else {
        out << "PASS: " << msg << Qt::endl;
    }
}

void WriteFileText(const QString& path, const QByteArray& content) {
    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile f(path);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(content);
        f.close();
    }
}

} // namespace

int main(int argc, char* argv[]) {
    QCoreApplication app(argc, argv);
    QTextStream out(stdout);
    out.setCodec("UTF-8");

    const QString sampleRoot = (argc >= 2)
        ? QString::fromLocal8Bit(argv[1])
        : QCoreApplication::applicationDirPath() + QStringLiteral("/sample_models");

    // 1. PeAnalyzer: ApiSet virtual DLL check + export RVA + isDebugCrt
    {
        Check(PeAnalyzer::IsApiSetDll("api-ms-win-crt-runtime-l1-1-0.dll"),
              QStringLiteral("PeAnalyzer recognizes api-ms-win-* virtual DLL"), out);
        Check(PeAnalyzer::IsApiSetDll("EXT-MS-WIN-CORE-WINRT-L1-1-0.DLL"),
              QStringLiteral("PeAnalyzer recognizes ext-ms-win-* case-insensitively"), out);
        Check(!PeAnalyzer::IsApiSetDll("my_custom_model.dll"),
              QStringLiteral("PeAnalyzer does not treat regular DLL as ApiSet"), out);

        const QString tcPassDir = QDir(sampleRoot).filePath(QStringLiteral("TcPass_A"));
        const ModelPackageFiles pkg = PackageScanner::ScanPackageDirectory(qToUtf8(tcPassDir));
        if (!pkg.releaseDllFiles.empty()) {
            const PeAnalysisReport peRel = PeAnalyzer::AnalyzeDll(
                pkg.releaseDllFiles.front(), { qToUtf8(tcPassDir) }, {});
            Check(peRel.overallPass, QStringLiteral("TcPass_A Release PE overallPass"), out);
            Check(!peRel.isDebugCrt, QStringLiteral("TcPass_A Release DLL has isDebugCrt == false"), out);
            bool anyNonZeroRva = false;
            for (const auto& exp : peRel.exportedSymbols) {
                if (exp.rva != 0) anyNonZeroRva = true;
            }
            Check(anyNonZeroRva, QStringLiteral("TcPass_A Release export RVA populated (> 0)"), out);
        } else {
            Check(false, QStringLiteral("TcPass_A Release DLL present"), out);
        }

        if (!pkg.debugDllFiles.empty()) {
            const PeAnalysisReport peDbg = PeAnalyzer::AnalyzeDll(
                pkg.debugDllFiles.front(), { qToUtf8(tcPassDir) }, {});
            Check(peDbg.isDebugCrt, QStringLiteral("TcPass_A Debug DLL has isDebugCrt == true"), out);
        }
    }

    // 2. HeaderAnalyzer: multi-member ctor initializer list + nested namespaces
    {
        QTemporaryDir tmp;
        Check(tmp.isValid(), QStringLiteral("Temp dir created for HeaderAnalyzer tests"), out);
        if (tmp.isValid()) {
            const QString ctorHdr = tmp.filePath(QStringLiteral("ctor.h"));
            WriteFileText(ctorHdr,
                          "#pragma once\n"
                          "class Foo {\n"
                          "public:\n"
                          "    int a; int b;\n"
                          "    Foo();\n"
                          "};\n"
                          "inline Foo::Foo() : a(1), b(2) {}\n");
            const auto repCtor = HeaderAnalyzer::AnalyzeHeaderSet({ qToUtf8(ctorHdr) });
            Check(repCtor.odrConflictCount == 0,
                  QStringLiteral("Multi-member inline ctor initializer list does not trigger ODR_CONFLICT"), out);

            const QString ns1 = tmp.filePath(QStringLiteral("ns1.h"));
            const QString ns2 = tmp.filePath(QStringLiteral("ns2.h"));
            WriteFileText(ns1, "namespace A { namespace B { struct S { int x; }; } }\n");
            WriteFileText(ns2, "namespace A { namespace B { struct S { int x; }; } }\n");
            const auto repNs = HeaderAnalyzer::AnalyzeHeaderSet({ qToUtf8(ns1), qToUtf8(ns2) });
            Check(repNs.duplicateTypeCount == 1 && !repNs.overallPass,
                  QStringLiteral("Nested namespace duplicate A::B::S detected"), out);
            bool sawQualified = false;
            for (const auto& issue : repNs.issues) {
                if (issue.symbol == "A::B::S") sawQualified = true;
            }
            Check(sawQualified, QStringLiteral("Duplicate symbol reported as A::B::S"), out);
        }
    }

    // 3. FunctionalVerifier: frame-0 NaN angle stats & non-monotonic sim_time
    {
        std::vector<WeaponModelOutput> hist(4);
        for (int i = 0; i < 4; ++i) {
            hist[i].sim_time = i * 0.1;
            hist[i].lat = 30.0 + i * 0.001;
            hist[i].lon = 110.0 + i * 0.001;
            hist[i].alt = 1000.0;
            hist[i].vx = 100.0;
            hist[i].pitch = 30.0;
            hist[i].roll = 0.0;
            hist[i].yaw = 45.0;
        }
        hist[0].pitch = std::numeric_limits<double>::quiet_NaN();
        hist[2].sim_time = hist[1].sim_time; // stalled time
        const auto rep = FunctionalVerifier::VerifyTrajectory(hist);
        Check(rep.nanOrInfCount == 1, QStringLiteral("FunctionalVerifier counts NaN frame"), out);
        Check(rep.nonMonotonicTimeCount == 1, QStringLiteral("FunctionalVerifier detects non-increasing sim_time"), out);
        Check(rep.isDegreeUnit, QStringLiteral("FunctionalVerifier identifies 30/45 deg despite NaN frame 0"), out);
    }

    // 4. PrecheckSummary & ReportGenerator: abortedDueToMemory & 0-step CANCELLED
    {
        FleetSessionReport fleet;
        fleet.timestamp = "2026-12-31 10:00:00";
        fleet.perfReport.realtimeVerdict = "PASS";
        fleet.perfReport.totalSteps = 100;
        fleet.perfReport.completedSteps = 50;
        fleet.perfReport.abortedDueToMemory = true;
        fleet.perfReport.memoryDeltaMB = 260.0;
        fleet.perfReport.memoryLeakRateMBPer10k = 52000.0;

        const PrecheckSummaryBoard board = PrecheckSummary::BuildFromFleet(fleet);
        const TestItemResult* memItem = board.findById("memory");
        Check(memItem && memItem->state == TestItemState::Fail,
              QStringLiteral("PrecheckSummary marks memory FAIL when abortedDueToMemory"), out);

        const std::string html = ReportGenerator::GenerateFleetHtml(fleet);
        Check(html.find("FAIL (超限中止)") != std::string::npos,
              QStringLiteral("ReportGenerator renders FAIL (超限中止) for aborted memory"), out);
        Check(html.find(">FAIL</span>") != std::string::npos,
              QStringLiteral("ReportGenerator top badge is FAIL when abortedDueToMemory"), out);

        FleetSessionReport cancelFleet;
        cancelFleet.perfReport.realtimeVerdict = "CANCELLED";
        cancelFleet.perfReport.completedSteps = 0;
        const PrecheckSummaryBoard cancelBoard = PrecheckSummary::BuildFromFleet(cancelFleet);
        const TestItemResult* pItem = cancelBoard.findById("perf");
        Check(pItem && pItem->state == TestItemState::Skipped,
              QStringLiteral("PrecheckSummary marks CANCELLED perf as Skipped"), out);
    }

    // 5. UserCodeHarness::IsValidRandomVarName
    {
        Check(!UserCodeHarness::IsValidRandomVarName("class"),
              QStringLiteral("Reject C++ keyword 'class'"), out);
        Check(!UserCodeHarness::IsValidRandomVarName("double"),
              QStringLiteral("Reject C++ keyword 'double'"), out);
        Check(!UserCodeHarness::IsValidRandomVarName("123abc"),
              QStringLiteral("Reject identifier starting with digit"), out);
        Check(UserCodeHarness::IsValidRandomVarName("init_lat"),
              QStringLiteral("Accept valid identifier 'init_lat'"), out);
    }

    // 6. UserCodeHarness::CopyReleaseDependencyDlls prefers Release over Debug
    {
        QTemporaryDir tmp;
        if (tmp.isValid()) {
            const QString dbgDll = tmp.filePath(QStringLiteral("models/debug/Foo.dll"));
            const QString relDll = tmp.filePath(QStringLiteral("models/release/Foo.dll"));
            const QString destDir = tmp.filePath(QStringLiteral("out"));
            QDir().mkpath(destDir);
            WriteFileText(dbgDll, "DEBUG_CONTENT");
            WriteFileText(relDll, "RELEASE_CONTENT");

            std::string log;
            UserCodeHarness::CopyReleaseDependencyDlls(
                { qToUtf8(tmp.filePath(QStringLiteral("models"))) },
                qToUtf8(destDir),
                qToUtf8(QDir(destDir).filePath(QStringLiteral("Harness.dll"))),
                log);

            QFile copied(QDir(destDir).filePath(QStringLiteral("Foo.dll")));
            QByteArray got;
            if (copied.open(QIODevice::ReadOnly)) got = copied.readAll();
            Check(got == "RELEASE_CONTENT",
                  QStringLiteral("CopyReleaseDependencyDlls copies Release Foo.dll instead of Debug"), out);
        }
    }

    // 7. SehHelper::NormalizeWinPath converts slashes cleanly
    {
        const std::string norm = NormalizeWinPath("C:/Temp/dir//sub/foo.dll");
        Check(norm.find('/') == std::string::npos && norm.find("\\\\") == std::string::npos,
              QStringLiteral("NormalizeWinPath removes forward slashes and duplicate backslashes"), out);
    }

    // 8. LibAnalyzer: token-boundary symbol matching (Model_Init must not match Model_InitEx)
    {
        QTemporaryDir tmp;
        if (tmp.isValid()) {
            const QString libPath = tmp.filePath(QStringLiteral("fake.lib"));
            QByteArray fakeLib("!<arch>\n");
            fakeLib.append("Model_InitEx_symbol_here");
            WriteFileText(libPath, fakeLib);
            const auto lr = LibAnalyzer::AnalyzeLib(qToUtf8(libPath), { "Model_Init", "Model_InitEx_symbol_here" });
            Check(std::find(lr.foundSymbols.begin(), lr.foundSymbols.end(), "Model_Init") == lr.foundSymbols.end(),
                  QStringLiteral("LibAnalyzer does not falsely match prefix 'Model_Init' inside 'Model_InitEx_symbol_here'"), out);
            Check(std::find(lr.foundSymbols.begin(), lr.foundSymbols.end(), "Model_InitEx_symbol_here") != lr.foundSymbols.end(),
                  QStringLiteral("LibAnalyzer matches exact symbol token"), out);
        }
    }

    // 9. TimeScaleTester::ParseMultipliers
    {
        const std::vector<double> parsed = TimeScaleTester::ParseMultipliers("50, 1, 10, 5, 10, -2, abc");
        const std::vector<double> expected = { 1.0, 5.0, 10.0, 50.0 };
        Check(parsed == expected,
              QStringLiteral("TimeScaleTester::ParseMultipliers sorts, deduplicates, and filters invalid tokens"), out);
        const std::vector<double> defaults = TimeScaleTester::ParseMultipliers("");
        const std::vector<double> expectedDef = { 1.0, 5.0, 10.0, 20.0, 50.0 };
        Check(defaults == expectedDef,
              QStringLiteral("TimeScaleTester::ParseMultipliers returns default 5 multipliers on empty input"), out);
    }

    // 10. Static CRT (/MT) detection & PrecheckSummary warning
    {
        const QString crtMdDir = QDir(sampleRoot).filePath(QStringLiteral("CrtMd_A"));
        const QString crtMtDir = QDir(sampleRoot).filePath(QStringLiteral("CrtMt_B"));
        const ModelPackageFiles pkgMd = PackageScanner::ScanPackageDirectory(qToUtf8(crtMdDir));
        const ModelPackageFiles pkgMt = PackageScanner::ScanPackageDirectory(qToUtf8(crtMtDir));
        if (!pkgMd.releaseDllFiles.empty()) {
            const PeAnalysisReport peMd = PeAnalyzer::AnalyzeDll(pkgMd.releaseDllFiles.front(), { qToUtf8(crtMdDir) }, {});
            Check(!peMd.isStaticCrt, QStringLiteral("CrtMd_A Release DLL has isStaticCrt == false"), out);
        } else {
            Check(false, QStringLiteral("CrtMd_A Release DLL present"), out);
        }
        if (!pkgMt.releaseDllFiles.empty()) {
            const PeAnalysisReport peMt = PeAnalyzer::AnalyzeDll(pkgMt.releaseDllFiles.front(), { qToUtf8(crtMtDir) }, {});
            Check(peMt.isStaticCrt, QStringLiteral("CrtMt_B Release DLL has isStaticCrt == true"), out);
        } else {
            Check(false, QStringLiteral("CrtMt_B Release DLL present"), out);
        }

        FleetSessionReport crtFleet;
        DualBuildPrecheckReport modelRep;
        modelRep.modelName = "StaticCrtModel";
        CombinedPrecheckReport dllRep;
        dllRep.dllPath = "foo.dll";
        dllRep.peReport.filePath = "foo.dll";
        dllRep.peReport.overallPass = true;
        dllRep.peReport.isArchMatch = true;
        dllRep.peReport.isDebugCrt = false;
        dllRep.peReport.isStaticCrt = true;
        modelRep.dllReports.push_back(dllRep);
        crtFleet.modelReports.push_back(modelRep);
        const PrecheckSummaryBoard crtBoard = PrecheckSummary::BuildFromFleet(crtFleet);
        const TestItemResult* peItem = crtBoard.findById("dll_pe");
        Check(peItem && peItem->state == TestItemState::Warn,
              QStringLiteral("PrecheckSummary marks dll_pe as Warn for static CRT (/MT)"), out);
    }

    if (g_failures > 0) {
        out << "TESTS FAILED: " << g_failures << Qt::endl;
        return 1;
    }
    out << "ALL TESTS PASSED" << Qt::endl;
    return 0;
}
