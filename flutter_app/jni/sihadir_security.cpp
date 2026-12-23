// libsihadir-security.so — native anti-tamper / anti-reverse-engineering
// untuk SIHADIR (Android).
//
// Simbol JNI diekspor dan dipanggil dari
// com.example.sihadir_mobile.MainActivity
// (System.loadLibrary("sihadir-security")). Semua pemeriksaan kembali
// JNI_TRUE saat ancaman terdeteksi. Panggilan yang gagal (mis. API Android
// lama) dikembalikan sebagai JNI_FALSE sehingga pemeriksaan Kotlin-only
// tetap menjadi cadangan; native library tidak boleh membuat aplikasi crash.

#include <jni.h>
#include <sys/ptrace.h>
#include <android/log.h>

#include <cstdlib>
#include <fstream>
#include <string>

#ifndef LOG_TAG
#define LOG_TAG "sihadir-security"
#endif
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

namespace {

// SHA-256 sidik jari sertifikat signing release (lowercase, tanpa titik dua).
// Diisi tim setelah `keytool -list -v` (lihat build_release.bat/.ps1).
// Kosong = pemeriksaan tanda tangan native dilewati (belum dikonfigurasi).
const char* kExpectedSignatureHash = "";

std::string toLowerHex(const unsigned char* data, size_t len) {
    static const char hex[] = "0123456789abcdef";
    std::string out;
    out.reserve(len * 2);
    for (size_t i = 0; i < len; ++i) {
        out.push_back(hex[data[i] >> 4]);
        out.push_back(hex[data[i] & 0x0F]);
    }
    return out;
}

bool fileContains(const char* path, const char* needle) {
    std::ifstream f(path);
    if (!f.is_open()) return false;
    std::string line;
    while (std::getline(f, line)) {
        if (line.find(needle) != std::string::npos) return true;
    }
    return false;
}

bool tracerPidNonzero() {
    std::ifstream f("/proc/self/status");
    if (!f.is_open()) return false;
    std::string line;
    while (std::getline(f, line)) {
        if (line.compare(0, 10, "TracerPid:") == 0) {
            const char* p = line.c_str() + 10;
            while (*p == ' ' || *p == '\t') ++p;
            return strtol(p, nullptr, 10) != 0;
        }
    }
    return false;
}

}  // namespace

// ---------------------------------------------------------------------------
// nativeCheckDebugger — deteksi debugger melalui ptrace + /proc/self/status
// ---------------------------------------------------------------------------
extern "C" JNIEXPORT jboolean JNICALL
Java_com_example_sihadir_1mobile_MainActivity_nativeCheckDebugger(JNIEnv* /*env*/, jobject /*thiz*/) {
    // PTRACE_TRACEME pada proses sendiri gagal (EPERM) saat proses sudah
    // di-trace oleh proses lain (debugger).
    if (ptrace(PTRACE_TRACEME, 0, nullptr, 0) != 0) {
        LOGI("debugger terdeteksi (ptrace TRACEME gagal)");
        return JNI_TRUE;
    }
    // Lepas diri agar tidak menghambat peluncuran normal.
    ptrace(PTRACE_DETACH, 0, nullptr, 0);

    // TracerPid != 0 dalam /proc/self.status berarti proses di-trace.
    if (tracerPidNonzero()) {
        LOGI("debugger terdeteksi (TracerPid != 0)");
        return JNI_TRUE;
    }

    return JNI_FALSE;
}

// ---------------------------------------------------------------------------
// nativeCheckFrida — deteksi Frida gadget/server di alamat proses
// ---------------------------------------------------------------------------
extern "C" JNIEXPORT jboolean JNICALL
Java_com_example_sihadir_1mobile_MainActivity_nativeCheckFrida(JNIEnv* /*env*/, jobject /*thiz*/) {
    // Frida memuat frida-gadget.so / frida server ke alamat proses
    // (terlihat di /proc/self/maps).
    if (fileContains("/proc/self/maps", "frida") ||
        fileContains("/proc/self/maps", "gadget")) {
        LOGI("frida terdeteksi di /proc/self/maps");
        return JNI_TRUE;
    }

    return JNI_FALSE;
}

// ---------------------------------------------------------------------------
// nativeCheckRoot — deteksi binary su di path standar
// ---------------------------------------------------------------------------
extern "C" JNIEXPORT jboolean JNICALL
Java_com_example_sihadir_1mobile_MainActivity_nativeCheckRoot(JNIEnv* /*env*/, jobject /*thiz*/) {
    const char* const kSuPaths[] = {
        "/system/bin/su",
        "/system/xbin/su",
        "/sbin/su",
        "/system/sbin/su",
        "/data/local/xbin/su",
        "/data/local/bin/su",
        "/system/sd/xbin/su",
        "/system/bin/failsafe/su",
        "/data/local/su",
        "/su/bin/su",
    };
    for (const char* path : kSuPaths) {
        if (std::ifstream(path).good()) {
            LOGI("binary su ditemukan: %s", path);
            return JNI_TRUE;
        }
    }

    return JNI_FALSE;
}

// ---------------------------------------------------------------------------
// nativeVerifySignature — verifikasi sidik jari tanda tangan APK
// ---------------------------------------------------------------------------
extern "C" JNIEXPORT jboolean JNICALL
Java_com_example_sihadir_1mobile_MainActivity_nativeVerifySignature(JNIEnv* env, jobject thiz) {
    // Belum dikonfigurasi: terima semua build (tim masih menyiapkan keystore).
    if (kExpectedSignatureHash == nullptr || kExpectedSignatureHash[0] == '\0') {
        return JNI_TRUE;
    }

    jclass contextCls = env->FindClass("android/content/Context");
    jmethodID getPackageManager = env->GetMethodID(contextCls, "getPackageManager",
            "()Landroid/content/pm/PackageManager;");
    jmethodID getPackageName = env->GetMethodID(contextCls, "getPackageName",
            "()Ljava/lang/String;");
    jobject pm = env->CallObjectMethod(thiz, getPackageManager);
    jstring pkgName = (jstring)env->CallObjectMethod(thiz, getPackageName);
    if (env->ExceptionCheck() || pm == nullptr || pkgName == nullptr) {
        env->ExceptionClear();
        return JNI_FALSE;
    }

    jclass pmCls = env->FindClass("android/content/pm/PackageManager");
    jmethodID getPackageInfo = env->GetMethodID(pmCls, "getPackageInfo",
            "(Ljava/lang/String;I)Landroid/content/pm/PackageInfo;");
    const jint kGetSigningCertificates = 0x00400000; // API 28+
    const jint kGetSignatures = 0x00000004;          // deprecated, API 1+

    // Coba GET_SIGNING_CERTIFICATES dulu, fallback ke GET_SIGNATURES pada API lama.
    jobject pkgInfo = nullptr;
    for (int i = 0; i < 2 && pkgInfo == nullptr; ++i) {
        const jint flags = (i == 0) ? kGetSigningCertificates : kGetSignatures;
        env->ExceptionClear();
        pkgInfo = env->CallObjectMethod(pm, getPackageInfo, pkgName, flags);
        if (env->ExceptionCheck()) {
            env->ExceptionClear();
            pkgInfo = nullptr;
        }
    }
    if (pkgInfo == nullptr) return JNI_FALSE;

    jclass pkgInfoCls = env->FindClass("android/content/pm/PackageInfo");

    // Tanda tangan: signingInfo.getApkContentsSigners() (API 28+), fallback
    // ke PackageInfo.signatures (deprecated, API 1+).
    jobjectArray signers = nullptr;
    jfieldID signingInfoField = env->GetFieldID(pkgInfoCls, "signingInfo",
            "Landroid/content/pm/SigningInfo;");
    jobject signingInfo = env->GetObjectField(pkgInfo, signingInfoField);
    if (signingInfo != nullptr && !env->ExceptionCheck()) {
        jclass siCls = env->FindClass("android/content/pm/SigningInfo");
        jmethodID getSigners = env->GetMethodID(siCls, "getApkContentsSigners",
                "()[Landroid/content/pm/Signature;");
        signers = (jobjectArray)env->CallObjectMethod(signingInfo, getSigners);
    }
    env->ExceptionClear();
    if (signers == nullptr) {
        jfieldID signaturesField = env->GetFieldID(pkgInfoCls, "signatures",
                "[Landroid/content/pm/Signature;");
        signers = (jobjectArray)env->GetObjectField(pkgInfo, signaturesField);
        env->ExceptionClear();
    }
    if (signers == nullptr) return JNI_FALSE;

    jsize n = env->GetArrayLength(signers);
    if (n == 0) return JNI_FALSE;

    jclass signatureCls = env->FindClass("android/content/pm/Signature");
    jmethodID toByteArray = env->GetMethodID(signatureCls, "toByteArray", "()[B");
    jclass stringCls = env->FindClass("java/lang/String");
    jmethodID equals = env->GetMethodID(stringCls, "equals", "(Ljava/lang/Object;)Z");
    jstring expected = env->NewStringUTF(kExpectedSignatureHash);
    jclass mdCls = env->FindClass("java/security/MessageDigest");
    jmethodID getInstance = env->GetStaticMethodID(mdCls, "getInstance",
            "(Ljava/lang/String;)Ljava/security/MessageDigest;");
    jmethodID digest = env->GetMethodID(mdCls, "digest", "([B)[B");
    jstring sha256 = env->NewStringUTF("SHA-256");

    jboolean match = JNI_FALSE;
    for (jsize i = 0; i < n && match == JNI_FALSE; ++i) {
        jobject signer = env->GetObjectArrayElement(signers, i);
        if (signer == nullptr) continue;
        jbyteArray sigBytes = (jbyteArray)env->CallObjectMethod(signer, toByteArray);
        env->ExceptionClear();
        if (sigBytes == nullptr) continue;

        jobject md = env->CallStaticObjectMethod(mdCls, getInstance, sha256);
        env->ExceptionClear();
        if (md == nullptr) continue;

        jbyteArray hashBytes = (jbyteArray)env->CallObjectMethod(md, digest, sigBytes);
        env->ExceptionClear();
        if (hashBytes == nullptr) continue;

        jsize hashLen = env->GetArrayLength(hashBytes);
        jbyte* hashElems = env->GetByteArrayElements(hashBytes, nullptr);
        std::string actual = toLowerHex(
                reinterpret_cast<const unsigned char*>(hashElems),
                static_cast<size_t>(hashLen));
        env->ReleaseByteArrayElements(hashBytes, hashElems, JNI_ABORT);

        jstring actualStr = env->NewStringUTF(actual.c_str());
        jboolean equal = env->CallBooleanMethod(actualStr, equals, expected);
        env->ExceptionClear();
        if (equal == JNI_TRUE) match = JNI_TRUE;
    }

    return match;
}
