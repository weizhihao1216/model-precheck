#ifndef TIME_SCALE_TESTER_H
#define TIME_SCALE_TESTER_H

#include <atomic>
#include <cstdint>
#include <memory>
#include <string>
#include <vector>

class UserCodeHarness;

struct TimeScaleStepResult {
    double multiplier = 1.0;
    double effectiveDt = 0.02;
    int returnCode = 0;
    bool sehOccurred = false;
    double elapsedMs = 0.0;
    int pointCount = 0;
    int nanOrInfCount = 0;
    int outOfBoundsCount = 0;
    int positionJumpCount = 0;
    bool passed = false;
    std::string verdict; // PASS / WARNING / FAIL
    std::string detail;
};

struct TimeScaleTestReport {
    double baseDt = 0.02;
    int stepCount = 100;
    int passedCount = 0;
    int warnCount = 0;
    int failedCount = 0;
    bool cancelled = false;
    std::string verdict; // PASS / WARNING / FAIL / CANCELLED
    std::string summary;
    std::vector<TimeScaleStepResult> items;
    std::vector<std::string> logMessages;
};

class TimeScaleTester {
public:
    static std::vector<double> ParseMultipliers(const std::string& csv);

    static TimeScaleTestReport Run(UserCodeHarness& harness,
                                   double baseDt,
                                   int stepCount,
                                   const std::vector<double>& multipliers,
                                   uint32_t randomSeed = 1,
                                   std::shared_ptr<std::atomic<bool>> cancelFlag = nullptr);
};

#endif // TIME_SCALE_TESTER_H
