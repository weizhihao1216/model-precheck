#include "PeAnalyzer.h"
#include "../utils/SehHelper.h"
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <fstream>
#include <algorithm>
#include <cctype>
#include <iostream>
#include <limits>
#include <sstream>


static std::string WideToUtf8(const std::wstring& wide) {
    if (wide.empty()) return std::string();
    const int n = WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, nullptr, 0, nullptr, nullptr);
    if (n <= 1) return std::string();
    std::string utf8(static_cast<size_t>(n - 1), '\0');
    WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, &utf8[0], n, nullptr, nullptr);
    return utf8;
}

static DWORD RvaToFileOffset(DWORD rva, PIMAGE_SECTION_HEADER pSectionHeader, WORD numberOfSections) {
    for (WORD i = 0; i < numberOfSections; ++i) {
        DWORD vAddr = pSectionHeader[i].VirtualAddress;
        DWORD vSize = pSectionHeader[i].Misc.VirtualSize;
        if (vSize == 0) vSize = pSectionHeader[i].SizeOfRawData;

        if (rva >= vAddr) {
            const DWORD delta = rva - vAddr;
            if (delta < vSize && delta < pSectionHeader[i].SizeOfRawData
                && pSectionHeader[i].PointerToRawData <= (std::numeric_limits<DWORD>::max)() - delta) {
                return pSectionHeader[i].PointerToRawData + delta;
            }
        }
    }
    return 0;
}

PeAnalysisReport PeAnalyzer::AnalyzeDll(const std::string& dllPath,
                                       const std::vector<std::string>& extraSearchPaths,
                                       const std::vector<std::string>& requiredExports) {
    PeAnalysisReport report;
    report.filePath = dllPath;
    report.is64Bit = false;
    report.isArchMatch = false;
    report.missingDependencyCount = 0;
    report.missingExportCount = 0;
    report.overallPass = false;
    report.architecture = "Unknown";
    report.crtLinkage = "Unknown";

    // Extract target directory from DLL path
    std::string targetDir = "";
    size_t lastSlash = dllPath.find_last_of("\\/");
    if (lastSlash != std::string::npos) {
        targetDir = dllPath.substr(0, lastSlash);
    }

    const std::wstring wDllPath = Utf8ToWidePath(dllPath);
    std::ifstream file(wDllPath.c_str(), std::ios::binary | std::ios::ate);
    if (!file.is_open()) {
        file.open(dllPath.c_str(), std::ios::binary | std::ios::ate);
    }
    if (!file.is_open()) {
        report.logMessages.push_back("ERROR: Failed to open DLL file for PE static analysis: " + dllPath);
        return report;
    }

    const std::streamsize fileSizeSigned = file.tellg();
    file.seekg(0, std::ios::beg);
    if (fileSizeSigned <= 0 || fileSizeSigned > static_cast<std::streamsize>(512 * 1024 * 1024)) {
        report.logMessages.push_back("ERROR: Invalid or oversized DLL file size for PE analysis.");
        return report;
    }
    const size_t fileSize = static_cast<size_t>(fileSizeSigned);

    std::vector<char> buffer;
    try {
        buffer.resize(fileSize);
    } catch (...) {
        report.logMessages.push_back("ERROR: Out of memory allocating PE read buffer.");
        return report;
    }
    if (!file.read(buffer.data(), static_cast<std::streamsize>(fileSize))) {
        report.logMessages.push_back("ERROR: Failed to read binary content from DLL.");
        return report;
    }

    if (fileSize < sizeof(IMAGE_DOS_HEADER)) {
        report.logMessages.push_back("ERROR: Invalid PE file (smaller than DOS header).");
        return report;
    }

    BYTE* pBase = reinterpret_cast<BYTE*>(buffer.data());
    PIMAGE_DOS_HEADER pDosHeader = reinterpret_cast<PIMAGE_DOS_HEADER>(pBase);

    if (pDosHeader->e_magic != IMAGE_DOS_SIGNATURE) {
        report.logMessages.push_back("ERROR: Invalid PE header (DOS signature 'MZ' missing).");
        return report;
    }

    if (pDosHeader->e_lfanew < 0 || pDosHeader->e_lfanew + sizeof(IMAGE_NT_HEADERS32) > static_cast<size_t>(fileSize)) {
        report.logMessages.push_back("ERROR: Invalid e_lfanew header offset.");
        return report;
    }

    DWORD dwNtHeaderOffset = pDosHeader->e_lfanew;
    PIMAGE_NT_HEADERS32 pNtHeaders32 = reinterpret_cast<PIMAGE_NT_HEADERS32>(pBase + dwNtHeaderOffset);

    if (pNtHeaders32->Signature != IMAGE_NT_SIGNATURE) {
        report.logMessages.push_back("ERROR: Invalid PE signature 'PE\\0\\0'.");
        return report;
    }

    WORD machine = pNtHeaders32->FileHeader.Machine;
    PIMAGE_SECTION_HEADER pSectionHeader = nullptr;
    WORD numberOfSections = pNtHeaders32->FileHeader.NumberOfSections;
    IMAGE_DATA_DIRECTORY importDataDir = { 0, 0 };
    IMAGE_DATA_DIRECTORY exportDataDir = { 0, 0 };

    if (machine == IMAGE_FILE_MACHINE_AMD64) {
        if (dwNtHeaderOffset + sizeof(IMAGE_NT_HEADERS64) > fileSize) {
            report.logMessages.push_back("ERROR: Truncated PE64 NT headers.");
            return report;
        }
        report.architecture = "x64 (AMD64)";
        report.is64Bit = true;
        PIMAGE_NT_HEADERS64 pNtHeaders64 = reinterpret_cast<PIMAGE_NT_HEADERS64>(pBase + dwNtHeaderOffset);
        pSectionHeader = IMAGE_FIRST_SECTION(pNtHeaders64);
        importDataDir = pNtHeaders64->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
        exportDataDir = pNtHeaders64->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_EXPORT];
    } else if (machine == IMAGE_FILE_MACHINE_I386) {
        report.architecture = "x86 (i386)";
        report.is64Bit = false;
        pSectionHeader = IMAGE_FIRST_SECTION(pNtHeaders32);
        importDataDir = pNtHeaders32->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
        exportDataDir = pNtHeaders32->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_EXPORT];
    } else {
        report.architecture = "Unsupported Architecture";
        report.logMessages.push_back("ERROR: Unsupported CPU Machine type: " + std::to_string(machine));
        return report;
    }

    // Validate section header array fits within the buffered PE file
    if (pSectionHeader) {
        const size_t secOffset = static_cast<size_t>(reinterpret_cast<BYTE*>(pSectionHeader) - pBase);
        if (secOffset > fileSize
            || static_cast<size_t>(numberOfSections) * sizeof(IMAGE_SECTION_HEADER) > fileSize - secOffset) {
            report.logMessages.push_back("ERROR: PE section header table extends beyond end of file.");
            return report;
        }
    }

    // Check host process architecture (this application is 64-bit)
#if defined(_WIN64)
    report.isArchMatch = report.is64Bit;
#else
    report.isArchMatch = !report.is64Bit;
#endif

    if (!report.isArchMatch) {
        report.logMessages.push_back("WARNING: Architecture mismatch! Validator is 64-bit, but DLL is " + report.architecture);
    } else {
        report.logMessages.push_back("INFO: Binary architecture matches host process (" + report.architecture + ").");
    }

    // --- Parse Imports & CRT Linkage ---
    bool hasCrtDll = false;
    bool looksDebugCrt = false;
    std::string detectedCrt = "";

    auto readCString = [&](DWORD fileOffset) -> std::string {
        if (fileOffset == 0 || fileOffset >= static_cast<size_t>(fileSize)) return {};
        const char* begin = reinterpret_cast<const char*>(pBase + fileOffset);
        const size_t maxLen = static_cast<size_t>(fileSize) - static_cast<size_t>(fileOffset);
        size_t len = 0;
        while (len < maxLen && begin[len] != '\0') ++len;
        if (len == maxLen) return {}; // not null-terminated within file
        return std::string(begin, len);
    };

    if (importDataDir.VirtualAddress != 0 && importDataDir.Size != 0 && pSectionHeader) {
        DWORD importOffset = RvaToFileOffset(importDataDir.VirtualAddress, pSectionHeader, numberOfSections);
        if (importOffset != 0
            && importOffset + sizeof(IMAGE_IMPORT_DESCRIPTOR) <= static_cast<size_t>(fileSize)) {
            const size_t importEnd = (std::min)(
                static_cast<size_t>(fileSize),
                static_cast<size_t>(importOffset) + static_cast<size_t>(importDataDir.Size));
            size_t descOffset = importOffset;
            while (descOffset + sizeof(IMAGE_IMPORT_DESCRIPTOR) <= importEnd) {
                PIMAGE_IMPORT_DESCRIPTOR pImportDesc =
                    reinterpret_cast<PIMAGE_IMPORT_DESCRIPTOR>(pBase + descOffset);
                if (pImportDesc->Name == 0) break;

                DWORD nameOffset = RvaToFileOffset(pImportDesc->Name, pSectionHeader, numberOfSections);
                const std::string dllName = readCString(nameOffset);
                if (!dllName.empty()) {
                    ImportedDllInfo info;
                    info.name = dllName;
                    info.found = ResolveDllLocation(dllName, targetDir, extraSearchPaths, info.resolvedPath);

                    if (!info.found) {
                        report.missingDependencyCount++;
                    }

                    std::string upperDllName = dllName;
                    std::transform(upperDllName.begin(), upperDllName.end(), upperDllName.begin(),
                                   [](unsigned char c) { return static_cast<char>(std::toupper(c)); });
                    if (upperDllName.find("VCRUNTIME") != std::string::npos ||
                        upperDllName.find("MSVCP") != std::string::npos ||
                        upperDllName.find("MSVCR") != std::string::npos ||
                        upperDllName.find("UCRTBASE") != std::string::npos) {
                        hasCrtDll = true;
                        if (detectedCrt.empty()) detectedCrt = dllName;
                        else detectedCrt += ", " + dllName;
                        if (upperDllName.find("UCRTBASED") != std::string::npos
                            || (upperDllName.size() > 5
                                && upperDllName.compare(upperDllName.size() - 5, 5, "D.DLL") == 0)) {
                            looksDebugCrt = true;
                        }
                    }

                    report.importedDlls.push_back(info);
                }
                descOffset += sizeof(IMAGE_IMPORT_DESCRIPTOR);
            }
        }
    }

    report.isDebugCrt = looksDebugCrt;
    report.isStaticCrt = !hasCrtDll;
    if (hasCrtDll) {
        report.crtLinkage = looksDebugCrt
            ? ("Dynamic Debug CRT (/MDd) [" + detectedCrt + "]")
            : ("Dynamic Release CRT (/MD) [" + detectedCrt + "]");
    } else {
        report.crtLinkage = "Static CRT (/MT or /MTd) or No CRT dependency";
    }
    report.logMessages.push_back("INFO: CRT Linkage identified as: " + report.crtLinkage);
    if (looksDebugCrt) {
        report.logMessages.push_back(
            "INFO: 该 DLL 依赖 Debug 运行库（*d.dll），属于 Debug 构建产物");
    }

    // Parse Export Table
    std::vector<std::string> exportedNames;
    if (exportDataDir.VirtualAddress != 0 && exportDataDir.Size != 0 && pSectionHeader) {
        DWORD exportOffset = RvaToFileOffset(exportDataDir.VirtualAddress, pSectionHeader, numberOfSections);
        if (exportOffset != 0 && exportOffset + sizeof(IMAGE_EXPORT_DIRECTORY) <= static_cast<size_t>(fileSize)) {
            PIMAGE_EXPORT_DIRECTORY pExportDir = reinterpret_cast<PIMAGE_EXPORT_DIRECTORY>(pBase + exportOffset);
            DWORD namesOffset = RvaToFileOffset(pExportDir->AddressOfNames, pSectionHeader, numberOfSections);
            DWORD ordinalsOffset = RvaToFileOffset(pExportDir->AddressOfNameOrdinals, pSectionHeader, numberOfSections);
            DWORD functionsOffset = RvaToFileOffset(pExportDir->AddressOfFunctions, pSectionHeader, numberOfSections);

            const DWORD nameCount = pExportDir->NumberOfNames;
            const DWORD funcCount = pExportDir->NumberOfFunctions;
            // Guard against corrupt PE claiming huge NumberOfNames.
            constexpr DWORD kMaxExportNames = 100000;
            if (namesOffset != 0 && ordinalsOffset != 0 && nameCount > 0 && nameCount <= kMaxExportNames
                && namesOffset + nameCount * sizeof(DWORD) <= static_cast<size_t>(fileSize)
                && ordinalsOffset + nameCount * sizeof(WORD) <= static_cast<size_t>(fileSize)) {
                DWORD* pNames = reinterpret_cast<DWORD*>(pBase + namesOffset);
                WORD* pOrdinals = reinterpret_cast<WORD*>(pBase + ordinalsOffset);
                DWORD* pFunctions = (functionsOffset != 0
                                     && funcCount > 0 && funcCount <= kMaxExportNames
                                     && functionsOffset + static_cast<size_t>(funcCount) * sizeof(DWORD) <= fileSize)
                    ? reinterpret_cast<DWORD*>(pBase + functionsOffset)
                    : nullptr;

                for (DWORD i = 0; i < nameCount; ++i) {
                    DWORD nameStrOffset = RvaToFileOffset(pNames[i], pSectionHeader, numberOfSections);
                    const std::string expName = readCString(nameStrOffset);
                    if (expName.empty()) continue;

                    ExportedSymbolInfo symInfo;
                    symInfo.name = expName;
                    symInfo.ordinal = pExportDir->Base + pOrdinals[i];
                    symInfo.rva = (pFunctions && pOrdinals[i] < funcCount) ? pFunctions[pOrdinals[i]] : 0;
                    symInfo.isRequiredInterface = false;

                    for (const auto& req : requiredExports) {
                        if (expName == req) {
                            symInfo.isRequiredInterface = true;
                            break;
                        }
                    }

                    exportedNames.push_back(expName);
                    report.exportedSymbols.push_back(symInfo);
                }
            }
        }
    }

    report.logMessages.push_back("INFO: 导出函数符号解析完成，共包含 " + std::to_string(report.exportedSymbols.size()) + " 个导出符号。");

    if (!requiredExports.empty()) {
        for (const auto& req : requiredExports) {
            if (req.empty()) continue;
            if (std::find(exportedNames.begin(), exportedNames.end(), req) == exportedNames.end()) {
                report.missingExportCount++;
                report.logMessages.push_back("ERROR: Missing required export symbol: " + req);
            }
        }
    }

    // PE Pass condition depends on architecture match, zero missing dependencies, and zero missing required exports
    report.overallPass = (report.isArchMatch && report.missingDependencyCount == 0 && report.missingExportCount == 0);
    return report;
}

bool PeAnalyzer::IsApiSetDll(const std::string& dllName) {
    std::string lower = dllName;
    std::transform(lower.begin(), lower.end(), lower.begin(),
                   [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return lower.compare(0, 11, "api-ms-win-") == 0
        || lower.compare(0, 11, "ext-ms-win-") == 0;
}

bool PeAnalyzer::ResolveDllLocation(const std::string& dllName,
                                   const std::string& targetDllDir,
                                   const std::vector<std::string>& extraSearchPaths,
                                   std::string& outPath) {
    if (IsApiSetDll(dllName)) {
        outPath = "Windows ApiSet (Virtual)";
        return true;
    }
    const std::wstring wDllName = Utf8ToWidePath(dllName);
    // 1. Check target DLL directory
    if (!targetDllDir.empty()) {
        std::string path1 = targetDllDir + "\\" + dllName;
        std::wstring wPath1 = Utf8ToWidePath(path1);
        if (GetFileAttributesW(wPath1.c_str()) != INVALID_FILE_ATTRIBUTES) {
            outPath = path1;
            return true;
        }
    }

    // 2. Check Extra search paths
    for (const auto& dir : extraSearchPaths) {
        if (dir.empty()) continue;
        std::string pathExtra = dir + "\\" + dllName;
        std::wstring wPathExtra = Utf8ToWidePath(pathExtra);
        if (GetFileAttributesW(wPathExtra.c_str()) != INVALID_FILE_ATTRIBUTES) {
            outPath = pathExtra;
            return true;
        }
    }

    // 3. Check System32 / SysWOW64
    wchar_t sysDir[MAX_PATH];
    if (GetSystemDirectoryW(sysDir, MAX_PATH) > 0) {
        std::wstring wPathSys = std::wstring(sysDir) + L"\\" + wDllName;
        if (GetFileAttributesW(wPathSys.c_str()) != INVALID_FILE_ATTRIBUTES) {
            outPath = WideToUtf8(wPathSys);
            return true;
        }
    }

    // 4. Use SearchPathW API
    wchar_t searchBuf[MAX_PATH];
    LPWSTR pFilePart;
    if (SearchPathW(NULL, wDllName.c_str(), L".dll", MAX_PATH, searchBuf, &pFilePart) > 0) {
        outPath = WideToUtf8(searchBuf);
        return true;
    }

    outPath = "MISSING";
    return false;
}
