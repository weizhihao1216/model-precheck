// Smoke: run PackageScanner + Header/Lib/PE analyzers on all sample_models
// without Qt UI. Build: cmake --build build --config Release --target StaticPrecheckSmoke
#include "../src/core/PackageScanner.h"
#include "../src/utils/SehHelper.h"
#include "../src/core/HeaderAnalyzer.h"
#include "../src/core/LibAnalyzer.h"
#include "../src/core/PeAnalyzer.h"
#include "../src/core/FunctionalVerifier.h"
#include "../src/utils/QtEncoding.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTextStream>
#include <string>
#include <vector>

static bool AnalyzePackage(const QString& pkgDir,
                           std::vector<std::string>& outAllHeaders,
                           QTextStream& out) {
    bool ok = true;
    const QString name = QDir(pkgDir).dirName();
    out << "==== " << pkgDir << Qt::endl;
    out.flush();
    ModelPackageFiles pkg = PackageScanner::ScanPackageDirectory(qToUtf8(pkgDir));
    out << "  headers=" << pkg.allHeaderFiles.size()
        << " libs=" << pkg.allLibFiles.size()
        << " dlls=" << pkg.allDllFiles.size() << Qt::endl;
    out.flush();

    outAllHeaders.insert(outAllHeaders.end(),
                         pkg.allHeaderFiles.begin(), pkg.allHeaderFiles.end());

    bool allHdrPass = !pkg.allHeaderFiles.empty();
    for (const auto& h : pkg.allHeaderFiles) {
        out << "  HDR " << qUtf8(h) << Qt::endl;
        out.flush();
        const auto hr = HeaderAnalyzer::AnalyzeHeader(h);
        if (!hr.overallPass) allHdrPass = false;
    }
    out << "  HDR-SET..." << Qt::endl;
    out.flush();
    (void)HeaderAnalyzer::AnalyzeHeaderSet(pkg.allHeaderFiles);

    bool allLibPass = !pkg.allLibFiles.empty();
    for (const auto& l : pkg.allLibFiles) {
        out << "  LIB " << qUtf8(l) << Qt::endl;
        out.flush();
        const auto lr = LibAnalyzer::AnalyzeLib(l);
        if (!lr.overallPass) allLibPass = false;
    }
    bool allPePass = !pkg.allDllFiles.empty();
    for (const auto& d : pkg.allDllFiles) {
        out << "  PE  " << qUtf8(d) << Qt::endl;
        out.flush();
        std::vector<std::string> search;
        search.push_back(qToUtf8(pkgDir));
        const auto pr = PeAnalyzer::AnalyzeDll(d, search, {});
        if (!pr.overallPass) allPePass = false;
    }

    if (name == QStringLiteral("TcPass_A") && (!allHdrPass || !allLibPass || !allPePass)) {
        out << "FAIL: TcPass_A expected header/lib/PE PASS (hdr=" << allHdrPass
            << " lib=" << allLibPass << " pe=" << allPePass << ")" << Qt::endl;
        ok = false;
    }
    if (name == QStringLiteral("ReleaseOnly_A")) {
        if (pkg.releaseDllFiles.empty() || pkg.releaseLibFiles.empty()
            || !pkg.debugDllFiles.empty() || !pkg.debugLibFiles.empty()) {
            out << "FAIL: ReleaseOnly_A release/debug classification mismatch" << Qt::endl;
            ok = false;
        }
    }
    out << "  OK " << name << Qt::endl;
    out.flush();
    return ok;
}

int main(int argc, char** argv) {
    QCoreApplication app(argc, argv);
    QTextStream out(stdout);
    out.setCodec("UTF-8");

    QString root = QCoreApplication::applicationDirPath() + "/sample_models";
    if (argc >= 2) root = QString::fromLocal8Bit(argv[1]);
    out << "Root: " << root << Qt::endl;

    QDir dir(root);
    if (!dir.exists()) {
        out << "FAIL: root missing" << Qt::endl;
        return 2;
    }
    CleanupPrivateModuleCopies(dir.absolutePath().toUtf8().toStdString());

    const QFileInfoList pkgs = dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    std::vector<std::string> allHeaders;
    int failures = 0;
    for (const QFileInfo& fi : pkgs) {
        if (!AnalyzePackage(fi.absoluteFilePath(), allHeaders, out)) {
            ++failures;
        }
    }

    out << "CROSS headers=" << allHeaders.size() << Qt::endl;
    out.flush();
    (void)HeaderAnalyzer::AnalyzeHeaderSet(allHeaders);

    // Pair conflict regression checks
    auto checkPair = [&](const QString& a, const QString& b, bool expectPass) {
        if (!QDir(dir.filePath(a)).exists() || !QDir(dir.filePath(b)).exists()) return;
        const auto pa = PackageScanner::ScanPackageDirectory(qToUtf8(dir.filePath(a)));
        const auto pb = PackageScanner::ScanPackageDirectory(qToUtf8(dir.filePath(b)));
        std::vector<std::string> pairHeaders = pa.allHeaderFiles;
        pairHeaders.insert(pairHeaders.end(), pb.allHeaderFiles.begin(), pb.allHeaderFiles.end());
        const auto rep = HeaderAnalyzer::AnalyzeHeaderSet(pairHeaders);
        if (rep.overallPass != expectPass) {
            out << "FAIL: Pair " << a << "+" << b << " expected overallPass="
                << expectPass << " got=" << rep.overallPass << Qt::endl;
            ++failures;
        }
    };
    checkPair(QStringLiteral("HeaderClash_A"), QStringLiteral("HeaderClash_B"), false);
    checkPair(QStringLiteral("TcPass_A"), QStringLiteral("TcPass_C"), true);

    // Synthetic HeaderAnalyzer regression checks (Batch 1)
    {
        QTemporaryDir tmp;
        if (tmp.isValid()) {
            const QString hdrPath = tmp.filePath(QStringLiteral("synthetic.h"));
            QFile f(hdrPath);
            if (f.open(QIODevice::WriteOnly | QIODevice::Text)) {
                f.write("#pragma once\n"
                        "QT_CHARTS_USE_NAMESPACE\n"
                        "inline void* makePtr() { return nullptr; }\n");
                f.close();
                const auto syn = HeaderAnalyzer::AnalyzeHeaderSet({ qToUtf8(hdrPath) });
                if (syn.namespacePollutionCount <= 0) {
                    out << "FAIL: QT_CHARTS_USE_NAMESPACE was not flagged as namespace pollution" << Qt::endl;
                    ++failures;
                }
                if (syn.odrConflictCount != 0) {
                    out << "FAIL: inline void* makePtr() falsely triggered ODR_CONFLICT" << Qt::endl;
                    ++failures;
                }
            }
        }
    }

    // Test FunctionalVerifier angle unit heuristic
    {
        std::vector<WeaponModelOutput> levelFlight(10);
        for (int i = 0; i < 10; ++i) {
            levelFlight[i].sim_time = i * 0.1;
            levelFlight[i].lat = 30.0 + i * 0.001;
            levelFlight[i].lon = 110.0 + i * 0.001;
            levelFlight[i].alt = 1000.0;
            levelFlight[i].vx = 300.0;
            levelFlight[i].pitch = 2.0;
            levelFlight[i].yaw = 1.5;
            levelFlight[i].roll = 0.0;
        }
        auto repLevel = FunctionalVerifier::VerifyTrajectory(levelFlight);
        if (!repLevel.isDegreeUnit || !repLevel.warnings.empty()) {
            out << "FAIL: Level flight false positive warning on degrees: isDegree="
                << repLevel.isDegreeUnit << " warns=" << repLevel.warnings.size() << Qt::endl;
            return 3;
        }

        std::vector<WeaponModelOutput> radWrap(10);
        for (int i = 0; i < 10; ++i) {
            radWrap[i].sim_time = i * 0.1;
            radWrap[i].lat = 30.0;
            radWrap[i].lon = 110.0;
            radWrap[i].alt = 1000.0;
            radWrap[i].vx = 300.0;
            radWrap[i].pitch = 0.05;
            radWrap[i].yaw = (i < 5) ? 3.10 : -3.10;
        }
        auto repWrap = FunctionalVerifier::VerifyTrajectory(radWrap);
        if (repWrap.isDegreeUnit || repWrap.warnings.empty()) {
            out << "FAIL: Radian wrap not detected!" << Qt::endl;
            return 4;
        }

        out << "VERIFY_TRAJECTORY: PASS (level-flight degree & radian wrap tests passed)" << Qt::endl;
    }

    if (failures > 0) {
        out << "FAILED: " << failures << " regression check(s) failed" << Qt::endl;
        return 1;
    }
    out << "ALL DONE" << Qt::endl;
    return 0;
}
