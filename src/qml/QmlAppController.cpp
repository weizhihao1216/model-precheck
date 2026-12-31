#include "QmlAppController.h"
#include "QmlPrecheckRunner.h"
#include "../utils/QtEncoding.h"

#include <algorithm>
#include <cmath>
#include <memory>
#include <QDateTime>
#include <QCoreApplication>
#include <QDir>
#include <QDesktopServices>
#include <QFile>
#include <QFileDialog>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QPointer>
#include <QRegularExpression>
#include <QSaveFile>
#include <QTime>
#include <QUrl>
#include <QQuickTextDocument>
#include <QTextDocument>
#include <QThread>

#include "core/ConcurrencyTester.h"
#include "core/DllLoader.h"
#include "core/FunctionalVerifier.h"
#include "core/TimeScaleTester.h"
#include "core/HeaderAnalyzer.h"
#include "core/LibAnalyzer.h"
#include "core/PackageScanner.h"
#include "core/ReportGenerator.h"
#include "utils/SehHelper.h"
#include "core/PeAnalyzer.h"
#include "core/PerfProfiler.h"
#include "core/SessionStore.h"
#include "core/FleetSingleThreadMultiObjectTester.h"
#include "core/MultiObjectHarness.h"
#include "core/SingleThreadMultiObjectTester.h"
#include "core/UserCodeHarness.h"
#include "ui/CppSyntaxHighlighter.h"

namespace {

bool IsCompiled(const SessionModelSnapshot& model) {
    return model.status == QString::fromUtf8("已加载")
        || (!model.lastUserHarnessDll.isEmpty()
            && QFileInfo::exists(model.lastUserHarnessDll));
}

QString DisplayName(const SessionModelSnapshot& model, int index) {
    const QString name = model.name.trimmed();
    return name.isEmpty() ? QString::fromUtf8("型号 %1").arg(index + 1) : name;
}

// 取编译日志最后一行非空内容作为状态栏的一句话结论
// （cl.exe 的最后一行通常就是失败根因），日志全文另在页面右侧面板展示。
QString LastLogLine(const QString& log) {
    const QStringList lines = log.split('\n');
    for (int i = static_cast<int>(lines.size()) - 1; i >= 0; --i) {
        const QString line = lines.at(i).trimmed();
        if (!line.isEmpty())
            return line;
    }
    return QString::fromUtf8("请检查模型包和 UserMain 代码。");
}

// 日志里那条 CMD: 命令行有上千字符，会把真正的报错挤到屏幕外；
// 展示时把它挪到末尾，让用户一眼先看到编译器的错误。
QString ReorderLogForDisplay(const QString& log) {
    const QStringList lines = log.split('\n');
    QStringList head;
    QStringList commands;
    for (const QString& line : lines) {
        if (line.startsWith(QStringLiteral("CMD:")))
            commands << line;
        else
            head << line;
    }
    if (commands.isEmpty())
        return log;
    return (head.join('\n').trimmed() + QStringLiteral("\n\n")
            + commands.join('\n')).trimmed();
}

std::vector<RandomVarDef> DefaultRandomVars() {
    std::vector<RandomVarDef> vars;
    auto append = [&vars](const char* name, double minimum, double maximum) {
        RandomVarDef value;
        value.name = name;
        value.minValue = minimum;
        value.maxValue = maximum;
        value.enabled = true;
        vars.push_back(value);
    };
    append("lat", 20.0, 50.0);
    append("lon", 100.0, 130.0);
    append("alt", 1000.0, 8000.0);
    append("speed", 200.0, 800.0);
    return vars;
}

QString SafeFolderName(QString name, int index) {
    name = name.trimmed();
    name.replace(QRegularExpression(QStringLiteral("[^A-Za-z0-9_.-]+")),
                 QStringLiteral("_"));
    return name.isEmpty() ? QStringLiteral("model_%1").arg(index + 1) : name;
}

QVariantList EnrichResultItems(const QVariantList& items) {
    QVariantList enriched;
    for (const QVariant& value : items) {
        QVariantMap row = value.toMap();
        const QString id = row.value(QStringLiteral("id")).toString();
        QString category = QString::fromUtf8("其他检查");
        if (id == QStringLiteral("header") || id == QStringLiteral("header_conflict"))
            category = QString::fromUtf8("接口与头文件");
        else if (id == QStringLiteral("lib") || id == QStringLiteral("dll_pe")
                 || id == QStringLiteral("build_config") || id == QStringLiteral("dll_load"))
            category = QString::fromUtf8("模型包与依赖");
        else if (id == QStringLiteral("perf") || id == QStringLiteral("memory")
                 || id == QStringLiteral("trajectory"))
            category = QString::fromUtf8("性能与运行");
        else if (id == QStringLiteral("multimodel") || id == QStringLiteral("multithread")
                 || id == QStringLiteral("multiobject"))
            category = QString::fromUtf8("并发与隔离");
        row.insert(QStringLiteral("category"), category);

        const QString state = row.value(QStringLiteral("state")).toString();
        if (state == QString::fromUtf8("未通过")) {
            row.insert(QStringLiteral("priority"), QString::fromUtf8("高"));
            row.insert(QStringLiteral("suggestion"),
                       QString::fromUtf8("建议先修复此项，再重新执行一键预检。"));
        } else if (state == QString::fromUtf8("警告")) {
            row.insert(QStringLiteral("priority"), QString::fromUtf8("中"));
            row.insert(QStringLiteral("suggestion"),
                       QString::fromUtf8("建议确认使用场景是否可接受该风险。"));
        } else if (state == QString::fromUtf8("通过")) {
            row.insert(QStringLiteral("priority"), QString::fromUtf8("无"));
            row.insert(QStringLiteral("suggestion"), QString::fromUtf8("无需处理。"));
        } else {
            row.insert(QStringLiteral("priority"), QString::fromUtf8("待检查"));
            row.insert(QStringLiteral("suggestion"),
                       QString::fromUtf8("满足检查条件后重新执行一键预检。"));
        }
        enriched.append(row);
    }
    return enriched;
}

} // namespace

QmlAppController::QmlAppController(QObject* parent)
    : QObject(parent) {
    m_toolchainPath = QString::fromUtf8(UserCodeHarness::FindVcVars64Bat().c_str());
    refresh();
    loadResultSnapshot();
    loadReportHistory();
}

QmlAppController::~QmlAppController() {
    if (m_precheckCancelFlag) {
        m_precheckCancelFlag->store(true);
    }
    if (m_compileCancelFlag) {
        m_compileCancelFlag->store(true);
    }
    if (m_specialtyCancelFlag) {
        m_specialtyCancelFlag->store(true);
    }
    auto stopThread = [](QThread* t) {
        if (t && t->isRunning()) {
            t->quit();
            if (!t->wait(3000)) {
                // Detach hung thread so ~QObject does not abort; process exits via TerminateProcess if DLL was loaded.
                t->setParent(nullptr);
            }
        }
    };
    stopThread(m_precheckThread);
    stopThread(m_compileThread);
    stopThread(m_multiObjectThread);
    stopThread(m_specialtyThread);
}

void QmlAppController::refresh() {
    if (isAnyTaskBusy()) return;
    invalidatePackageScanCache();
    ++m_modelSyncRevision;
    m_snapshot = SessionSnapshot();
    m_restoreSnapshot = SessionSnapshot();
    m_restorePending = false;
    m_hasSnapshot = false;
    QString error;
    SessionSnapshot loaded;
    if (SessionStore::Exists() && SessionStore::Load(loaded, &error)) {
        m_hasSnapshot = true;
        if (!loaded.models.empty()) {
            m_restoreSnapshot = loaded;
            m_restorePending = true;
        } else {
            m_snapshot = loaded;
        }
    }
    for (auto& model : m_snapshot.models) {
        if (model.userMainBody.trimmed().isEmpty()) {
            model.userMainBody = QString::fromUtf8(
                UserCodeHarness::DefaultUserMainTemplate().c_str());
        }
        // 旧会话里没设过判定容差（0）的型号，统一补上默认值。
        if (model.multiObjectTolerance <= 0.0)
            model.multiObjectTolerance = kDefaultMultiObjectTolerance;
    }
    rebuildDashboardFromSnapshot();
    emit settingsChanged();
    emit restoreStateChanged();
}

void QmlAppController::acceptSessionRestore() {
    if (isAnyTaskBusy() || !m_restorePending) return;
    invalidatePackageScanCache();
    ++m_modelSyncRevision;
    m_snapshot = m_restoreSnapshot;
    for (auto& model : m_snapshot.models) {
        if (model.userMainBody.trimmed().isEmpty()) {
            model.userMainBody = QString::fromUtf8(
                UserCodeHarness::DefaultUserMainTemplate().c_str());
        }
        // 旧会话里没设过判定容差（0）的型号，统一补上默认值。
        if (model.multiObjectTolerance <= 0.0)
            model.multiObjectTolerance = kDefaultMultiObjectTolerance;
    }
    m_restoreSnapshot = SessionSnapshot();
    m_restorePending = false;
    rebuildDashboardFromSnapshot();
    emit settingsChanged();
    emit restoreStateChanged();
}

void QmlAppController::skipSessionRestore() {
    if (isAnyTaskBusy() || !m_restorePending) return;
    invalidatePackageScanCache();
    ++m_modelSyncRevision;
    m_snapshot = SessionSnapshot();
    m_restoreSnapshot = SessionSnapshot();
    m_restorePending = false;
    m_hasSnapshot = false;
    rebuildDashboardFromSnapshot();
    emit settingsChanged();
    emit restoreStateChanged();
}

void QmlAppController::rebuildDashboardFromSnapshot() {
    m_models.clear();
    m_compiledCount = 0;
    m_readiness = 0;
    m_sessionLabel = m_snapshot.savedAt.isValid()
        ? m_snapshot.savedAt.toString(QStringLiteral("yyyy-MM-dd"))
        : QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd"));

    int completedUnits = 0;
    const int totalUnits = static_cast<int>(m_snapshot.models.size()) * 3;
    int firstPending = -1;
    for (int i = 0; i < static_cast<int>(m_snapshot.models.size()); ++i) {
        const SessionModelSnapshot& model = m_snapshot.models[static_cast<size_t>(i)];
        const bool hasPackage = !model.packageDir.trimmed().isEmpty();
        const bool hasUserMain = !model.userMainBody.trimmed().isEmpty();
        const bool compiled = IsCompiled(model);
        completedUnits += hasPackage ? 1 : 0;
        completedUnits += hasUserMain ? 1 : 0;
        completedUnits += compiled ? 1 : 0;
        if (compiled)
            ++m_compiledCount;
        else if (firstPending < 0)
            firstPending = i;

        QVariantMap row;
        row.insert(QStringLiteral("name"), DisplayName(model, i));
        row.insert(QStringLiteral("packageReady"), hasPackage);
        row.insert(QStringLiteral("packageText"), hasPackage ? QString::fromUtf8("已就绪")
                                                               : QString::fromUtf8("未选择"));
        row.insert(QStringLiteral("userMainReady"), hasUserMain);
        row.insert(QStringLiteral("userMainText"), hasUserMain ? QString::fromUtf8("已配置")
                                                                 : QString::fromUtf8("未配置"));
        row.insert(QStringLiteral("compiled"), compiled);
        row.insert(QStringLiteral("compileText"), compiled ? QString::fromUtf8("已完成")
                                                             : QString::fromUtf8("待编译"));
        row.insert(QStringLiteral("instanceCount"), qBound(1, model.instanceCount, 64));
        row.insert(QStringLiteral("index"), i);
        m_models.append(row);
    }

    m_readiness = totalUnits > 0
        ? qRound(100.0 * completedUnits / totalUnits)
        : 0;

    if (m_snapshot.models.empty()) {
        m_nextActionTitle = QString::fromUtf8("添加第一个型号");
        m_nextActionDetail = QString::fromUtf8("添加型号并选择模型包后，即可开始配置和编译。");
    } else if (firstPending >= 0) {
        const QString name = DisplayName(m_snapshot.models[static_cast<size_t>(firstPending)],
                                         firstPending);
        m_nextActionTitle = QString::fromUtf8("编译 %1 后即可开始一键预检").arg(name);
        m_nextActionDetail = QString::fromUtf8("当前共有 %1 个型号，仍有 %2 个型号需要完成配置或编译。")
            .arg(m_snapshot.models.size()).arg(m_snapshot.models.size() - m_compiledCount);
    } else {
        m_nextActionTitle = QString::fromUtf8("所有型号均已就绪");
        m_nextActionDetail = QString::fromUtf8("现在可以执行一键预检并生成完整检查报告。");
    }

    if (m_selectedModelIndex >= static_cast<int>(m_snapshot.models.size()))
        m_selectedModelIndex = m_snapshot.models.empty() ? -1 : 0;
    if (m_selectedModelIndex < 0 && !m_snapshot.models.empty())
        m_selectedModelIndex = 0;
    emit dashboardChanged();
    emit modelDetailsChanged();
    emit multiObjectChanged();
}

SessionModelSnapshot* QmlAppController::selectedSnapshotModel() {
    if (m_selectedModelIndex < 0
        || m_selectedModelIndex >= static_cast<int>(m_snapshot.models.size()))
        return nullptr;
    return &m_snapshot.models[static_cast<size_t>(m_selectedModelIndex)];
}

const SessionModelSnapshot* QmlAppController::selectedSnapshotModel() const {
    if (m_selectedModelIndex < 0
        || m_selectedModelIndex >= static_cast<int>(m_snapshot.models.size()))
        return nullptr;
    return &m_snapshot.models[static_cast<size_t>(m_selectedModelIndex)];
}

QString QmlAppController::selectedModelName() const {
    const auto* model = selectedSnapshotModel();
    return model ? DisplayName(*model, m_selectedModelIndex) : QString();
}

QString QmlAppController::selectedPackageDir() const {
    const auto* model = selectedSnapshotModel();
    return model ? model->packageDir : QString();
}

QString QmlAppController::selectedUserMain() const {
    const auto* model = selectedSnapshotModel();
    return model ? model->userMainBody : QString();
}

QVariantList QmlAppController::selectedRandomVars() const {
    QVariantList result;
    const auto* model = selectedSnapshotModel();
    if (!model) return result;
    for (const auto& variable : model->randomVars) {
        QVariantMap row;
        row.insert(QStringLiteral("enabled"), variable.enabled);
        row.insert(QStringLiteral("name"), QString::fromStdString(variable.name));
        row.insert(QStringLiteral("type"), variable.type == RandomVarType::Int
                                             ? QStringLiteral("int")
                                             : QStringLiteral("double"));
        row.insert(QStringLiteral("minimum"), variable.minValue);
        row.insert(QStringLiteral("maximum"), variable.maxValue);
        result.append(row);
    }
    return result;
}

QStringList QmlAppController::selectedHeaderSymbols() const {
    const auto* model = selectedSnapshotModel();
    if (!model) return QStringList();
    if (model->headerPaths == m_cachedHeaderSymbolsPaths && !m_cachedHeaderSymbols.isEmpty()) {
        return m_cachedHeaderSymbols;
    }

    QStringList result;
    static const QRegularExpression pattern(QStringLiteral(
        "\\b(?:struct|class|enum|union)\\s+([A-Za-z_][A-Za-z0-9_]*)"
        "|\\btypedef\\b[^;{}]*?\\b([A-Za-z_][A-Za-z0-9_]*)\\s*;"
        "|\\b([A-Za-z_][A-Za-z0-9_]*)\\s*\\("));
    static const QSet<QString> reserved = {
        QStringLiteral("if"), QStringLiteral("for"), QStringLiteral("while"),
        QStringLiteral("switch"), QStringLiteral("return"), QStringLiteral("sizeof"),
        QStringLiteral("defined"), QStringLiteral("extern"), QStringLiteral("static") };

    QSet<QString> seen;
    for (const QString& path : model->headerPaths) {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) continue;
        const QByteArray raw = file.readAll();
        const QString content = qDecodeLog(std::string(raw.constData(), static_cast<size_t>(raw.size())));
        auto matches = pattern.globalMatch(content);
        while (matches.hasNext()) {
            const QRegularExpressionMatch match = matches.next();
            for (int group = 1; group <= 3; ++group) {
                const QString name = match.captured(group);
                if (name.isEmpty() || reserved.contains(name) || seen.contains(name)) continue;
                seen.insert(name);
                result.append(name);
            }
        }
    }
    result.sort(Qt::CaseInsensitive);
    m_cachedHeaderSymbolsPaths = model->headerPaths;
    m_cachedHeaderSymbols = result;
    return result;
}

const ModelPackageFiles& QmlAppController::scanPackageCached(const QString& packageDir) const {
    const QString normalized = QDir::toNativeSeparators(packageDir.trimmed());
    if (!m_hasCachedScan || m_cachedScanDir.compare(normalized, Qt::CaseInsensitive) != 0) {
        m_cachedScanDir = normalized;
        m_cachedScanFiles = PackageScanner::ScanPackageDirectory(normalized.toUtf8().toStdString());
        m_hasCachedScan = true;
    }
    return m_cachedScanFiles;
}

void QmlAppController::invalidatePackageScanCache() const {
    m_hasCachedScan = false;
    m_cachedScanDir.clear();
    m_cachedScanFiles = ModelPackageFiles();
}

QVariantList QmlAppController::selectedPackageContents() const {
    QVariantList result;
    const auto* model = selectedSnapshotModel();
    if (!model || model->packageDir.trimmed().isEmpty()) return result;
    const ModelPackageFiles& scanned = scanPackageCached(model->packageDir);
    auto appendFiles = [&result, &model](const std::vector<std::string>& files,
                                         const QString& kind,
                                         const QString& root,
                                         const std::vector<std::string>* debugFiles) {
        for (const std::string& file : files) {
            const QString path = QDir::toNativeSeparators(QString::fromUtf8(file.c_str()));
            QVariantMap row;
            row.insert(QStringLiteral("kind"), kind);
            row.insert(QStringLiteral("path"), path);
            row.insert(QStringLiteral("name"), QDir(root).relativeFilePath(path));
            row.insert(QStringLiteral("selected"),
                       kind == QString::fromUtf8("头文件") && model->headerPaths.contains(path));
            const bool debug = debugFiles
                && std::find(debugFiles->begin(), debugFiles->end(), file) != debugFiles->end();
            row.insert(QStringLiteral("configuration"),
                       kind == QString::fromUtf8("头文件") ? QString() :
                       (debug ? QStringLiteral("Debug") : QStringLiteral("Release")));
            result.append(row);
        }
    };
    appendFiles(scanned.allHeaderFiles, QString::fromUtf8("头文件"),
                QString::fromUtf8(scanned.includeDir.c_str()), nullptr);
    appendFiles(scanned.allLibFiles, QStringLiteral("LIB"),
                QString::fromUtf8(scanned.libDir.c_str()), &scanned.debugLibFiles);
    appendFiles(scanned.allDllFiles, QStringLiteral("DLL"),
                QString::fromUtf8(scanned.modelsDir.c_str()), &scanned.debugDllFiles);
    return result;
}

bool QmlAppController::selectedPackageLayoutValid() const {
    const auto* model = selectedSnapshotModel();
    if (!model || model->packageDir.trimmed().isEmpty()) return false;
    return scanPackageCached(model->packageDir).layoutValid();
}

QString QmlAppController::selectedPackageSummary() const {
    const auto* model = selectedSnapshotModel();
    if (!model || model->packageDir.trimmed().isEmpty())
        return QString::fromUtf8("尚未选择模型包");
    const ModelPackageFiles& scanned = scanPackageCached(model->packageDir);
    return QString::fromUtf8("头文件 %1（已选 %2） · LIB %3 · DLL %4 · Release %5/%6 · Debug %7/%8")
        .arg(scanned.allHeaderFiles.size()).arg(model->headerPaths.size())
        .arg(scanned.allLibFiles.size()).arg(scanned.allDllFiles.size())
        .arg(scanned.releaseDllFiles.size()).arg(scanned.releaseLibFiles.size())
        .arg(scanned.debugDllFiles.size()).arg(scanned.debugLibFiles.size());
}

int QmlAppController::selectedMultiObjectCount() const {
    const auto* model = selectedSnapshotModel();
    return model ? qBound(2, model->multiObjectCount, 64) : 3;
}

int QmlAppController::selectedMultiObjectSteps() const {
    const auto* model = selectedSnapshotModel();
    return model ? qBound(1, model->multiObjectSteps, 100000) : 100;
}

double QmlAppController::selectedMultiObjectDt() const {
    const auto* model = selectedSnapshotModel();
    return model && model->multiObjectDt > 0.0 ? model->multiObjectDt : 0.02;
}

double QmlAppController::selectedMultiObjectTolerance() const {
    const auto* model = selectedSnapshotModel();
    if (!model) return kDefaultMultiObjectTolerance;
    // 未设置（0）时给默认值，界面上不会出现空的/无意义的 0 容差。
    return model->multiObjectTolerance > 0.0
        ? qBound(0.0, model->multiObjectTolerance, 1.0)
        : kDefaultMultiObjectTolerance;
}

int QmlAppController::selectedMultiObjectSchedule() const {
    const auto* model = selectedSnapshotModel();
    return model ? qBound(0, model->multiObjectSchedule, 2) : 0;
}

bool QmlAppController::selectedMultiObjectCompiled() const {
    const auto* model = selectedSnapshotModel();
    return model && !model->lastUserHarnessDll.isEmpty()
        && QFileInfo::exists(model->lastUserHarnessDll);
}

QVariantList QmlAppController::fleetMultiObjectModels() const {
    QVariantList result;
    for (int i = 0; i < static_cast<int>(m_snapshot.models.size()); ++i) {
        const SessionModelSnapshot& model = m_snapshot.models[static_cast<size_t>(i)];
        const bool ready = !model.lastUserHarnessDll.isEmpty()
            && QFileInfo::exists(model.lastUserHarnessDll);
        QVariantMap row;
        row.insert(QStringLiteral("index"), i);
        row.insert(QStringLiteral("name"), DisplayName(model, i));
        row.insert(QStringLiteral("ready"), ready);
        row.insert(QStringLiteral("selected"), ready && m_fleetMultiObjectSelection.contains(i));
        row.insert(QStringLiteral("objectCount"),
                   m_fleetMultiObjectCounts.value(i, qBound(1, model.multiObjectCount, 32)));
        result.append(row);
    }
    return result;
}

bool QmlAppController::saveSnapshot() {
    m_snapshot.savedAt = QDateTime::currentDateTime();
    m_snapshot.currentModelIndex = m_selectedModelIndex;
    QString error;
    const bool saved = SessionStore::Save(m_snapshot, &error);
    m_hasSnapshot = saved;
    if (!saved)
        m_configurationMessage = QString::fromUtf8("保存失败：%1").arg(error);
    return saved;
}

void QmlAppController::saveRuntimeSettings(int perfSteps, double perfHz,
                                           int perfMemCapMB, int threadCount) {
    m_snapshot.perfSteps = qBound(1, perfSteps, 1000000);
    m_snapshot.perfHz = perfHz > 0.0 ? qMin(perfHz, 10000.0) : 50.0;
    m_snapshot.perfMemCapMB = qBound(0, perfMemCapMB, 65536);
    m_snapshot.threadCount = qBound(1, threadCount, 64);
    m_configurationMessage = saveSnapshot()
        ? QString::fromUtf8("运行参数已保存，将在下一次预检中生效。")
        : m_configurationMessage;
    emit settingsChanged();
    emit modelDetailsChanged();
}

void QmlAppController::resetRuntimeSettings() {
    m_snapshot.perfSteps = 10000;
    m_snapshot.perfHz = 50.0;
    m_snapshot.perfMemCapMB = 256;
    m_snapshot.threadCount = 4;
    m_configurationMessage = saveSnapshot()
        ? QString::fromUtf8("运行参数已恢复为推荐值。")
        : m_configurationMessage;
    emit settingsChanged();
    emit modelDetailsChanged();
}

void QmlAppController::attachCppHighlighter(QObject* quickTextDocument) {
    QQuickTextDocument* quickDocument =
        qobject_cast<QQuickTextDocument*>(quickTextDocument);
    if (!quickDocument || !quickDocument->textDocument()) return;
    QTextDocument* document = quickDocument->textDocument();
    if (document->property("modelPrecheckCppHighlighter").toBool()) return;
    new CppSyntaxHighlighter(document);
    document->setProperty("modelPrecheckCppHighlighter", true);
}

bool QmlAppController::prepareSpecialtyHarness() {
    if (m_specialtyBusy)
        return false;
    const SessionModelSnapshot* model = selectedSnapshotModel();
    if (!model) {
        m_specialtyMessage = QString::fromUtf8("请先选择一个型号。");
        emit specialtyChanged();
        return false;
    }
    if (model->lastUserHarnessDll.trimmed().isEmpty()
        || !QFileInfo::exists(model->lastUserHarnessDll)) {
        m_specialtyMessage = QString::fromUtf8("当前型号尚未编译，请先完成 UserMain 编译。");
        emit specialtyChanged();
        return false;
    }

    std::unique_ptr<UserCodeHarness> harness(new UserCodeHarness());
    std::string error;
    if (!harness->LoadCompiledDll(model->lastUserHarnessDll.toUtf8().toStdString(), error)) {
        m_specialtyMessage = QString::fromUtf8("无法载入已编译代码：%1")
            .arg(QString::fromUtf8(error.c_str()));
        emit specialtyChanged();
        return false;
    }
    harness->SetEnabledRandomVars(model->randomVars);
    harness->SetStepParams(model->multiObjectSteps, model->multiObjectDt);
    m_specialtyHarness = std::move(harness);
    return true;
}

void QmlAppController::finishSpecialtyThread(QThread* thread) {
    if (!thread) return;
    thread->quit();
}

void QmlAppController::runSelectedPerformanceTest() {
    if (!prepareSpecialtyHarness()) return;

    m_specialtyPerformance.clear();
    m_specialtyBusy = true;
    m_specialtyMessage = QString::fromUtf8("正在对“%1”执行 %2 次性能压测…")
        .arg(selectedModelName()).arg(perfSteps());
    emit specialtyChanged();

    QThread* thread = new QThread(this);
    m_specialtyThread = thread;
    m_specialtyCancelFlag = std::make_shared<std::atomic<bool>>(false);
    PerfProfilerWorker* worker = new PerfProfilerWorker(
        m_specialtyHarness.get(), perfSteps(), perfHz(),
        static_cast<uint32_t>(m_selectedModelIndex + 1), perfMemCapMB(),
        m_specialtyCancelFlag);
    worker->moveToThread(thread);
    connect(thread, &QThread::started, worker, &PerfProfilerWorker::process);
    connect(worker, &PerfProfilerWorker::logMessage, this, [this](const QString& text) {
        appendLog(text);
        emit logsChanged();
    });
    connect(worker, &PerfProfilerWorker::progressUpdated, this,
            [this](int current, int total, double, double memoryMB) {
        if (current == total || current % qMax(1, total / 20) == 0) {
            m_specialtyMessage = QString::fromUtf8("性能压测 %1/%2 · 工作集 %3 MB")
                .arg(current).arg(total).arg(memoryMB, 0, 'f', 1);
            emit specialtyChanged();
        }
    });
    connect(worker, &PerfProfilerWorker::finished, this,
            [this, thread](const PerfProfileReport& report) {
        QVariantList samples;
        for (const PerfSample& sample : report.samples) {
            QVariantMap point;
            point.insert(QStringLiteral("step"), sample.stepIndex);
            point.insert(QStringLiteral("timeMs"), sample.timeMs);
            point.insert(QStringLiteral("memoryMB"), sample.memoryMB);
            samples.append(point);
        }
        QVariantMap result;
        result.insert(QStringLiteral("modelName"), selectedModelName());
        result.insert(QStringLiteral("perfVerdict"), QString::fromStdString(report.realtimeVerdict));
        result.insert(QStringLiteral("perfAverageMs"), report.avgTimeMs);
        result.insert(QStringLiteral("perfMaximumMs"), report.maxTimeMs);
        result.insert(QStringLiteral("perfJitterMs"), report.jitterMs);
        result.insert(QStringLiteral("memoryDeltaMB"), report.memoryDeltaMB);
        result.insert(QStringLiteral("memoryLeakRate"), report.memoryLeakRateMBPer10k);
        result.insert(QStringLiteral("abortedDueToMemory"), report.abortedDueToMemory);
        result.insert(QStringLiteral("initialMemoryMB"), report.initialMemoryMB);
        result.insert(QStringLiteral("finalMemoryMB"), report.finalMemoryMB);
        result.insert(QStringLiteral("completedSteps"), report.completedSteps);
        result.insert(QStringLiteral("totalSteps"), report.totalSteps);
        result.insert(QStringLiteral("perfSamples"), samples);
        result.insert(QStringLiteral("trajectory"), m_specialtyTrajectory);
        result.insert(QStringLiteral("trajectoryMessages"), QVariantList());
        result.insert(QStringLiteral("configuration"), QString::fromUtf8("专项性能压测"));
        result.insert(QStringLiteral("name"), selectedModelName());
        m_specialtyPerformance = result;
        m_specialtyMessage = QString::fromUtf8("性能压测完成：%1，平均 %2 ms，最大 %3 ms%4。")
            .arg(QString::fromStdString(report.realtimeVerdict))
            .arg(report.avgTimeMs, 0, 'f', 4)
            .arg(report.maxTimeMs, 0, 'f', 4)
            .arg(report.abortedDueToMemory ? QString::fromUtf8("（内存增长超限已中止）") : QString());
        emit specialtyChanged();
        finishSpecialtyThread(thread);
    });
    connect(thread, &QThread::finished, worker, &QObject::deleteLater);
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_specialtyThread == thread) {
            m_specialtyThread = nullptr;
            m_specialtyCancelFlag.reset();
            m_specialtyHarness.reset();
            m_specialtyFleetHarnesses.clear();
            m_specialtyBusy = false;
            emit specialtyChanged();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::runSelectedTrajectoryTest() {
    if (m_specialtyBusy || m_specialtyThread) return;
    const SessionModelSnapshot* selected = selectedSnapshotModel();
    if (!selected) {
        m_specialtyMessage = QString::fromUtf8("请先选择一个型号。");
        emit specialtyChanged();
        return;
    }
    if (selected->lastUserHarnessDll.trimmed().isEmpty()
        || !QFileInfo::exists(selected->lastUserHarnessDll)) {
        m_specialtyMessage = QString::fromUtf8("当前型号尚未编译，请先完成 UserMain 编译。");
        emit specialtyChanged();
        return;
    }

    const SessionModelSnapshot model = *selected;
    const QString modelName = selectedModelName();
    m_specialtyBusy = true;
    m_specialtyTrajectory.clear();
    m_specialtyTrajectoryReport.clear();
    m_specialtyMessage = QString::fromUtf8("正在试跑“%1”并采集轨迹…").arg(modelName);
    emit specialtyChanged();

    const QPointer<QmlAppController> self(this);
    QThread* thread = QThread::create([self, model, modelName]() {
        UserCodeHarness harness;
        std::string loadError;
        bool loaded = harness.LoadCompiledDll(model.lastUserHarnessDll.toUtf8().toStdString(), loadError);
        bool captureSupported = false;
        bool ok = false;
        bool seh = false;
        int returnCode = 0;
        std::string runError;
        std::vector<TrajectorySample> samples;

        if (loaded) {
            harness.SetEnabledRandomVars(model.randomVars);
            harness.SetStepParams(model.multiObjectSteps, model.multiObjectDt);
            captureSupported = harness.SetTrajectoryCapture(true);
            if (captureSupported) {
                struct CaptureGuard {
                    UserCodeHarness* h;
                    ~CaptureGuard() { h->SetTrajectoryCapture(false); }
                } guard{ &harness };
                const RandomValueBlob values = harness.Sample(42u);
                ok = harness.RunOnce(values, &returnCode, &seh, runError);
                if (ok && !seh) {
                    harness.FetchTrajectory(samples);
                }
            }
        }

        const double stepDt = (std::isfinite(model.multiObjectDt) && model.multiObjectDt > 0.0)
            ? model.multiObjectDt : 0.02;
        std::vector<WeaponModelOutput> history;
        history.reserve(samples.size());
        QVariantList points;
        for (size_t i = 0; i < samples.size(); ++i) {
            WeaponModelOutput out{};
            out.sim_time = static_cast<double>(i) * stepDt;
            out.lat = samples[i].lat;
            out.lon = samples[i].lon;
            history.push_back(out);

            QVariantMap pt;
            pt.insert(QStringLiteral("step"), static_cast<int>(i + 1));
            pt.insert(QStringLiteral("x"), samples[i].lon);
            pt.insert(QStringLiteral("y"), samples[i].lat);
            pt.insert(QStringLiteral("lon"), samples[i].lon);
            pt.insert(QStringLiteral("lat"), samples[i].lat);
            points.append(pt);
        }

        QVariantMap reportMap;
        QString statusMsg;
        if (!loaded) {
            statusMsg = QString::fromUtf8("无法载入已编译代码：%1").arg(QString::fromUtf8(loadError.c_str()));
        } else if (!captureSupported) {
            statusMsg = QString::fromUtf8("当前编译产物不支持轨迹采集，请重新编译 UserMain。");
        } else if (!ok || seh) {
            statusMsg = QString::fromUtf8("轨迹试跑失败：%1")
                .arg(runError.empty() ? QString::fromUtf8("运行异常或 SEH")
                                      : QString::fromUtf8(runError.c_str()));
        } else if (samples.empty()) {
            statusMsg = QString::fromUtf8("未采集到轨迹点，请确认 UserMain 调用了 RecordTrajectoryPoint(out_lat, out_lon)。");
        } else {
            const TrajectoryVerificationReport verify = FunctionalVerifier::VerifyTrajectory(history);
            QVariantList messages;
            for (const std::string& w : verify.warnings) messages.append(QString::fromUtf8(w.c_str()));
            for (const std::string& e : verify.errors) messages.append(QString::fromUtf8(e.c_str()));

            reportMap.insert(QStringLiteral("name"), modelName);
            reportMap.insert(QStringLiteral("configuration"), QString::fromUtf8("专项轨迹试跑"));
            reportMap.insert(QStringLiteral("perfVerdict"), QString());
            reportMap.insert(QStringLiteral("perfSamples"), QVariantList());
            reportMap.insert(QStringLiteral("trajectory"), points);
            reportMap.insert(QStringLiteral("trajectoryPass"), verify.overallPass && returnCode == 0);
            reportMap.insert(QStringLiteral("trajectoryPoints"), verify.totalDataPoints);
            reportMap.insert(QStringLiteral("trajectoryNanCount"), verify.nanOrInfCount);
            reportMap.insert(QStringLiteral("trajectoryJumpCount"), verify.positionJumpCount);
            reportMap.insert(QStringLiteral("trajectoryOutOfBoundsCount"), verify.outOfBoundsCount);
            reportMap.insert(QStringLiteral("trajectoryNonMonotonicTimeCount"), verify.nonMonotonicTimeCount);
            reportMap.insert(QStringLiteral("trajectoryUnit"),
                             verify.isDegreeUnit ? QString::fromUtf8("经纬度（度）") : QString::fromUtf8("疑似弧度"));
            reportMap.insert(QStringLiteral("trajectoryUnitLog"), QString::fromUtf8(verify.unitCheckLog.c_str()));
            reportMap.insert(QStringLiteral("trajectoryMessages"), messages);

            statusMsg = QString::fromUtf8("轨迹采集完成，共 %1 个点，返回码 %2，校验 %3。")
                .arg(verify.totalDataPoints).arg(returnCode)
                .arg((verify.overallPass && returnCode == 0) ? QStringLiteral("PASS") : QStringLiteral("FAIL"));
        }

        if (!self) return;
        QMetaObject::invokeMethod(self.data(), [self, points, reportMap, statusMsg]() {
            if (!self) return;
            self->m_specialtyTrajectory = points;
            self->m_specialtyTrajectoryReport = reportMap;
            self->m_specialtyMessage = statusMsg;
            if (!self->m_specialtyPerformance.isEmpty()) {
                self->m_specialtyPerformance.insert(QStringLiteral("trajectory"), points);
            }
            emit self->specialtyChanged();
        }, Qt::QueuedConnection);
    });
    m_specialtyThread = thread;
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_specialtyThread == thread) {
            m_specialtyThread = nullptr;
            m_specialtyBusy = false;
            emit specialtyChanged();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::runSelectedTimeScaleTest(const QString& multipliersCsv) {
    if (m_specialtyBusy || m_specialtyThread) return;
    const SessionModelSnapshot* selected = selectedSnapshotModel();
    if (!selected) {
        m_specialtyMessage = QString::fromUtf8("请先选择一个型号。");
        emit specialtyChanged();
        return;
    }
    if (selected->lastUserHarnessDll.trimmed().isEmpty()
        || !QFileInfo::exists(selected->lastUserHarnessDll)) {
        m_specialtyMessage = QString::fromUtf8("当前型号尚未编译，请先完成 UserMain 编译。");
        emit specialtyChanged();
        return;
    }

    const SessionModelSnapshot model = *selected;
    const QString modelName = selectedModelName();
    const std::vector<double> multipliers =
        TimeScaleTester::ParseMultipliers(multipliersCsv.toUtf8().toStdString());
    m_specialtyBusy = true;
    m_specialtyTimeScale.clear();
    m_specialtyCancelFlag = std::make_shared<std::atomic<bool>>(false);
    auto cancelFlag = m_specialtyCancelFlag;
    m_specialtyMessage = QString::fromUtf8("正在对“%1”执行 %2 档倍速调度稳定性测试…")
        .arg(modelName).arg(multipliers.size());
    emit specialtyChanged();

    const QPointer<QmlAppController> self(this);
    QThread* thread = QThread::create([self, model, modelName, multipliers, cancelFlag]() {
        UserCodeHarness harness;
        std::string loadError;
        QVariantMap reportMap;
        QString statusMsg;
        if (!harness.LoadCompiledDll(model.lastUserHarnessDll.toUtf8().toStdString(), loadError)) {
            statusMsg = QString::fromUtf8("无法载入已编译代码：%1")
                .arg(QString::fromUtf8(loadError.c_str()));
        } else {
            harness.SetEnabledRandomVars(model.randomVars);
            const double baseDt = (std::isfinite(model.multiObjectDt) && model.multiObjectDt > 0.0)
                ? model.multiObjectDt : 0.02;
            const int steps = qBound(1, model.multiObjectSteps, 100000);
            const TimeScaleTestReport report =
                TimeScaleTester::Run(harness, baseDt, steps, multipliers, 42u, cancelFlag);

            QVariantList items;
            for (const auto& item : report.items) {
                QVariantMap row;
                row.insert(QStringLiteral("multiplier"), item.multiplier);
                row.insert(QStringLiteral("effectiveDt"), item.effectiveDt);
                row.insert(QStringLiteral("returnCode"), item.returnCode);
                row.insert(QStringLiteral("sehOccurred"), item.sehOccurred);
                row.insert(QStringLiteral("elapsedMs"), item.elapsedMs);
                row.insert(QStringLiteral("pointCount"), item.pointCount);
                row.insert(QStringLiteral("nanOrInfCount"), item.nanOrInfCount);
                row.insert(QStringLiteral("outOfBoundsCount"), item.outOfBoundsCount);
                row.insert(QStringLiteral("positionJumpCount"), item.positionJumpCount);
                row.insert(QStringLiteral("passed"), item.passed);
                row.insert(QStringLiteral("verdict"), QString::fromStdString(item.verdict));
                row.insert(QStringLiteral("detail"), QString::fromUtf8(item.detail.c_str()));
                items.append(row);
            }
            reportMap.insert(QStringLiteral("modelName"), modelName);
            reportMap.insert(QStringLiteral("verdict"), QString::fromStdString(report.verdict));
            reportMap.insert(QStringLiteral("summary"), QString::fromUtf8(report.summary.c_str()));
            reportMap.insert(QStringLiteral("baseDt"), report.baseDt);
            reportMap.insert(QStringLiteral("stepCount"), report.stepCount);
            reportMap.insert(QStringLiteral("passedCount"), report.passedCount);
            reportMap.insert(QStringLiteral("warnCount"), report.warnCount);
            reportMap.insert(QStringLiteral("failedCount"), report.failedCount);
            reportMap.insert(QStringLiteral("items"), items);
            statusMsg = QString::fromUtf8("倍速测试完成：%1 — %2")
                .arg(QString::fromStdString(report.verdict),
                     QString::fromUtf8(report.summary.c_str()));
        }

        if (!self) return;
        QMetaObject::invokeMethod(self.data(), [self, reportMap, statusMsg]() {
            if (!self) return;
            self->m_specialtyTimeScale = reportMap;
            self->m_specialtyMessage = statusMsg;
            if (!statusMsg.isEmpty()) {
                self->appendLog(statusMsg);
                emit self->logsChanged();
            }
            emit self->specialtyChanged();
        }, Qt::QueuedConnection);
    });
    m_specialtyThread = thread;
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_specialtyThread == thread) {
            m_specialtyThread = nullptr;
            m_specialtyCancelFlag.reset();
            m_specialtyBusy = false;
            emit specialtyChanged();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::runSelectedStaticChecks() {
    if (m_specialtyBusy) return;
    const SessionModelSnapshot* selected = selectedSnapshotModel();
    if (!selected || selected->packageDir.trimmed().isEmpty()) {
        m_specialtyMessage = QString::fromUtf8("请先选择型号并设置模型包路径。");
        emit specialtyChanged();
        return;
    }

    const SessionModelSnapshot model = *selected;
    const QString modelName = selectedModelName();
    m_specialtyStaticReport.clear();
    m_specialtyBusy = true;
    m_specialtyMessage = QString::fromUtf8("正在检查“%1”的头文件、LIB、DLL 与加载能力…")
        .arg(modelName);
    emit specialtyChanged();

    const QPointer<QmlAppController> self(this);
    QThread* thread = QThread::create([self, model, modelName]() {
        const ModelPackageFiles package = PackageScanner::ScanPackageDirectory(
            model.packageDir.toUtf8().toStdString());
        QVariantList headers;
        QVariantList libraries;
        QVariantList dlls;
        bool overallPass = package.layoutValid();
        int passedHeaders = 0;
        int passedLibraries = 0;
        int passedDlls = 0;
        InterfaceMapping loadMapping = InterfaceMapping::DefaultSingleton();
        bool mappingSelected = false;

        std::vector<std::string> headerPaths;
        for (const QString& path : model.headerPaths)
            headerPaths.push_back(path.toUtf8().toStdString());
        if (headerPaths.empty()) headerPaths = package.allHeaderFiles;
        for (const std::string& path : headerPaths) {
            const HeaderAnalysisReport report = HeaderAnalyzer::AnalyzeHeader(path);
            QVariantMap row;
            row.insert(QStringLiteral("name"), QFileInfo(QString::fromUtf8(path.c_str())).fileName());
            row.insert(QStringLiteral("path"), QString::fromUtf8(path.c_str()));
            row.insert(QStringLiteral("pass"), report.overallPass);
            row.insert(QStringLiteral("encoding"), QString::fromStdString(report.encoding));
            row.insert(QStringLiteral("externC"), report.hasExternC);
            row.insert(QStringLiteral("declspec"), report.hasDeclspec);
            row.insert(QStringLiteral("pack"), report.hasPackDirective);
            row.insert(QStringLiteral("apiStyle"), QString::fromStdString(report.apiStyleDescription));
            QVariantList functions;
            for (const HeaderFunctionDecl& decl : report.functionDecls)
                functions.append(QString::fromStdString(decl.fullDeclaration));
            row.insert(QStringLiteral("functions"), functions);
            headers.append(row);
            if (report.overallPass) ++passedHeaders;
            else overallPass = false;
            if (!mappingSelected && !report.suggestedMapping.entries.empty()) {
                loadMapping = report.suggestedMapping;
                mappingSelected = true;
            }
        }

        const HeaderConflictReport conflicts = HeaderAnalyzer::AnalyzeHeaderSet(headerPaths);
        if (!conflicts.overallPass) overallPass = false;

        for (const std::string& path : package.allLibFiles) {
            const LibAnalysisReport report = LibAnalyzer::AnalyzeLib(path);
            QVariantMap row;
            row.insert(QStringLiteral("name"), QFileInfo(QString::fromUtf8(path.c_str())).fileName());
            row.insert(QStringLiteral("path"), QString::fromUtf8(path.c_str()));
            row.insert(QStringLiteral("pass"), report.overallPass);
            row.insert(QStringLiteral("architecture"), QString::fromStdString(report.architecture));
            row.insert(QStringLiteral("type"), QString::fromStdString(report.libType));
            QVariantList symbols;
            for (const std::string& symbol : report.foundSymbols)
                symbols.append(QString::fromStdString(symbol));
            row.insert(QStringLiteral("symbols"), symbols);
            QVariantList missing;
            for (const std::string& symbol : report.missingSymbols)
                missing.append(QString::fromStdString(symbol));
            row.insert(QStringLiteral("missing"), missing);
            libraries.append(row);
            if (report.overallPass) ++passedLibraries;
            else overallPass = false;
        }

        const std::vector<std::string> searchPaths = {
            model.packageDir.toUtf8().toStdString(), package.modelsDir, package.libDir
        };
        for (const std::string& path : package.allDllFiles) {
            const bool isDebug = std::find(package.debugDllFiles.begin(),
                                           package.debugDllFiles.end(), path)
                != package.debugDllFiles.end();
            const PeAnalysisReport pe = PeAnalyzer::AnalyzeDll(path, searchPaths, {});
            QVariantMap row;
            row.insert(QStringLiteral("name"), QFileInfo(QString::fromUtf8(path.c_str())).fileName());
            row.insert(QStringLiteral("path"), QString::fromUtf8(path.c_str()));
            row.insert(QStringLiteral("configuration"), isDebug ? QStringLiteral("Debug") : QStringLiteral("Release"));
            row.insert(QStringLiteral("architecture"), QString::fromStdString(pe.architecture));
            row.insert(QStringLiteral("crt"), QString::fromStdString(pe.crtLinkage));
            row.insert(QStringLiteral("pePass"), pe.overallPass);
            row.insert(QStringLiteral("missingDependencies"), pe.missingDependencyCount);
            row.insert(QStringLiteral("missingExports"), pe.missingExportCount);
            QVariantList imports;
            for (const ImportedDllInfo& item : pe.importedDlls) {
                QVariantMap value;
                value.insert(QStringLiteral("name"), QString::fromStdString(item.name));
                value.insert(QStringLiteral("found"), item.found);
                value.insert(QStringLiteral("resolvedPath"), QString::fromStdString(item.resolvedPath));
                imports.append(value);
            }
            row.insert(QStringLiteral("imports"), imports);
            QVariantList exports;
            for (const ExportedSymbolInfo& item : pe.exportedSymbols) {
                QVariantMap value;
                value.insert(QStringLiteral("name"), QString::fromStdString(item.name));
                value.insert(QStringLiteral("ordinal"), static_cast<int>(item.ordinal));
                value.insert(QStringLiteral("required"), item.isRequiredInterface);
                exports.append(value);
            }
            row.insert(QStringLiteral("exports"), exports);

            bool loadPass = true;
            QString loadState;
            QString loadError;
            int boundSymbols = 0;
            int missingSymbols = 0;
            if (isDebug || pe.isDebugCrt) {
                loadState = QString::fromUtf8("跳过：Release 工具不加载 Debug CRT (/MDd) DLL");
            } else if (!pe.isArchMatch) {
                loadPass = false;
                loadState = QString::fromUtf8("架构不匹配，未加载");
            } else {
                DllLoader loader;
                const LoadResult load = loader.Load(path, loadMapping);
                loadPass = load.isLoaded;
                loadState = load.isLoaded ? QString::fromUtf8("加载成功") : QString::fromUtf8("加载失败");
                loadError = QString::fromStdString(load.errorLog);
                boundSymbols = load.boundSymbolCount;
                missingSymbols = load.missingSymbolCount;
                loader.Unload();
            }
            row.insert(QStringLiteral("loadPass"), loadPass);
            row.insert(QStringLiteral("loadState"), loadState);
            row.insert(QStringLiteral("loadError"), loadError);
            row.insert(QStringLiteral("boundSymbols"), boundSymbols);
            row.insert(QStringLiteral("missingSymbols"), missingSymbols);
            const bool dllPass = pe.overallPass && loadPass;
            row.insert(QStringLiteral("pass"), dllPass);
            dlls.append(row);
            if (dllPass) ++passedDlls;
            else overallPass = false;
        }

        QVariantMap conflictMap;
        conflictMap.insert(QStringLiteral("pass"), conflicts.overallPass);
        conflictMap.insert(QStringLiteral("duplicateTypes"), conflicts.duplicateTypeCount);
        conflictMap.insert(QStringLiteral("odrConflicts"), conflicts.odrConflictCount);
        conflictMap.insert(QStringLiteral("namespaceRisks"), conflicts.namespacePollutionCount);

        QVariantMap result;
        result.insert(QStringLiteral("modelName"), modelName);
        result.insert(QStringLiteral("packageDir"), model.packageDir);
        result.insert(QStringLiteral("layoutValid"), package.layoutValid());
        result.insert(QStringLiteral("overallPass"), overallPass);
        result.insert(QStringLiteral("headers"), headers);
        result.insert(QStringLiteral("libraries"), libraries);
        result.insert(QStringLiteral("dlls"), dlls);
        result.insert(QStringLiteral("conflicts"), conflictMap);
        result.insert(QStringLiteral("headerPassed"), passedHeaders);
        result.insert(QStringLiteral("libraryPassed"), passedLibraries);
        result.insert(QStringLiteral("dllPassed"), passedDlls);

        if (!self) return;
        QMetaObject::invokeMethod(self.data(), [self, result]() {
            if (!self) return;
            self->m_specialtyStaticReport = result;
            self->m_specialtyMessage = QString::fromUtf8("模型包单项检查完成：头文件 %1/%2，LIB %3/%4，DLL %5/%6。")
                .arg(result.value(QStringLiteral("headerPassed")).toInt())
                .arg(result.value(QStringLiteral("headers")).toList().size())
                .arg(result.value(QStringLiteral("libraryPassed")).toInt())
                .arg(result.value(QStringLiteral("libraries")).toList().size())
                .arg(result.value(QStringLiteral("dllPassed")).toInt())
                .arg(result.value(QStringLiteral("dlls")).toList().size());
            emit self->specialtyChanged();
        }, Qt::QueuedConnection);
    });
    m_specialtyThread = thread;
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_specialtyThread == thread) {
            m_specialtyThread = nullptr;
            m_specialtyBusy = false;
            emit specialtyChanged();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::runSelectedMultiThreadTest() {
    if (!prepareSpecialtyHarness()) return;
    m_specialtyConcurrency.clear();
    m_specialtyBusy = true;
    m_specialtyMessage = QString::fromUtf8("正在对“%1”执行 %2 线程稳定性测试…")
        .arg(selectedModelName()).arg(threadCount());
    emit specialtyChanged();

    ConcurrencyTestConfig config;
    config.mode = ConcurrencyTestMode::MultiThread;
    config.count = threadCount();
    config.randomSeed = static_cast<uint32_t>(m_selectedModelIndex + 1);
    QThread* thread = new QThread(this);
    m_specialtyThread = thread;
    ConcurrencyTestWorker* worker = new ConcurrencyTestWorker(m_specialtyHarness.get(), config);
    worker->moveToThread(thread);
    connect(thread, &QThread::started, worker, &ConcurrencyTestWorker::process);
    connect(worker, &ConcurrencyTestWorker::logMessage, this, [this](const QString& text) {
        appendLog(text);
        emit logsChanged();
    });
    connect(worker, &ConcurrencyTestWorker::finished, this,
            [this, thread](const ConcurrencyTestReport& report) {
        QVariantList workers;
        for (const ConcurrencyThreadResult& item : report.threadResults) {
            QVariantMap row;
            row.insert(QStringLiteral("threadId"), item.threadId);
            row.insert(QStringLiteral("modelName"), QString::fromStdString(item.modelName));
            row.insert(QStringLiteral("instanceId"), item.instanceId);
            row.insert(QStringLiteral("returnCode"), item.userReturnCode);
            row.insert(QStringLiteral("exception"), item.exceptionOccurred);
            row.insert(QStringLiteral("userFail"), item.userReportedFail);
            row.insert(QStringLiteral("dataRace"), item.dataRaceDetected);
            row.insert(QStringLiteral("deviation"), item.deviation);
            row.insert(QStringLiteral("randomSummary"), QString::fromStdString(item.randomSummary));
            row.insert(QStringLiteral("error"), QString::fromStdString(item.errorLog));
            workers.append(row);
        }
        QVariantMap result;
        result.insert(QStringLiteral("title"), QString::fromUtf8("多线程稳定性 · %1").arg(selectedModelName()));
        result.insert(QStringLiteral("verdict"), QString::fromStdString(report.verdict));
        result.insert(QStringLiteral("summary"), QString::fromStdString(report.summary));
        result.insert(QStringLiteral("workerCount"), report.workerCount);
        result.insert(QStringLiteral("modelTypeCount"), 1);
        result.insert(QStringLiteral("successCount"), report.successCount);
        result.insert(QStringLiteral("dataRaceCount"), report.dataRaceCount);
        result.insert(QStringLiteral("exceptionCount"), report.exceptionCount);
        result.insert(QStringLiteral("userFailCount"), report.userFailCount);
        result.insert(QStringLiteral("workers"), workers);
        m_specialtyConcurrency = result;
        m_specialtyMessage = QString::fromUtf8("多线程测试完成：%1；成功 %2，异常 %3，返回失败 %4。")
            .arg(QString::fromStdString(report.verdict))
            .arg(report.successCount).arg(report.exceptionCount).arg(report.userFailCount);
        emit specialtyChanged();
        finishSpecialtyThread(thread);
    });
    connect(thread, &QThread::finished, worker, &QObject::deleteLater);
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_specialtyThread == thread) {
            m_specialtyThread = nullptr;
            m_specialtyHarness.reset();
            m_specialtyFleetHarnesses.clear();
            m_specialtyBusy = false;
            emit specialtyChanged();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::runMultiModelParallelTest(const QVariantList& modelIndexes) {
    if (m_specialtyBusy) return;
    m_specialtyFleetHarnesses.clear();
    QSet<int> selectedIndexes;
    for (const QVariant& value : modelIndexes)
        selectedIndexes.insert(value.toInt());
    ConcurrencyTestConfig config;
    config.mode = ConcurrencyTestMode::MultiModel;
    config.randomSeed = 17u;

    for (int i = 0; i < static_cast<int>(m_snapshot.models.size()); ++i) {
        if (!selectedIndexes.contains(i))
            continue;
        const SessionModelSnapshot& model = m_snapshot.models[static_cast<size_t>(i)];
        if (model.lastUserHarnessDll.trimmed().isEmpty()
            || !QFileInfo::exists(model.lastUserHarnessDll)) {
            continue;
        }
        std::unique_ptr<UserCodeHarness> harness(new UserCodeHarness());
        std::string error;
        if (!harness->LoadCompiledDll(model.lastUserHarnessDll.toUtf8().toStdString(), error)) {
            m_specialtyMessage = QString::fromUtf8("无法载入型号“%1”：%2")
                .arg(DisplayName(model, i), QString::fromUtf8(error.c_str()));
            m_specialtyFleetHarnesses.clear();
            emit specialtyChanged();
            return;
        }
        harness->SetEnabledRandomVars(model.randomVars);
        harness->SetStepParams(model.multiObjectSteps, model.multiObjectDt);
        MultiModelSpec spec;
        spec.harness = harness.get();
        spec.count = qBound(1, model.instanceCount, 64);
        spec.modelName = DisplayName(model, i).toUtf8().toStdString();
        config.models.push_back(spec);
        m_specialtyFleetHarnesses.push_back(std::move(harness));
    }
    if (config.models.size() < 2) {
        m_specialtyFleetHarnesses.clear();
        m_specialtyMessage = QString::fromUtf8("多型号并行至少需要两个已编译型号。");
        emit specialtyChanged();
        return;
    }

    m_specialtyConcurrency.clear();
    m_specialtyBusy = true;
    m_specialtyMessage = QString::fromUtf8("正在执行 %1 个型号的并行稳定性测试…")
        .arg(config.models.size());
    emit specialtyChanged();

    QThread* thread = new QThread(this);
    m_specialtyThread = thread;
    ConcurrencyTestWorker* worker = new ConcurrencyTestWorker(nullptr, config);
    worker->moveToThread(thread);
    connect(thread, &QThread::started, worker, &ConcurrencyTestWorker::process);
    connect(worker, &ConcurrencyTestWorker::logMessage, this, [this](const QString& text) {
        appendLog(text);
        emit logsChanged();
    });
    connect(worker, &ConcurrencyTestWorker::finished, this,
            [this, thread](const ConcurrencyTestReport& report) {
        QVariantList workers;
        for (const ConcurrencyThreadResult& item : report.threadResults) {
            QVariantMap row;
            row.insert(QStringLiteral("threadId"), item.threadId);
            row.insert(QStringLiteral("modelName"), QString::fromStdString(item.modelName));
            row.insert(QStringLiteral("instanceId"), item.instanceId);
            row.insert(QStringLiteral("returnCode"), item.userReturnCode);
            row.insert(QStringLiteral("exception"), item.exceptionOccurred);
            row.insert(QStringLiteral("userFail"), item.userReportedFail);
            row.insert(QStringLiteral("dataRace"), item.dataRaceDetected);
            row.insert(QStringLiteral("deviation"), item.deviation);
            row.insert(QStringLiteral("randomSummary"), QString::fromStdString(item.randomSummary));
            row.insert(QStringLiteral("error"), QString::fromStdString(item.errorLog));
            workers.append(row);
        }
        QVariantMap result;
        result.insert(QStringLiteral("title"), QString::fromUtf8("多型号并行测试"));
        result.insert(QStringLiteral("verdict"), QString::fromStdString(report.verdict));
        result.insert(QStringLiteral("summary"), QString::fromStdString(report.summary));
        result.insert(QStringLiteral("workerCount"), report.workerCount);
        result.insert(QStringLiteral("modelTypeCount"), report.modelTypeCount);
        result.insert(QStringLiteral("successCount"), report.successCount);
        result.insert(QStringLiteral("dataRaceCount"), report.dataRaceCount);
        result.insert(QStringLiteral("exceptionCount"), report.exceptionCount);
        result.insert(QStringLiteral("userFailCount"), report.userFailCount);
        result.insert(QStringLiteral("workers"), workers);
        m_specialtyConcurrency = result;
        m_specialtyMessage = QString::fromUtf8("多型号并行完成：%1；成功 %2，异常 %3，返回失败 %4。")
            .arg(QString::fromStdString(report.verdict))
            .arg(report.successCount).arg(report.exceptionCount).arg(report.userFailCount);
        emit specialtyChanged();
        finishSpecialtyThread(thread);
    });
    connect(thread, &QThread::finished, worker, &QObject::deleteLater);
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_specialtyThread == thread) {
            m_specialtyThread = nullptr;
            m_specialtyHarness.reset();
            m_specialtyFleetHarnesses.clear();
            m_specialtyBusy = false;
            emit specialtyChanged();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::selectModel(int modelIndex) {
    if (m_specialtyBusy)
        return;
    if (modelIndex < 0 || modelIndex >= static_cast<int>(m_snapshot.models.size()))
        return;
    const bool changed = m_selectedModelIndex != modelIndex;
    m_selectedModelIndex = modelIndex;
    if (changed) {
        invalidatePackageScanCache();
        ++m_modelSyncRevision;
    }
    m_configurationMessage.clear();
    m_compileLog.clear();
    m_multiObjectMessage.clear();
    m_multiObjectResultItems.clear();
    m_multiObjectTrajectories.clear();
    m_multiObjectVerdict.clear();
    m_multiObjectSummary.clear();
    if (changed && !m_specialtyBusy) {
        m_specialtyMessage.clear();
        m_specialtyPerformance.clear();
        m_specialtyTrajectory.clear();
        m_specialtyTrajectoryReport.clear();
        m_specialtyTimeScale.clear();
        m_specialtyConcurrency.clear();
        m_specialtyStaticReport.clear();
        emit specialtyChanged();
    }
    emit modelDetailsChanged();
    emit multiObjectChanged();
}

void QmlAppController::updateModelInstanceCount(int modelIndex, int count) {
    if (m_specialtyBusy || modelIndex < 0
        || modelIndex >= static_cast<int>(m_snapshot.models.size())) {
        return;
    }
    m_snapshot.models[static_cast<size_t>(modelIndex)].instanceCount = qBound(1, count, 64);
    saveSnapshot();
    rebuildDashboardFromSnapshot();
}

void QmlAppController::addModelInQml() {
    if (isAnyTaskBusy()) return;
    invalidatePackageScanCache();
    ++m_modelSyncRevision;
    m_fleetMultiObjectSelection.clear();
    m_fleetMultiObjectCounts.clear();
    SessionModelSnapshot model;
    model.name = QStringLiteral("model%1").arg(m_snapshot.models.size() + 1);
    model.userMainBody = QString::fromUtf8(UserCodeHarness::DefaultUserMainTemplate().c_str());
    model.randomVars = DefaultRandomVars();
    model.status = QString::fromUtf8("未编译");
    m_snapshot.models.push_back(model);
    m_selectedModelIndex = static_cast<int>(m_snapshot.models.size()) - 1;
    m_configurationMessage = QString::fromUtf8("已添加型号，请继续选择模型包。");
    saveSnapshot();
    rebuildDashboardFromSnapshot();
    emit multiObjectChanged();
}

void QmlAppController::removeSelectedModel() {
    if (isAnyTaskBusy()) return;
    if (m_selectedModelIndex < 0
        || m_selectedModelIndex >= static_cast<int>(m_snapshot.models.size()))
        return;
    invalidatePackageScanCache();
    ++m_modelSyncRevision;
    const QString removedName = selectedModelName();
    m_fleetMultiObjectSelection.clear();
    m_fleetMultiObjectCounts.clear();
    m_snapshot.models.erase(m_snapshot.models.begin() + m_selectedModelIndex);
    if (m_snapshot.models.empty())
        m_selectedModelIndex = -1;
    else if (m_selectedModelIndex >= static_cast<int>(m_snapshot.models.size()))
        m_selectedModelIndex = static_cast<int>(m_snapshot.models.size()) - 1;
    m_configurationMessage = QString::fromUtf8("已移除型号“%1”。").arg(removedName);
    saveSnapshot();
    rebuildDashboardFromSnapshot();
    emit multiObjectChanged();
}

void QmlAppController::invalidateSelectedCompilation(const QString& message) {
    auto* model = selectedSnapshotModel();
    if (!model) return;
    model->status = QString::fromUtf8("未编译");
    model->lastUserHarnessDll.clear();
    m_fleetMultiObjectSelection.remove(m_selectedModelIndex);
    m_configurationMessage = message;
    saveSnapshot();
    rebuildDashboardFromSnapshot();
    emit multiObjectChanged();
}

void QmlAppController::addRandomVariable() {
    if (isAnyTaskBusy()) return;
    auto* model = selectedSnapshotModel();
    if (!model) return;
    RandomVarDef variable;
    int suffix = static_cast<int>(model->randomVars.size()) + 1;
    std::string candidate;
    for (;;) {
        candidate = QStringLiteral("var%1").arg(suffix++).toStdString();
        bool exists = false;
        for (const auto& current : model->randomVars) {
            if (current.name == candidate) {
                exists = true;
                break;
            }
        }
        if (!exists) break;
    }
    variable.name = candidate;
    variable.type = RandomVarType::Double;
    variable.minValue = 0.0;
    variable.maxValue = 1.0;
    variable.enabled = true;
    model->randomVars.push_back(variable);
    invalidateSelectedCompilation(QString::fromUtf8("已添加随机变量，需要重新编译。"));
}

void QmlAppController::updateRandomVariable(int row, bool enabled, const QString& name,
                                             const QString& type, double minimum,
                                             double maximum) {
    if (isAnyTaskBusy()) return;
    auto* model = selectedSnapshotModel();
    if (!model || row < 0 || row >= static_cast<int>(model->randomVars.size()))
        return;

    const QString normalizedName = name.trimmed();
    std::string varErr;
    if (!UserCodeHarness::IsValidRandomVarName(normalizedName.toUtf8().toStdString(), &varErr)) {
        m_configurationMessage = QString::fromUtf8(varErr.c_str());
        emit modelDetailsChanged();
        return;
    }
    for (int i = 0; i < static_cast<int>(model->randomVars.size()); ++i) {
        if (i != row
            && QString::fromStdString(model->randomVars[static_cast<size_t>(i)].name)
                   == normalizedName) {
            m_configurationMessage = QString::fromUtf8("变量名“%1”已经存在。").arg(normalizedName);
            emit modelDetailsChanged();
            return;
        }
    }
    if (minimum > maximum) {
        m_configurationMessage = QString::fromUtf8("随机变量的最小值不能大于最大值。");
        emit modelDetailsChanged();
        return;
    }

    RandomVarDef& variable = model->randomVars[static_cast<size_t>(row)];
    variable.enabled = enabled;
    variable.name = normalizedName.toStdString();
    variable.type = type.compare(QStringLiteral("int"), Qt::CaseInsensitive) == 0
        ? RandomVarType::Int : RandomVarType::Double;
    variable.minValue = minimum;
    variable.maxValue = maximum;
    invalidateSelectedCompilation(QString::fromUtf8("随机变量已保存，需要重新编译。"));
}

void QmlAppController::removeRandomVariable(int row) {
    if (isAnyTaskBusy()) return;
    auto* model = selectedSnapshotModel();
    if (!model || row < 0 || row >= static_cast<int>(model->randomVars.size()))
        return;
    model->randomVars.erase(model->randomVars.begin() + row);
    invalidateSelectedCompilation(QString::fromUtf8("已删除随机变量，需要重新编译。"));
}

void QmlAppController::browseSelectedPackage() {
    if (isAnyTaskBusy()) return;
    auto* model = selectedSnapshotModel();
    if (!model) return;
    const QString selected = QFileDialog::getExistingDirectory(
        nullptr,
        QString::fromUtf8("选择型号模型包根目录（须含 include / lib / models）"),
        model->packageDir);
    if (selected.isEmpty()) return;

    const QString packageDir = QDir::toNativeSeparators(selected);
    invalidatePackageScanCache();
    CleanupPrivateModuleCopies(packageDir.toUtf8().toStdString());
    const ModelPackageFiles scanned =
        PackageScanner::ScanPackageDirectory(packageDir.toUtf8().toStdString());
    model->packageDir = packageDir;
    model->headerPaths.clear();
    for (const auto& header : scanned.allHeaderFiles) {
        model->headerPaths.append(QDir::toNativeSeparators(
            QString::fromUtf8(header.c_str())));
    }
    if (model->name.startsWith(QStringLiteral("model")))
        model->name = QFileInfo(packageDir).fileName();
    model->status = QString::fromUtf8("未编译");
    model->lastUserHarnessDll.clear();
    m_fleetMultiObjectSelection.remove(m_selectedModelIndex);
    m_configurationMessage = scanned.layoutValid()
        ? QString::fromUtf8("模型包结构有效，已选择 %1 个头文件。").arg(model->headerPaths.size())
        : QString::fromUtf8("目录已保存，但缺少 include、lib 或 models 子目录。");
    saveSnapshot();
    rebuildDashboardFromSnapshot();
    emit multiObjectChanged();
}

void QmlAppController::setHeaderSelected(const QString& path, bool selected) {
    if (isAnyTaskBusy()) return;
    auto* model = selectedSnapshotModel();
    if (!model) return;
    const QString normalized = QDir::toNativeSeparators(path);
    if (selected) {
        if (!model->headerPaths.contains(normalized))
            model->headerPaths.append(normalized);
    } else {
        model->headerPaths.removeAll(normalized);
    }
    model->status = QString::fromUtf8("未编译");
    model->lastUserHarnessDll.clear();
    m_fleetMultiObjectSelection.remove(m_selectedModelIndex);
    m_configurationMessage = QString::fromUtf8("头文件选择已更新，需要重新编译相关代码。");
    saveSnapshot();
    rebuildDashboardFromSnapshot();
}

void QmlAppController::selectAllPackageHeaders(bool selected) {
    if (isAnyTaskBusy()) return;
    auto* model = selectedSnapshotModel();
    if (!model || model->packageDir.trimmed().isEmpty()) return;
    model->headerPaths.clear();
    if (selected) {
        const ModelPackageFiles scanned = PackageScanner::ScanPackageDirectory(
            model->packageDir.toUtf8().toStdString());
        for (const std::string& header : scanned.allHeaderFiles) {
            model->headerPaths.append(QDir::toNativeSeparators(
                QString::fromUtf8(header.c_str())));
        }
    }
    model->status = QString::fromUtf8("未编译");
    model->lastUserHarnessDll.clear();
    m_fleetMultiObjectSelection.remove(m_selectedModelIndex);
    m_configurationMessage = selected
        ? QString::fromUtf8("已选择全部头文件，需要重新编译相关代码。")
        : QString::fromUtf8("已取消全部头文件，请至少选择一个用于编译。");
    saveSnapshot();
    rebuildDashboardFromSnapshot();
}

void QmlAppController::saveSelectedUserMain(const QString& code) {
    if (isAnyTaskBusy()) return;
    auto* model = selectedSnapshotModel();
    if (!model) return;
    if (model->userMainBody == code) {
        m_configurationMessage = QString::fromUtf8("代码没有变化。");
        emit modelDetailsChanged();
        return;
    }
    model->userMainBody = code;
    model->status = QString::fromUtf8("未编译");
    model->lastUserHarnessDll.clear();
    m_configurationMessage = QString::fromUtf8("对象代码已保存，需要重新编译。");
    saveSnapshot();
    rebuildDashboardFromSnapshot();
}

CompileResult QmlAppController::compileSnapshotModel(const SessionModelSnapshot& model,
                                                      int modelIndex,
                                                      std::shared_ptr<std::atomic<bool>> cancelFlag) {
    UserHarnessConfig config;
    config.userMainBody = model.userMainBody.toUtf8().toStdString();
    config.randomVars = model.randomVars;
    config.stepCount = qBound(1, model.multiObjectSteps, 100000);
    config.stepDt = model.multiObjectDt > 0.0 ? model.multiObjectDt : 0.02;
    for (const QString& header : model.headerPaths)
        config.headerPaths.push_back(header.toUtf8().toStdString());

    const std::string packageUtf8 = model.packageDir.toUtf8().toStdString();
    const ModelPackageFiles scanned = PackageScanner::ScanPackageDirectory(packageUtf8);
    if (scanned.includeDirExists) config.includeDirs.push_back(scanned.includeDir);
    if (scanned.modelsDirExists) config.libPaths.push_back(scanned.modelsDir);
    if (scanned.libDirExists) config.libPaths.push_back(scanned.libDir);
    // 优先链接 Release 库文件；若未区分则链接全部；去重且不设 <=20 硬上限
    const auto& libsToLink = !scanned.releaseLibFiles.empty()
        ? scanned.releaseLibFiles : scanned.allLibFiles;
    for (const auto& lib : libsToLink) {
        if (std::find(config.linkLibs.begin(), config.linkLibs.end(), lib) == config.linkLibs.end()) {
            config.linkLibs.push_back(lib);
        }
    }

    const QString folder = SafeFolderName(model.name, modelIndex);
    const QString outputDir = QDir(QCoreApplication::applicationDirPath())
        .filePath(QStringLiteral("TestModel/%1").arg(folder));
    QDir().mkpath(outputDir);
    config.workDir = QDir::toNativeSeparators(outputDir).toUtf8().toStdString();
    config.outputBaseName = (folder + QStringLiteral("_UserHarness")).toUtf8().toStdString();

    UserCodeHarness harness;
    return harness.Compile(config, cancelFlag);
}

void QmlAppController::saveStepSettings(int steps, double dt) {
    auto* model = selectedSnapshotModel();
    if (!model) return;
    model->multiObjectSteps = qBound(1, steps, 100000);
    model->multiObjectDt = qBound(0.000001, dt, 60.0);
    // 步数与步长在运行期传入 Harness，无需重新编译。
    m_configurationMessage = QString::fromUtf8("运行步数已更新为 %1 步 · dt %2，全部测试项共用该设置。")
        .arg(model->multiObjectSteps).arg(model->multiObjectDt);
    saveSnapshot();
    emit modelDetailsChanged();
    emit multiObjectChanged();
}

void QmlAppController::saveMultiObjectConfiguration(
    int objectCount, double tolerance, int schedule) {
    auto* model = selectedSnapshotModel();
    if (!model || m_multiObjectBusy) return;
    model->multiObjectCount = qBound(2, objectCount, 64);
    model->multiObjectTolerance = qBound(0.0, tolerance, 1.0);
    model->multiObjectSchedule = qBound(0, schedule, 2);
    saveSnapshot();
    emit multiObjectChanged();
}

void QmlAppController::runSelectedMultiObject(
    int objectCount, double tolerance, int schedule) {
    if (m_multiObjectBusy || m_multiObjectThread) return;
    saveMultiObjectConfiguration(objectCount, tolerance, schedule);
    auto* model = selectedSnapshotModel();
    if (!model) return;
    // 对象代码只需编译一次：与预检、压测、并发共用同一个 DLL。
    if (model->lastUserHarnessDll.isEmpty()
        || !QFileInfo::exists(model->lastUserHarnessDll)) {
        m_multiObjectMessage = QString::fromUtf8("当前型号尚未编译，请先在“型号与代码”页保存并编译。");
        emit multiObjectChanged();
        return;
    }

    const SessionModelSnapshot modelCopy = *model;
    m_multiObjectBusy = true;
    m_multiObjectMessage = QString::fromUtf8("正在执行基线与交错测试…");
    m_multiObjectResultItems.clear();
    m_multiObjectTrajectories.clear();
    m_multiObjectVerdict.clear();
    m_multiObjectSummary.clear();
    m_multiObjectResultIsFleet = false;
    emit multiObjectChanged();

    const QPointer<QmlAppController> self(this);
    QThread* thread = QThread::create([self, modelCopy]() {
        MultiObjectHarness harness;
        std::string loadError;
        if (!harness.LoadCompiledDll(
                modelCopy.lastUserHarnessDll.toUtf8().toStdString(), loadError)) {
            if (!self) return;
            const QString msg = QString::fromUtf8("无法加载多对象 Harness：%1")
                .arg(QString::fromUtf8(loadError.c_str()));
            QMetaObject::invokeMethod(self.data(), [self, msg]() {
                if (!self) return;
                self->m_multiObjectMessage = msg;
                emit self->multiObjectChanged();
            }, Qt::QueuedConnection);
            return;
        }
        harness.SetEnabledRandomVars(modelCopy.randomVars);

        MultiObjectTestConfig config;
        config.objectCount = modelCopy.multiObjectCount;
        config.stepCount = modelCopy.multiObjectSteps;
        config.stepDt = modelCopy.multiObjectDt;
        config.tolerance = modelCopy.multiObjectTolerance;
        config.schedule = static_cast<MultiObjectSchedule>(modelCopy.multiObjectSchedule);
        config.randomSeed = 20260902u;
        const RandomValueBlob values = harness.Sample(config.randomSeed, config.objectCount);
        const MultiObjectTestReport report =
            SingleThreadMultiObjectTester::Run(harness, config, values);

        QVariantList resultItems;
        QVariantList trajectories;
        for (const MultiObjectResult& object : report.objectResults) {
            QVariantMap row;
            row.insert(QStringLiteral("objectId"), object.objectId);
            row.insert(QStringLiteral("baselinePoints"),
                       static_cast<int>(object.baselineTrajectory.size()));
            row.insert(QStringLiteral("interleavedPoints"),
                       static_cast<int>(object.interleavedTrajectory.size()));
            row.insert(QStringLiteral("deviation"), object.maxPositionDeviation);
            row.insert(QStringLiteral("baselineReturn"), object.baselineReturnCode);
            row.insert(QStringLiteral("interleavedReturn"), object.interleavedReturnCode);
            row.insert(QStringLiteral("detail"), QString::fromUtf8(object.detail.c_str()));
            const bool complete =
                static_cast<int>(object.baselineTrajectory.size()) == config.stepCount
                && static_cast<int>(object.interleavedTrajectory.size()) == config.stepCount;
            const bool passed = !object.exceptionOccurred
                && object.baselineReturnCode == 0
                && object.interleavedReturnCode == 0
                && complete
                && std::isfinite(object.maxPositionDeviation)
                && object.maxPositionDeviation <= config.tolerance;
            row.insert(QStringLiteral("state"), passed ? QString::fromUtf8("通过")
                                                        : QString::fromUtf8("异常"));
            resultItems.append(row);

            auto appendSeries = [&trajectories, &object](const std::vector<TrajectorySample>& samples,
                                                         bool baseline) {
                QVariantList points;
                for (const TrajectorySample& point : samples) {
                    QVariantMap value;
                    value.insert(QStringLiteral("x"), point.lon);
                    value.insert(QStringLiteral("y"), point.lat);
                    points.append(value);
                }
                QVariantMap series;
                series.insert(QStringLiteral("objectId"), object.objectId);
                series.insert(QStringLiteral("baseline"), baseline);
                series.insert(QStringLiteral("points"), points);
                trajectories.append(series);
            };
            appendSeries(object.baselineTrajectory, true);
            appendSeries(object.interleavedTrajectory, false);
        }

        const QString verdict = QString::fromUtf8(report.verdict.c_str());
        const QString summary = QString::fromUtf8(report.summary.c_str());
        const double maxDev = report.maxPositionDeviation;
        const double maxFrameMs = report.maxFrameTimeMs;
        const double memDelta = report.memoryDeltaMB;
        if (!self) return;
        QMetaObject::invokeMethod(self.data(), [self, resultItems, trajectories, verdict, summary, maxDev, maxFrameMs, memDelta]() {
            if (!self) return;
            self->m_multiObjectResultItems = resultItems;
            self->m_multiObjectTrajectories = trajectories;
            self->m_multiObjectVerdict = verdict;
            self->m_multiObjectSummary = summary;
            self->m_multiObjectMaxDeviation = maxDev;
            self->m_multiObjectMaxFrameMs = maxFrameMs;
            self->m_multiObjectMemoryDeltaMB = memDelta;
            self->m_multiObjectMessage = QString::fromUtf8("测试完成：%1 — %2").arg(verdict, summary);
            self->appendLog(self->m_multiObjectMessage);
            emit self->logsChanged();
            emit self->multiObjectChanged();
        }, Qt::QueuedConnection);
    });
    m_multiObjectThread = thread;
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_multiObjectThread == thread) {
            m_multiObjectThread = nullptr;
            m_multiObjectBusy = false;
            emit multiObjectChanged();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::initializeFleetMultiObjectSelection() {
    // 只准备默认勾选与对象数，保留上一次的测试结果。
    if (m_fleetMultiObjectSelection.isEmpty()) {
        for (int i = 0; i < static_cast<int>(m_snapshot.models.size()); ++i) {
            const SessionModelSnapshot& model = m_snapshot.models[static_cast<size_t>(i)];
            if (!model.lastUserHarnessDll.isEmpty()
                && QFileInfo::exists(model.lastUserHarnessDll)) {
                m_fleetMultiObjectSelection.insert(i);
                m_fleetMultiObjectCounts.insert(i, qBound(1, model.multiObjectCount, 32));
            }
        }
    }
    emit multiObjectChanged();
}

void QmlAppController::updateFleetMultiObjectModel(
    int modelIndex, bool selected, int objectCount) {
    if (modelIndex < 0 || modelIndex >= static_cast<int>(m_snapshot.models.size()))
        return;
    const SessionModelSnapshot& model = m_snapshot.models[static_cast<size_t>(modelIndex)];
    const bool ready = !model.lastUserHarnessDll.isEmpty()
        && QFileInfo::exists(model.lastUserHarnessDll);
    if (selected && ready)
        m_fleetMultiObjectSelection.insert(modelIndex);
    else
        m_fleetMultiObjectSelection.remove(modelIndex);
    m_fleetMultiObjectCounts.insert(modelIndex, qBound(1, objectCount, 32));
    emit multiObjectChanged();
}

void QmlAppController::runFleetMultiObject(double tolerance, int schedule) {
    if (m_multiObjectBusy || m_multiObjectThread) return;

    struct FleetModelInput {
        SessionModelSnapshot snapshot;
        QString displayName;
        int objectCount = 2;
    };
    std::vector<FleetModelInput> selectedModels;
    for (int i = 0; i < static_cast<int>(m_snapshot.models.size()); ++i) {
        if (!m_fleetMultiObjectSelection.contains(i)) continue;
        const SessionModelSnapshot& model = m_snapshot.models[static_cast<size_t>(i)];
        if (model.lastUserHarnessDll.isEmpty()
            || !QFileInfo::exists(model.lastUserHarnessDll)) {
            continue;
        }
        FleetModelInput item;
        item.snapshot = model;
        item.displayName = DisplayName(model, i);
        item.objectCount = m_fleetMultiObjectCounts.value(
            i, qBound(1, model.multiObjectCount, 32));
        selectedModels.push_back(std::move(item));
    }

    if (selectedModels.size() < 2) {
        m_multiObjectMessage = QString::fromUtf8("跨型号对象交错至少需要选择两个已编译型号。");
        emit multiObjectChanged();
        return;
    }

    const int stepCount = qBound(1, selectedModels.front().snapshot.multiObjectSteps, 100000);
    const double stepDt = selectedModels.front().snapshot.multiObjectDt > 0.0
        ? selectedModels.front().snapshot.multiObjectDt : 0.02;
    const double clampedTol = qBound(0.0, tolerance, 1.0);
    const MultiObjectSchedule clampedSchedule = static_cast<MultiObjectSchedule>(qBound(0, schedule, 2));

    m_multiObjectBusy = true;
    m_multiObjectMessage = QString::fromUtf8("正在执行跨型号对象交错测试…");
    m_multiObjectResultItems.clear();
    m_multiObjectTrajectories.clear();
    m_multiObjectVerdict.clear();
    m_multiObjectSummary.clear();
    m_multiObjectResultIsFleet = true;
    emit multiObjectChanged();

    const QPointer<QmlAppController> self(this);
    QThread* thread = QThread::create([self, selectedModels, stepCount, stepDt, clampedTol, clampedSchedule]() {
        std::vector<std::unique_ptr<MultiObjectHarness>> harnesses;
        FleetMultiObjectTestConfig config;
        config.tolerance = clampedTol;
        config.schedule = clampedSchedule;
        config.randomSeed = 20260903u;
        config.stepCount = stepCount;
        config.stepDt = stepDt;

        for (const auto& item : selectedModels) {
            std::unique_ptr<MultiObjectHarness> harness(new MultiObjectHarness());
            std::string error;
            if (!harness->LoadCompiledDll(
                    item.snapshot.lastUserHarnessDll.toUtf8().toStdString(), error)) {
                if (!self) return;
                const QString msg = QString::fromUtf8("型号“%1”的对象代码加载失败：%2")
                    .arg(item.displayName, QString::fromUtf8(error.c_str()));
                QMetaObject::invokeMethod(self.data(), [self, msg]() {
                    if (!self) return;
                    self->m_multiObjectMessage = msg;
                    emit self->multiObjectChanged();
                }, Qt::QueuedConnection);
                return;
            }
            harness->SetEnabledRandomVars(item.snapshot.randomVars);
            if (!harness->SupportsObjectSession()) {
                if (!self) return;
                const QString msg = QString::fromUtf8(
                    "型号“%1”不支持对象级调度，请重新编译对象代码。")
                    .arg(item.displayName);
                QMetaObject::invokeMethod(self.data(), [self, msg]() {
                    if (!self) return;
                    self->m_multiObjectMessage = msg;
                    emit self->multiObjectChanged();
                }, Qt::QueuedConnection);
                return;
            }
            FleetMultiObjectModelSpec spec;
            spec.harness = harness.get();
            spec.modelName = item.displayName.toUtf8().toStdString();
            spec.objectCount = item.objectCount;
            config.models.push_back(spec);
            harnesses.push_back(std::move(harness));
        }

        const FleetMultiObjectTestReport report =
            FleetSingleThreadMultiObjectTester::Run(config);
        QVariantList resultItems;
        QVariantList trajectories;
        for (const FleetMultiObjectResult& object : report.objectResults) {
            const MultiObjectResult& detail = object.detail;
            QVariantMap row;
            row.insert(QStringLiteral("objectId"), object.globalObjectId);
            row.insert(QStringLiteral("localObjectId"), object.localObjectId);
            row.insert(QStringLiteral("modelName"), QString::fromUtf8(object.modelName.c_str()));
            row.insert(QStringLiteral("baselinePoints"),
                       static_cast<int>(detail.baselineTrajectory.size()));
            row.insert(QStringLiteral("interleavedPoints"),
                       static_cast<int>(detail.interleavedTrajectory.size()));
            row.insert(QStringLiteral("deviation"), detail.maxPositionDeviation);
            row.insert(QStringLiteral("baselineReturn"), detail.baselineReturnCode);
            row.insert(QStringLiteral("interleavedReturn"), detail.interleavedReturnCode);
            row.insert(QStringLiteral("detail"), QString::fromUtf8(detail.detail.c_str()));
            const bool complete =
                static_cast<int>(detail.baselineTrajectory.size()) == config.stepCount
                && static_cast<int>(detail.interleavedTrajectory.size()) == config.stepCount;
            const bool passed = !detail.exceptionOccurred
                && detail.baselineReturnCode == 0
                && detail.interleavedReturnCode == 0
                && complete
                && std::isfinite(detail.maxPositionDeviation)
                && detail.maxPositionDeviation <= config.tolerance;
            row.insert(QStringLiteral("state"), passed ? QString::fromUtf8("通过")
                                                        : QString::fromUtf8("异常"));
            resultItems.append(row);

            auto appendSeries = [&trajectories, &object](const std::vector<TrajectorySample>& samples,
                                                         bool baseline) {
                QVariantList points;
                for (const TrajectorySample& point : samples) {
                    QVariantMap value;
                    value.insert(QStringLiteral("x"), point.lon);
                    value.insert(QStringLiteral("y"), point.lat);
                    points.append(value);
                }
                QVariantMap series;
                series.insert(QStringLiteral("objectId"), object.globalObjectId);
                series.insert(QStringLiteral("modelName"),
                              QString::fromUtf8(object.modelName.c_str()));
                series.insert(QStringLiteral("baseline"), baseline);
                series.insert(QStringLiteral("points"), points);
                trajectories.append(series);
            };
            appendSeries(detail.baselineTrajectory, true);
            appendSeries(detail.interleavedTrajectory, false);
        }

        const QString verdict = QString::fromUtf8(report.verdict.c_str());
        const QString summary = QString::fromUtf8(report.summary.c_str());
        const double maxDev = report.maxPositionDeviation;
        const double maxFrameMs = report.maxFrameTimeMs;
        const double memDelta = report.memoryDeltaMB;
        if (!self) return;
        QMetaObject::invokeMethod(self.data(), [self, resultItems, trajectories, verdict, summary, maxDev, maxFrameMs, memDelta]() {
            if (!self) return;
            self->m_multiObjectResultItems = resultItems;
            self->m_multiObjectTrajectories = trajectories;
            self->m_multiObjectVerdict = verdict;
            self->m_multiObjectSummary = summary;
            self->m_multiObjectMaxDeviation = maxDev;
            self->m_multiObjectMaxFrameMs = maxFrameMs;
            self->m_multiObjectMemoryDeltaMB = memDelta;
            self->m_multiObjectMessage = QString::fromUtf8("跨型号测试完成：%1 — %2").arg(verdict, summary);
            self->appendLog(self->m_multiObjectMessage);
            emit self->logsChanged();
            emit self->multiObjectChanged();
        }, Qt::QueuedConnection);
    });
    m_multiObjectThread = thread;
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_multiObjectThread == thread) {
            m_multiObjectThread = nullptr;
            m_multiObjectBusy = false;
            emit multiObjectChanged();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::setBusyProgress(double value) {
    if (m_busyProgress == value) return;
    m_busyProgress = value;
    emit busyProgressChanged();
}

void QmlAppController::appendLog(const QString& text) {
    m_logLines.append(QStringLiteral("[%1] %2")
        .arg(QTime::currentTime().toString(QStringLiteral("HH:mm:ss.zzz")), text));
    while (m_logLines.size() > 1000) m_logLines.removeFirst();
}

void QmlAppController::compileSelectedModel(const QString& code) {
    auto* model = selectedSnapshotModel();
    if (!model || m_compileBusy || m_compileThread) return;
    model->userMainBody = code;
    if (model->packageDir.trimmed().isEmpty() || model->headerPaths.isEmpty()) {
        m_configurationMessage = QString::fromUtf8("请先选择包含头文件的有效模型包。");
        emit modelDetailsChanged();
        return;
    }
    if (model->userMainBody.trimmed().isEmpty()) {
        m_configurationMessage = QString::fromUtf8("UserMain 代码不能为空。");
        emit modelDetailsChanged();
        return;
    }

    const int modelIdx = m_selectedModelIndex;
    const QString modelName = selectedModelName();
    const SessionModelSnapshot modelCopy = *model;
    saveSnapshot();

    m_compileBusy = true;
    m_compileCancelFlag = std::make_shared<std::atomic<bool>>(false);
    auto cancelFlag = m_compileCancelFlag;
    setBusyProgress(-1.0);
    m_configurationMessage = QString::fromUtf8("正在编译 %1…").arg(modelName);
    appendLog(m_configurationMessage);
    emit compileStateChanged();
    emit modelDetailsChanged();
    emit logsChanged();

    const QPointer<QmlAppController> self(this);
    QThread* thread = QThread::create([self, modelCopy, modelIdx, modelName, cancelFlag]() {
        const CompileResult result = self
            ? self->compileSnapshotModel(modelCopy, modelIdx, cancelFlag)
            : CompileResult{};
        if (!self) return;
        const bool wasCancelled = cancelFlag && cancelFlag->load();
        QMetaObject::invokeMethod(self.data(), [self, result, modelIdx, modelName, wasCancelled]() {
            if (!self) return;
            const QString fullLog = QString::fromUtf8(result.log.c_str()).trimmed();
            self->m_compileLog = ReorderLogForDisplay(fullLog);
            if (modelIdx >= 0 && modelIdx < static_cast<int>(self->m_snapshot.models.size())) {
                SessionModelSnapshot& target = self->m_snapshot.models[static_cast<size_t>(modelIdx)];
                if (wasCancelled) {
                    target.status = QString::fromUtf8("未编译");
                    self->m_configurationMessage = QString::fromUtf8("编译已取消。");
                    self->appendLog(QString::fromUtf8("编译已取消：%1").arg(modelName));
                } else if (result.success) {
                    target.status = QString::fromUtf8("已加载");
                    target.lastUserHarnessDll = QString::fromUtf8(result.dllPath.c_str());
                    self->m_configurationMessage = QString::fromUtf8("编译成功，可以返回首页执行预检。");
                    self->appendLog(QString::fromUtf8("编译成功：%1").arg(modelName));
                } else {
                    target.status = QString::fromUtf8("编译失败");
                    target.lastUserHarnessDll.clear();
                    self->m_configurationMessage = QString::fromUtf8("编译失败：%1").arg(LastLogLine(fullLog));
                    self->appendLog(QString::fromUtf8("编译失败：%1").arg(modelName));
                }
            }
            emit self->logsChanged();
            self->saveSnapshot();
            self->m_compileBusy = false;
            self->setBusyProgress(-1.0);
            self->rebuildDashboardFromSnapshot();
            emit self->compileStateChanged();
        }, Qt::QueuedConnection);
    });
    m_compileThread = thread;
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_compileThread == thread) {
            m_compileThread = nullptr;
            m_compileCancelFlag.reset();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::compileAllModelsInQml(const QString& currentCode) {
    if (m_compileBusy || m_compileThread || m_snapshot.models.empty()) return;
    if (auto* current = selectedSnapshotModel())
        current->userMainBody = currentCode;
    saveSnapshot();

    const std::vector<SessionModelSnapshot> modelsCopy = m_snapshot.models;
    m_compileBusy = true;
    m_compileCancelFlag = std::make_shared<std::atomic<bool>>(false);
    auto cancelFlag = m_compileCancelFlag;
    setBusyProgress(0.0);
    emit compileStateChanged();

    const QPointer<QmlAppController> self(this);
    QThread* thread = QThread::create([self, modelsCopy, cancelFlag]() {
        int succeeded = 0;
        QString lastFailure;
        QString allLog;
        const int total = static_cast<int>(modelsCopy.size());

        for (int i = 0; i < total; ++i) {
            if (cancelFlag && cancelFlag->load()) break;
            const SessionModelSnapshot& model = modelsCopy[static_cast<size_t>(i)];
            const QString name = DisplayName(model, i);
            const double startProg = (static_cast<double>(i) + 0.2) / total;
            if (!self) return;
            QMetaObject::invokeMethod(self.data(), [self, name, i, total, startProg]() {
                if (!self) return;
                self->m_configurationMessage = QString::fromUtf8("正在编译 %1（%2/%3）…")
                    .arg(name).arg(i + 1).arg(total);
                self->setBusyProgress(startProg);
                self->appendLog(self->m_configurationMessage);
                emit self->modelDetailsChanged();
                emit self->logsChanged();
            }, Qt::QueuedConnection);

            QString newStatus;
            QString newDll;
            QString logLine;
            if (model.packageDir.trimmed().isEmpty() || model.headerPaths.isEmpty()) {
                newStatus = QString::fromUtf8("失败:无头文件");
                lastFailure = QString::fromUtf8("%1 尚未选择有效模型包").arg(name);
                logLine = QString::fromUtf8("跳过编译：%1 尚未选择有效模型包").arg(name);
            } else if (model.userMainBody.trimmed().isEmpty()) {
                newStatus = QString::fromUtf8("失败:无UserMain");
                lastFailure = QString::fromUtf8("%1 的 UserMain 为空").arg(name);
                logLine = QString::fromUtf8("跳过编译：%1 的 UserMain 为空").arg(name);
            } else {
                const CompileResult result = self->compileSnapshotModel(model, i, cancelFlag);
                allLog += QStringLiteral("===== %1 =====\n").arg(name);
                allLog += QString::fromUtf8(result.log.c_str()).trimmed();
                allLog += QStringLiteral("\n\n");
                if (cancelFlag && cancelFlag->load()) {
                    newStatus = QString::fromUtf8("未编译");
                    logLine = QString::fromUtf8("编译已取消：%1").arg(name);
                } else if (result.success) {
                    newStatus = QString::fromUtf8("已加载");
                    newDll = QString::fromUtf8(result.dllPath.c_str());
                    ++succeeded;
                    logLine = QString::fromUtf8("编译成功：%1").arg(name);
                } else {
                    newStatus = QString::fromUtf8("编译失败");
                    lastFailure = QString::fromUtf8("%1 编译失败").arg(name);
                    logLine = QString::fromUtf8("编译失败：%1").arg(name);
                }
            }
            const double endProg = static_cast<double>(i + 1) / total;
            if (!self) return;
            QMetaObject::invokeMethod(self.data(), [self, i, newStatus, newDll, logLine, endProg]() {
                if (!self) return;
                if (i < static_cast<int>(self->m_snapshot.models.size())) {
                    SessionModelSnapshot& target = self->m_snapshot.models[static_cast<size_t>(i)];
                    target.status = newStatus;
                    target.lastUserHarnessDll = newDll;
                }
                self->appendLog(logLine);
                emit self->logsChanged();
                self->setBusyProgress(endProg);
            }, Qt::QueuedConnection);
        }

        const bool wasCancelled = cancelFlag && cancelFlag->load();
        if (!self) return;
        QMetaObject::invokeMethod(self.data(), [self, allLog, succeeded, total, lastFailure, wasCancelled]() {
            if (!self) return;
            self->m_compileLog = ReorderLogForDisplay(allLog.trimmed());
            if (wasCancelled) {
                self->m_configurationMessage = QString::fromUtf8("批量编译已取消（已完成 %1/%2）。")
                    .arg(succeeded).arg(total);
            } else if (succeeded == total) {
                self->m_configurationMessage = QString::fromUtf8("全部 %1 个型号编译成功，可以执行一键预检。")
                    .arg(succeeded);
            } else {
                self->m_configurationMessage = QString::fromUtf8("已编译成功 %1/%2；%3。")
                    .arg(succeeded).arg(total)
                    .arg(lastFailure.isEmpty() ? QString::fromUtf8("请检查失败型号") : lastFailure);
            }
            self->appendLog(self->m_configurationMessage);
            emit self->logsChanged();
            self->saveSnapshot();
            self->m_compileBusy = false;
            self->setBusyProgress(-1.0);
            self->rebuildDashboardFromSnapshot();
            emit self->modelDetailsChanged();
            emit self->compileStateChanged();
        }, Qt::QueuedConnection);
    });
    m_compileThread = thread;
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_compileThread == thread) {
            m_compileThread = nullptr;
            m_compileCancelFlag.reset();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::saveResultSnapshot() const {
    const QString directory = QDir(QCoreApplication::applicationDirPath())
        .filePath(QStringLiteral("session"));
    QDir().mkpath(directory);
    QJsonObject root;
    root.insert(QStringLiteral("timestamp"), m_resultTimestamp);
    root.insert(QStringLiteral("overallPass"), m_resultOverallPass);
    root.insert(QStringLiteral("passCount"), m_resultPassCount);
    root.insert(QStringLiteral("warnCount"), m_resultWarnCount);
    root.insert(QStringLiteral("failCount"), m_resultFailCount);
    root.insert(QStringLiteral("pendingCount"), m_resultPendingCount);
    root.insert(QStringLiteral("cachedReportPath"), m_cachedReportPath);
    root.insert(QStringLiteral("items"), QJsonArray::fromVariantList(m_resultItems));
    root.insert(QStringLiteral("models"), QJsonArray::fromVariantList(m_resultModels));
    root.insert(QStringLiteral("concurrency"),
                QJsonArray::fromVariantList(m_resultConcurrency));
    root.insert(QStringLiteral("headerConflicts"),
                QJsonObject::fromVariantMap(m_resultHeaderConflicts));
    root.insert(QStringLiteral("multiObject"),
                QJsonArray::fromVariantList(m_resultMultiObject));

    QSaveFile file(QDir(directory).filePath(QStringLiteral("last_result.json")));
    if (!file.open(QIODevice::WriteOnly)) return;
    file.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    file.commit();
}

void QmlAppController::loadResultSnapshot() {
    const QString path = QDir(QCoreApplication::applicationDirPath())
        .filePath(QStringLiteral("session/last_result.json"));
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return;
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
    if (!document.isObject()) return;
    const QJsonObject root = document.object();
    m_resultTimestamp = root.value(QStringLiteral("timestamp")).toString();
    m_resultOverallPass = root.value(QStringLiteral("overallPass")).toBool();
    m_resultPassCount = root.value(QStringLiteral("passCount")).toInt();
    m_resultWarnCount = root.value(QStringLiteral("warnCount")).toInt();
    m_resultFailCount = root.value(QStringLiteral("failCount")).toInt();
    m_resultPendingCount = root.value(QStringLiteral("pendingCount")).toInt();
    m_cachedReportPath = root.value(QStringLiteral("cachedReportPath")).toString();
    m_resultItems = EnrichResultItems(
        root.value(QStringLiteral("items")).toArray().toVariantList());
    m_resultModels = root.value(QStringLiteral("models")).toArray().toVariantList();
    m_resultConcurrency = root.value(QStringLiteral("concurrency"))
        .toArray().toVariantList();
    m_resultHeaderConflicts = root.value(QStringLiteral("headerConflicts"))
        .toObject().toVariantMap();
    m_resultMultiObject = root.value(QStringLiteral("multiObject"))
        .toArray().toVariantList();
    emit resultsChanged();
}

void QmlAppController::loadReportHistory() {
    const QString path = QDir(QCoreApplication::applicationDirPath())
        .filePath(QStringLiteral("session/report_history.json"));
    QFile file(path);
    if (file.open(QIODevice::ReadOnly)) {
        const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
        if (document.isArray())
            m_reportHistory = document.array().toVariantList();
    }
    QVariantList existing;
    bool historyChanged = false;
    for (const QVariant& value : m_reportHistory) {
        QVariantMap row = value.toMap();
        const QString sourcePath = row.value(QStringLiteral("path")).toString();
        if (QFileInfo(sourcePath).fileName() == QStringLiteral("last_precheck_report.html")
            && QFileInfo::exists(sourcePath)) {
            const QString archiveDirectory = QDir(QCoreApplication::applicationDirPath())
                .filePath(QStringLiteral("session/reports"));
            QDir().mkpath(archiveDirectory);
            const QString archivePath = QDir(archiveDirectory).filePath(
                QStringLiteral("Precheck_Imported_%1.html").arg(
                    QDateTime::currentDateTime().toString(
                        QStringLiteral("yyyyMMdd_HHmmss_zzz"))));
            if (QFile::copy(sourcePath, archivePath)) {
                row.insert(QStringLiteral("path"), QDir::toNativeSeparators(archivePath));
                historyChanged = true;
            }
        }
        if (QFileInfo::exists(row.value(QStringLiteral("path")).toString()))
            existing.append(row);
        else
            historyChanged = true;
    }
    m_reportHistory = existing;
    if (m_reportHistory.isEmpty() && !m_cachedReportPath.isEmpty()
        && QFileInfo::exists(m_cachedReportPath)) {
        QString importedPath = m_cachedReportPath;
        const QString archiveDirectory = QDir(QCoreApplication::applicationDirPath())
            .filePath(QStringLiteral("session/reports"));
        QDir().mkpath(archiveDirectory);
        const QString archivePath = QDir(archiveDirectory).filePath(
            QStringLiteral("Precheck_Imported_%1.html").arg(
                QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss_zzz"))));
        if (QFile::copy(m_cachedReportPath, archivePath))
            importedPath = QDir::toNativeSeparators(archivePath);
        QVariantMap row;
        row.insert(QStringLiteral("path"), importedPath);
        row.insert(QStringLiteral("timestamp"), m_resultTimestamp);
        row.insert(QStringLiteral("overallPass"), m_resultOverallPass);
        row.insert(QStringLiteral("passCount"), m_resultPassCount);
        row.insert(QStringLiteral("warnCount"), m_resultWarnCount);
        row.insert(QStringLiteral("failCount"), m_resultFailCount);
        row.insert(QStringLiteral("pendingCount"), m_resultPendingCount);
        m_reportHistory.append(row);
        saveReportHistory();
    } else if (historyChanged) {
        saveReportHistory();
    }
    emit resultsChanged();
}

void QmlAppController::saveReportHistory() const {
    const QString directory = QDir(QCoreApplication::applicationDirPath())
        .filePath(QStringLiteral("session"));
    QDir().mkpath(directory);
    QSaveFile file(QDir(directory).filePath(QStringLiteral("report_history.json")));
    if (!file.open(QIODevice::WriteOnly)) return;
    file.write(QJsonDocument(QJsonArray::fromVariantList(m_reportHistory))
                   .toJson(QJsonDocument::Indented));
    file.commit();
}

void QmlAppController::archiveCurrentReport() {
    if (m_cachedReportPath.isEmpty() || !QFileInfo::exists(m_cachedReportPath))
        return;
    const QString directory = QDir(QCoreApplication::applicationDirPath())
        .filePath(QStringLiteral("session/reports"));
    QDir().mkpath(directory);
    const QString archivePath = QDir(directory).filePath(
        QStringLiteral("Precheck_%1.html")
            .arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss_zzz"))));
    QFile source(m_cachedReportPath);
    QSaveFile target(archivePath);
    if (!source.open(QIODevice::ReadOnly) || !target.open(QIODevice::WriteOnly))
        return;
    target.write(source.readAll());
    if (!target.commit()) return;

    QVariantMap row;
    row.insert(QStringLiteral("path"), QDir::toNativeSeparators(archivePath));
    row.insert(QStringLiteral("timestamp"), m_resultTimestamp);
    row.insert(QStringLiteral("overallPass"), m_resultOverallPass);
    row.insert(QStringLiteral("passCount"), m_resultPassCount);
    row.insert(QStringLiteral("warnCount"), m_resultWarnCount);
    row.insert(QStringLiteral("failCount"), m_resultFailCount);
    row.insert(QStringLiteral("pendingCount"), m_resultPendingCount);
    m_reportHistory.prepend(row);
    saveReportHistory();
}

void QmlAppController::openCachedReport() {
    if (!m_cachedReportPath.isEmpty() && QFileInfo::exists(m_cachedReportPath))
        QDesktopServices::openUrl(QUrl::fromLocalFile(m_cachedReportPath));
    else
        openReport();
}

void QmlAppController::openReportAt(int index) {
    if (index < 0 || index >= m_reportHistory.size()) return;
    const QString path = m_reportHistory.at(index).toMap()
        .value(QStringLiteral("path")).toString();
    if (QFileInfo::exists(path))
        QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}

void QmlAppController::exportReportAt(int index) {
    if (index < 0 || index >= m_reportHistory.size()) return;
    const QString sourcePath = m_reportHistory.at(index).toMap()
        .value(QStringLiteral("path")).toString();
    QFile source(sourcePath);
    if (!source.open(QIODevice::ReadOnly)) {
        m_precheckError = QString::fromUtf8("无法读取历史报告文件：%1").arg(sourcePath);
        emit precheckStateChanged();
        return;
    }

    QString defaultName = QFileInfo(sourcePath).fileName();
    QString selectedFilter;
    const QString targetPath = QFileDialog::getSaveFileName(
        nullptr, QString::fromUtf8("导出预检报告"),
        defaultName,
        QString::fromUtf8("HTML 报告 (*.html);;PDF 报告 (*.pdf)"),
        &selectedFilter);
    if (targetPath.isEmpty()) return;

    const QByteArray htmlBytes = source.readAll();
    QString finalPath = targetPath;
    if (selectedFilter.contains(QStringLiteral("*.pdf"))
        && !finalPath.endsWith(QStringLiteral(".pdf"), Qt::CaseInsensitive)) {
        finalPath += QStringLiteral(".pdf");
    } else if (selectedFilter.contains(QStringLiteral("*.html"))
               && !finalPath.endsWith(QStringLiteral(".html"), Qt::CaseInsensitive)
               && !finalPath.endsWith(QStringLiteral(".htm"), Qt::CaseInsensitive)) {
        finalPath += QStringLiteral(".html");
    }

    if (finalPath.endsWith(QStringLiteral(".pdf"), Qt::CaseInsensitive)) {
        if (!ReportGenerator::ExportHtmlToPdf(htmlBytes.toStdString(), finalPath.toUtf8().toStdString())) {
            m_precheckError = QString::fromUtf8("导出 PDF 报告失败，请确认目标文件未被占用且目录可写。");
            emit precheckStateChanged();
        }
    } else {
        QSaveFile target(finalPath);
        if (!target.open(QIODevice::WriteOnly)
            || target.write(htmlBytes) != htmlBytes.size()
            || !target.commit()) {
            target.cancelWriting();
            m_precheckError = QString::fromUtf8("导出 HTML 报告失败：%1").arg(target.errorString());
            emit precheckStateChanged();
        }
    }
}

void QmlAppController::openReportsFolder() {
    const QString directory = QDir(QCoreApplication::applicationDirPath())
        .filePath(QStringLiteral("session/reports"));
    QDir().mkpath(directory);
    QDesktopServices::openUrl(QUrl::fromLocalFile(directory));
}

void QmlAppController::clearLogs() {
    m_logLines.clear();
    emit logsChanged();
}

void QmlAppController::exportLogs() {
    if (m_logLines.isEmpty()) return;
    const QString target = QFileDialog::getSaveFileName(
        nullptr, QString::fromUtf8("导出运行日志"),
        QStringLiteral("ModelPrecheck_Log.txt"),
        QStringLiteral("Text Files (*.txt)"));
    if (target.isEmpty()) return;
    QSaveFile file(target);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Text)) return;
    file.write(m_logLines.join(QStringLiteral("\r\n")).toUtf8());
    file.write("\r\n");
    file.commit();
}

void QmlAppController::runPrecheck() {
    if (m_precheckRunning || m_precheckThread) return;
    if (m_snapshot.models.empty()) {
        m_precheckError = QString::fromUtf8("请先添加至少一个型号。");
        m_precheckProgress = QString::fromUtf8("无法开始预检");
        emit precheckStateChanged();
        return;
    }

    m_precheckRunning = true;
    m_precheckCancelling = false;
    m_precheckProgress = QString::fromUtf8("正在准备一键预检…");
    setBusyProgress(0.02);
    m_precheckError.clear();
    m_receivedResultCurrentRun = false;
    m_logLines.clear();
    emit logsChanged();
    emit precheckStateChanged();

    for (const auto& m : m_snapshot.models) {
        if (!m.packageDir.trimmed().isEmpty()) {
            CleanupPrivateModuleCopies(m.packageDir.toUtf8().toStdString());
        }
    }

    // 先创建取消标记，确保预检前自动编译阶段也可响应取消（全部在后台线程执行）。
    m_precheckCancelFlag = std::make_shared<std::atomic<bool>>(false);
    auto cancelFlag = m_precheckCancelFlag;

    const QPointer<QmlAppController> self(this);
    SessionSnapshot snapshot = m_snapshot;
    QThread* thread = QThread::create([self, snapshot, cancelFlag]() mutable {
        auto emitLog = [self, cancelFlag](const QString& text, double prog = -1.0) {
            if (!self || (cancelFlag && cancelFlag->load())) return;
            QMetaObject::invokeMethod(self.data(), [self, text, prog]() {
                if (!self || self->m_precheckCancelling) return;
                self->m_precheckProgress = text;
                if (prog >= 0.0) {
                    self->setBusyProgress(prog);
                } else if (self->m_busyProgress >= 0.0 && self->m_busyProgress < 0.95) {
                    self->setBusyProgress(qMin(0.95, self->m_busyProgress + 0.06));
                }
                self->appendLog(text);
                emit self->logsChanged();
                emit self->precheckStateChanged();
            }, Qt::QueuedConnection);
        };

        // 1. 预检前自动编译未编译且配置完整的型号（全程在后台线程，不阻塞 UI）
        int pending = 0;
        for (const auto& model : snapshot.models) {
            if (!model.lastUserHarnessDll.isEmpty() && QFileInfo::exists(model.lastUserHarnessDll))
                continue;
            if (model.packageDir.trimmed().isEmpty() || model.headerPaths.isEmpty()
                || model.userMainBody.trimmed().isEmpty())
                continue;
            ++pending;
        }
        if (pending == 0) {
            emitLog(QString::fromUtf8("所有型号对象代码均已编译，跳过编译步骤"), 0.30);
        } else {
            int compiled = 0;
            for (int i = 0; i < static_cast<int>(snapshot.models.size()); ++i) {
                if (cancelFlag && cancelFlag->load()) break;
                SessionModelSnapshot& model = snapshot.models[static_cast<size_t>(i)];
                if (!model.lastUserHarnessDll.isEmpty() && QFileInfo::exists(model.lastUserHarnessDll))
                    continue;
                if (model.packageDir.trimmed().isEmpty() || model.headerPaths.isEmpty()
                    || model.userMainBody.trimmed().isEmpty())
                    continue;
                const QString name = DisplayName(model, i);
                emitLog(QString::fromUtf8("正在编译 %1（%2/%3）…")
                            .arg(name).arg(i + 1).arg(snapshot.models.size()),
                        0.05 + 0.25 * static_cast<double>(compiled) / pending);
                const CompileResult cRes = self
                    ? self->compileSnapshotModel(model, i, cancelFlag)
                    : CompileResult{};
                if (cancelFlag && cancelFlag->load()) break;
                if (cRes.success) {
                    model.status = QString::fromUtf8("已加载");
                    model.lastUserHarnessDll = QString::fromUtf8(cRes.dllPath.c_str());
                } else {
                    model.status = QString::fromUtf8("编译失败");
                    model.lastUserHarnessDll.clear();
                }
                const QString newStatus = model.status;
                const QString newDll = model.lastUserHarnessDll;
                const QString doneText = cRes.success
                    ? QString::fromUtf8("编译成功：%1").arg(name)
                    : QString::fromUtf8("编译失败：%1").arg(name);
                ++compiled;
                const double doneProg = 0.05 + 0.25 * static_cast<double>(compiled) / pending;
                if (!self) return;
                QMetaObject::invokeMethod(self.data(), [self, i, newStatus, newDll, doneText, doneProg]() {
                    if (!self) return;
                    if (i < static_cast<int>(self->m_snapshot.models.size())) {
                        auto& target = self->m_snapshot.models[static_cast<size_t>(i)];
                        target.status = newStatus;
                        target.lastUserHarnessDll = newDll;
                    }
                    self->setBusyProgress(doneProg);
                    self->appendLog(doneText);
                    emit self->logsChanged();
                }, Qt::QueuedConnection);
            }
            if (!(cancelFlag && cancelFlag->load()) && self) {
                QMetaObject::invokeMethod(self.data(), [self, compiled]() {
                    if (!self) return;
                    self->saveSnapshot();
                    self->rebuildDashboardFromSnapshot();
                    self->appendLog(QString::fromUtf8("预检前自动编译完成：本次编译 %1 个型号").arg(compiled));
                    emit self->logsChanged();
                }, Qt::QueuedConnection);
            }
        }

        QmlPrecheckResult result;
        bool unexpectedError = false;
        if (!(cancelFlag && cancelFlag->load())) {
            try {
                result = QmlPrecheckRunner::Run(
                    snapshot, [emitLog](const QString& text) {
                        emitLog(text, -1.0);
                    },
                    [cancelFlag]() {
                        return cancelFlag && cancelFlag->load();
                    });
            } catch (const std::exception& ex) {
                unexpectedError = true;
                result.error = QString::fromUtf8("预检过程发生异常：%1").arg(QString::fromUtf8(ex.what()));
            } catch (...) {
                unexpectedError = true;
                result.error = QString::fromUtf8("预检过程发生未知异常");
            }
        }

        if (!self) return;
        const bool wasCancelled = cancelFlag && cancelFlag->load();
        QMetaObject::invokeMethod(self.data(), [self, result, wasCancelled, unexpectedError]() {
            if (!self) return;
            self->m_precheckRunning = false;
            self->m_precheckCancelling = false;
            self->setBusyProgress(-1.0);
            if (wasCancelled) {
                self->m_precheckProgress = QString::fromUtf8("预检已取消");
                emit self->precheckStateChanged();
                emit self->precheckFinished();
                return;
            }
            if (!unexpectedError) {
                self->m_resultModels = result.models;
                self->m_resultConcurrency = result.concurrency;
                self->m_resultHeaderConflicts = result.headerConflicts;
                self->m_resultMultiObject = result.multiObject;
                self->m_resultItems = EnrichResultItems(result.items);
                self->m_resultPassCount = result.passCount;
                self->m_resultWarnCount = result.warnCount;
                self->m_resultFailCount = result.failCount;
                self->m_resultPendingCount = result.pendingCount;
                self->m_resultTimestamp = result.timestamp;
                self->m_resultOverallPass = result.overallPass;
                self->m_cachedReportPath = QDir::toNativeSeparators(result.reportPath);
                self->m_receivedResultCurrentRun = !result.items.isEmpty();
            } else {
                self->m_receivedResultCurrentRun = false;
            }
            if (self->m_receivedResultCurrentRun) {
                self->m_precheckProgress = QString::fromUtf8("预检完成");
                self->m_precheckError = result.error;
                self->saveResultSnapshot();
                self->archiveCurrentReport();
                self->loadReportHistory();
            } else {
                self->m_precheckProgress = QString::fromUtf8("预检未能生成结果");
                self->m_precheckError = result.error.isEmpty()
                    ? QString::fromUtf8("本次预检没有生成结果，请检查型号配置。")
                    : result.error;
            }
            emit self->resultsChanged();
            emit self->precheckStateChanged();
            emit self->precheckFinished();
        }, Qt::QueuedConnection);
    });
    m_precheckThread = thread;
    connect(thread, &QThread::finished, this, [this, thread]() {
        if (m_precheckThread == thread) {
            m_precheckThread = nullptr;
            m_precheckCancelFlag.reset();
        }
        thread->deleteLater();
    });
    thread->start();
}

void QmlAppController::cancelPrecheck() {
    if (!m_precheckRunning) return;
    if (m_precheckCancelFlag) {
        m_precheckCancelFlag->store(true);
    }
    m_precheckCancelling = true;
    m_precheckProgress = QString::fromUtf8("正在取消预检…");
    emit precheckStateChanged();
}

void QmlAppController::cancelCurrentTask() {
    if (m_precheckRunning) {
        cancelPrecheck();
        return;
    }
    if (m_compileBusy && m_compileCancelFlag) {
        m_compileCancelFlag->store(true);
        m_configurationMessage = QString::fromUtf8("正在取消编译…");
        emit modelDetailsChanged();
        return;
    }
    if (m_specialtyBusy && m_specialtyCancelFlag) {
        m_specialtyCancelFlag->store(true);
        m_specialtyMessage = QString::fromUtf8("正在取消专项测试…");
        emit specialtyChanged();
    }
}

void QmlAppController::openReport() {
    if (!m_cachedReportPath.isEmpty() && QFileInfo::exists(m_cachedReportPath)) {
        QDesktopServices::openUrl(QUrl::fromLocalFile(m_cachedReportPath));
        return;
    }
    m_precheckError = QString::fromUtf8("尚无可打开的预检报告，请先执行一键预检。");
    emit precheckStateChanged();
}

void QmlAppController::exportReport() {
    if (m_cachedReportPath.isEmpty() || !QFileInfo::exists(m_cachedReportPath)) {
        m_precheckError = QString::fromUtf8("尚无可导出的预检报告，请先执行一键预检。");
        emit precheckStateChanged();
        return;
    }
    QString selectedFilter;
    const QString target = QFileDialog::getSaveFileName(
        nullptr, QString::fromUtf8("导出预检报告"),
        QStringLiteral("Precheck_Report.html"),
        QString::fromUtf8("HTML 报告 (*.html);;PDF 报告 (*.pdf)"),
        &selectedFilter);
    if (target.isEmpty()) return;

    QFile source(m_cachedReportPath);
    if (!source.open(QIODevice::ReadOnly)) {
        m_precheckError = QString::fromUtf8("无法读取当前报告文件：%1").arg(m_cachedReportPath);
        emit precheckStateChanged();
        return;
    }
    const QByteArray htmlBytes = source.readAll();

    QString finalPath = target;
    if (selectedFilter.contains(QStringLiteral("*.pdf"))
        && !finalPath.endsWith(QStringLiteral(".pdf"), Qt::CaseInsensitive)) {
        finalPath += QStringLiteral(".pdf");
    } else if (selectedFilter.contains(QStringLiteral("*.html"))
               && !finalPath.endsWith(QStringLiteral(".html"), Qt::CaseInsensitive)
               && !finalPath.endsWith(QStringLiteral(".htm"), Qt::CaseInsensitive)) {
        finalPath += QStringLiteral(".html");
    }

    if (finalPath.endsWith(QStringLiteral(".pdf"), Qt::CaseInsensitive)) {
        if (!ReportGenerator::ExportHtmlToPdf(htmlBytes.toStdString(), finalPath.toUtf8().toStdString())) {
            m_precheckError = QString::fromUtf8("导出 PDF 报告失败，请确认目标文件未被占用且目录可写。");
            emit precheckStateChanged();
        }
    } else {
        QSaveFile destination(finalPath);
        if (!destination.open(QIODevice::WriteOnly)
            || destination.write(htmlBytes) != htmlBytes.size()
            || !destination.commit()) {
            destination.cancelWriting();
            m_precheckError = QString::fromUtf8("导出 HTML 报告失败：%1").arg(destination.errorString());
            emit precheckStateChanged();
        }
    }
}
