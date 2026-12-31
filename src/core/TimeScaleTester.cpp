#include "TimeScaleTester.h"
#include "FunctionalVerifier.h"
#include "UserCodeHarness.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <sstream>

namespace {

std::string FormatMultiplier(double m) {
    std::ostringstream ss;
    ss << m;
    return ss.str();
}

} // namespace

std::vector<double> TimeScaleTester::ParseMultipliers(const std::string& csv) {
    std::vector<double> out;
    size_t i = 0;
    const size_t n = csv.size();
    while (i < n) {
        while (i < n && (csv[i] == ',' || csv[i] == ';' || csv[i] == ' '
                         || csv[i] == '\t' || csv[i] == '\r' || csv[i] == '\n')) {
            ++i;
        }
        if (i >= n) break;
        const size_t start = i;
        while (i < n && csv[i] != ',' && csv[i] != ';' && csv[i] != ' '
               && csv[i] != '\t' && csv[i] != '\r' && csv[i] != '\n') {
            ++i;
        }
        std::string token = csv.substr(start, i - start);
        if (!token.empty() && (token.back() == 'x' || token.back() == 'X')) {
            token.pop_back();
        }
        if (token.empty()) continue;
        char* endPtr = nullptr;
        const double val = std::strtod(token.c_str(), &endPtr);
        if (endPtr && *endPtr == '\0' && std::isfinite(val) && val >= 0.1 && val <= 1000.0) {
            bool dup = false;
            for (double existing : out) {
                if (std::abs(existing - val) < 1e-9) {
                    dup = true;
                    break;
                }
            }
            if (!dup) out.push_back(val);
        }
    }
    if (out.empty()) {
        return { 1.0, 5.0, 10.0, 20.0, 50.0 };
    }
    std::sort(out.begin(), out.end());
    return out;
}

TimeScaleTestReport TimeScaleTester::Run(UserCodeHarness& harness,
                                         double baseDt,
                                         int stepCount,
                                         const std::vector<double>& multipliers,
                                         uint32_t randomSeed,
                                         std::shared_ptr<std::atomic<bool>> cancelFlag) {
    TimeScaleTestReport report;
    report.baseDt = (std::isfinite(baseDt) && baseDt > 0.0) ? baseDt : 0.02;
    report.stepCount = stepCount > 0 ? stepCount : 100;

    if (!harness.IsLoaded()) {
        report.verdict = "FAIL";
        report.summary = "Harness 未编译/未加载，请先在「型号与代码」页完成编译";
        report.logMessages.push_back("FAIL: " + report.summary);
        return report;
    }

    const std::vector<double> effectiveMultipliers = multipliers.empty()
        ? std::vector<double>{ 1.0, 5.0, 10.0, 20.0, 50.0 }
        : multipliers;

    struct StepParamsGuard {
        UserCodeHarness* h;
        int origSteps;
        double origDt;
        ~StepParamsGuard() { h->SetStepParams(origSteps, origDt); }
    } paramsGuard{ &harness, harness.StepCount(), harness.StepDt() };

    const RandomValueBlob blob = harness.Sample(randomSeed);
    report.logMessages.push_back("INFO: 倍速调度稳定性测试开始 — 基准步长 dt="
                                 + FormatMultiplier(report.baseDt)
                                 + " s，步数=" + std::to_string(report.stepCount)
                                 + "，倍率数=" + std::to_string(effectiveMultipliers.size()));

    for (double m : effectiveMultipliers) {
        if (cancelFlag && cancelFlag->load()) {
            report.cancelled = true;
            report.logMessages.push_back("WARN: 收到取消请求，提前结束倍速稳定性测试");
            break;
        }

        TimeScaleStepResult item;
        item.multiplier = m;
        item.effectiveDt = report.baseDt * m;
        harness.SetStepParams(report.stepCount, item.effectiveDt);

        struct CaptureGuard {
            UserCodeHarness* h;
            bool enabled = false;
            ~CaptureGuard() {
                if (enabled) h->SetTrajectoryCapture(false);
            }
        } captureGuard{ &harness, false };
        captureGuard.enabled = harness.SetTrajectoryCapture(true);

        int rc = 0;
        bool seh = false;
        std::string err;
        const auto t0 = std::chrono::high_resolution_clock::now();
        const bool ok = harness.RunOnce(blob, &rc, &seh, err);
        const auto t1 = std::chrono::high_resolution_clock::now();
        item.elapsedMs = std::chrono::duration<double, std::milli>(t1 - t0).count();
        item.returnCode = rc;
        item.sehOccurred = seh;

        std::vector<TrajectorySample> samples;
        if (ok && !seh && captureGuard.enabled) {
            harness.FetchTrajectory(samples);
        }
        if (captureGuard.enabled) {
            harness.SetTrajectoryCapture(false);
            captureGuard.enabled = false;
        }

        if (!ok || seh) {
            item.verdict = "FAIL";
            item.passed = false;
            item.detail = err.empty() ? "执行过程中发生 SEH 硬件异常" : err;
            ++report.failedCount;
        } else if (rc != 0) {
            item.verdict = "FAIL";
            item.passed = false;
            item.detail = "返回非 0 错误码: " + std::to_string(rc);
            ++report.failedCount;
        } else if (samples.empty()) {
            item.verdict = "WARNING";
            item.passed = false;
            item.detail = "未采集到轨迹点";
            ++report.warnCount;
        } else {
            item.pointCount = static_cast<int>(samples.size());
            std::vector<WeaponModelOutput> history;
            history.reserve(samples.size());
            for (size_t i = 0; i < samples.size(); ++i) {
                WeaponModelOutput out{};
                out.sim_time = static_cast<double>(i) * item.effectiveDt;
                out.lat = samples[i].lat;
                out.lon = samples[i].lon;
                history.push_back(out);
            }
            const TrajectoryVerificationReport verify = FunctionalVerifier::VerifyTrajectory(history);
            item.nanOrInfCount = verify.nanOrInfCount;
            item.outOfBoundsCount = verify.outOfBoundsCount;
            item.positionJumpCount = verify.positionJumpCount;

            if (item.nanOrInfCount > 0 || item.outOfBoundsCount > 0) {
                item.verdict = "FAIL";
                item.passed = false;
                item.detail = "数值发散或经纬度越界（NaN/Inf="
                    + std::to_string(item.nanOrInfCount)
                    + ", 越界=" + std::to_string(item.outOfBoundsCount) + "）";
                ++report.failedCount;
            } else if (item.positionJumpCount > 0) {
                item.verdict = "WARNING";
                item.passed = false;
                item.detail = "存在位置跳变（" + std::to_string(item.positionJumpCount) + " 处）";
                ++report.warnCount;
            } else {
                item.verdict = "PASS";
                item.passed = true;
                item.detail = "倍速推演稳定";
                ++report.passedCount;
            }
        }

        report.logMessages.push_back(item.verdict + ": " + FormatMultiplier(m)
                                     + "x (dt=" + FormatMultiplier(item.effectiveDt)
                                     + "s) pts=" + std::to_string(item.pointCount)
                                     + " rc=" + std::to_string(item.returnCode)
                                     + " — " + item.detail);
        report.items.push_back(std::move(item));
    }

    if (report.cancelled && report.items.empty()) {
        report.verdict = "CANCELLED";
        report.summary = "倍速稳定性测试已取消";
    } else if (report.failedCount > 0) {
        report.verdict = "FAIL";
        report.summary = "倍速测试未通过：通过 " + std::to_string(report.passedCount)
            + "，警告 " + std::to_string(report.warnCount)
            + "，失败 " + std::to_string(report.failedCount);
    } else if (report.warnCount > 0 || report.cancelled) {
        report.verdict = "WARNING";
        report.summary = (report.cancelled ? "倍速测试中途取消：通过 " : "倍速测试存在警告：通过 ")
            + std::to_string(report.passedCount)
            + "，警告 " + std::to_string(report.warnCount);
    } else {
        report.verdict = "PASS";
        report.summary = "全部 " + std::to_string(report.passedCount) + " 档倍速推演稳定";
    }
    return report;
}
