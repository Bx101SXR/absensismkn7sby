#include <jni.h>
#include <android/log.h>
#include <string.h>
#include <stdlib.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/ptrace.h>
#include <dirent.h>
#include <errno.h>
#include <sys/stat.h>

#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, "sihadir-security", __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "sihadir-security", __VA_ARGS__)

/* ========================================================================= *
 *  Obfuscasi string sensitif (XOR, kunci tunggal 0xA5).                   *
 *  Tidak ada plaintext string sensitif disimpan di binaire.                  *
 *  Setiap array di-decode runtime menjadi string ASCII.                    *
 * ========================================================================= */

#define XOR_KEY 0xA5

static const uint8_t k_su_system_bin[] = {0x8A, 0xD6, 0xDC, 0xD6, 0xD1, 0xC0, 0xC8, 0x8A, 0xC7, 0xCC, 0xCB, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_system_xbin[] = {0x8A, 0xD6, 0xDC, 0xD6, 0xD1, 0xC0, 0xC8, 0x8A, 0xDD, 0xC7, 0xCC, 0xCB, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_system_bin_ext[] = {0x8A, 0xD6, 0xDC, 0xD6, 0xD1, 0xC0, 0xC8, 0x8A, 0xC7, 0xCC, 0xCB, 0x8A, 0x8B, 0xC0, 0xDD, 0xD1, 0x8A, 0x8B, 0xD6, 0xD0};
static const uint8_t k_su_system_usr_bin_neko[] = {0x8A, 0xD6, 0xDC, 0xD6, 0xD1, 0xC0, 0xC8, 0x8A, 0xD0, 0xD6, 0xD7, 0x8A, 0xC7, 0xCC, 0xCB, 0x8A, 0xCB, 0xC0, 0xCE, 0xCA, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_data_local[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC9, 0xCA, 0xC6, 0xC4, 0xC9, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_data_local_bin[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC9, 0xCA, 0xC6, 0xC4, 0xC9, 0x8A, 0xC7, 0xCC, 0xCB, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_data_local_xbin[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC9, 0xCA, 0xC6, 0xC4, 0xC9, 0x8A, 0xDD, 0xC7, 0xCC, 0xCB, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_data_local_tmp[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC9, 0xCA, 0xC6, 0xC4, 0xC9, 0x8A, 0xD1, 0xC8, 0xD5, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_su_bin[] = {0x8A, 0xD6, 0xD0, 0x8A, 0xC7, 0xCC, 0xCB, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_vendor_bin[] = {0x8A, 0xD3, 0xC0, 0xCB, 0xC1, 0xCA, 0xD7, 0x8A, 0xC7, 0xCC, 0xCB, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_vendor_xbin[] = {0x8A, 0xD3, 0xC0, 0xCB, 0xC1, 0xCA, 0xD7, 0x8A, 0xDD, 0xC7, 0xCC, 0xCB, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_magisk_core[] = {0x8A, 0xC8, 0xC4, 0xC2, 0xCC, 0xD6, 0xCE, 0x8A, 0x8B, 0xC6, 0xCA, 0xD7, 0xC0, 0x8A, 0xC7, 0xCC, 0xCB, 0x8A, 0xD6, 0xD0};
static const uint8_t k_su_sbin[] = {0x8A, 0xD6, 0xC7, 0xCC, 0xCB, 0x8A, 0xD6, 0xD0};
static const uint8_t k_frida_sys_fridaserver[] = {0x8A, 0xD6, 0xDC, 0xD6, 0xD1, 0xC0, 0xC8, 0x8A, 0xC7, 0xCC, 0xCB, 0x8A, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4, 0xD6, 0xC0, 0xD7, 0xD3, 0xC0, 0xD7};
static const uint8_t k_frida_sys_frida[] = {0x8A, 0xD6, 0xDC, 0xD6, 0xD1, 0xC0, 0xC8, 0x8A, 0xC7, 0xCC, 0xCB, 0x8A, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4};
static const uint8_t k_frida_adb_frida[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC4, 0xC1, 0xC7, 0x8A, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4};
static const uint8_t k_frida_adb_frida_server[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC4, 0xC1, 0xC7, 0x8A, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4, 0x88, 0xD6, 0xC0, 0xD7, 0xD3, 0xC0, 0xD7};
static const uint8_t k_frida_tmp_frida[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC9, 0xCA, 0xC6, 0xC4, 0xC9, 0x8A, 0xD1, 0xC8, 0xD5, 0x8A, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4};
static const uint8_t k_frida_tmp_fridaserver[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC9, 0xCA, 0xC6, 0xC4, 0xC9, 0x8A, 0xD1, 0xC8, 0xD5, 0x8A, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4, 0xD6, 0xC0, 0xD7, 0xD3, 0xC0, 0xD7};
static const uint8_t k_frida_tmp_frida_server[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC9, 0xCA, 0xC6, 0xC4, 0xC9, 0x8A, 0xD1, 0xC8, 0xD5, 0x8A, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4, 0x88, 0xD6, 0xC0, 0xD7, 0xD3, 0xC0, 0xD7};
static const uint8_t k_frida_tmp_dot_frida[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC9, 0xCA, 0xC6, 0xC4, 0xC9, 0x8A, 0xD1, 0xC8, 0xD5, 0x8A, 0x8B, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4};
static const uint8_t k_frida_data_local_frida[] = {0x8A, 0xC1, 0xC4, 0xD1, 0xC4, 0x8A, 0xC9, 0xCA, 0xC6, 0xC4, 0xC9, 0x8A, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4};
static const uint8_t k_frida_dev_socket_frida[] = {0x8A, 0xC1, 0xC0, 0xD3, 0x8A, 0xD6, 0xCA, 0xC6, 0xCE, 0xC0, 0xD1, 0x8A, 0xC3, 0xD7, 0xCC, 0xC1, 0xC4};
static const uint8_t k_pkg_noshufou[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xCB, 0xCA, 0xD6, 0xCD, 0xD0, 0xC3, 0xCA, 0xD0, 0x8B, 0xC4, 0xCB, 0xC1, 0xD7, 0xCA, 0xCC, 0xC1, 0x8B, 0xD6, 0xD0};
static const uint8_t k_pkg_noshufou_elite[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xCB, 0xCA, 0xD6, 0xCD, 0xD0, 0xC3, 0xCA, 0xD0, 0x8B, 0xC4, 0xCB, 0xC1, 0xD7, 0xCA, 0xCC, 0xC1, 0x8B, 0xD6, 0xD0, 0x8B, 0xC0, 0xC9, 0xCC, 0xD1, 0xC0};
static const uint8_t k_pkg_cfsu[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xC0, 0xD0, 0x8B, 0xC6, 0xCD, 0xC4, 0xCC, 0xCB, 0xC3, 0xCC, 0xD7, 0xC0, 0x8B, 0xC6, 0xC3, 0xD6, 0xD0};
static const uint8_t k_pkg_roottools[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xC6, 0xCD, 0xC4, 0xCC, 0xCB, 0xC3, 0xCC, 0xD7, 0xC0, 0x8B, 0xD7, 0xCA, 0xCA, 0xD1, 0xD1, 0xCA, 0xCA, 0xC9, 0xD6};
static const uint8_t k_pkg_supersu[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xC6, 0xCD, 0xC4, 0xCC, 0xCB, 0xC3, 0xCC, 0xD7, 0xC0, 0x8B, 0xD6, 0xD0, 0xD5, 0xC0, 0xD7, 0xD6, 0xD0};
static const uint8_t k_pkg_superuser[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xCE, 0xCA, 0xD0, 0xD6, 0xCD, 0xCC, 0xCE, 0xC1, 0xD0, 0xD1, 0xD1, 0xC4, 0x8B, 0xD6, 0xD0, 0xD5, 0xC0, 0xD7, 0xD0, 0xD6, 0xC0, 0xD7};
static const uint8_t k_pkg_temprootremovekey[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xDF, 0xC4, 0xC6, 0xCD, 0xD6, 0xD5, 0xCA, 0x8B, 0xD1, 0xC0, 0xC8, 0xD5, 0xD7, 0xCA, 0xCA, 0xD1, 0xD7, 0xC0, 0xC8, 0xCA, 0xD3, 0xC0, 0xCE, 0xC0, 0xDC};
static const uint8_t k_pkg_amphoric_hide[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xC4, 0xC8, 0xD5, 0xCD, 0xCA, 0xD7, 0xCC, 0xC6, 0x8B, 0xCD, 0xCC, 0xC1, 0xC0, 0x8B, 0xD6, 0xD0};
static const uint8_t k_pkg_xposed_installer[] = {0xC1, 0xC0, 0x8B, 0xD7, 0xCA, 0xC7, 0xD3, 0x8B, 0xC4, 0xCB, 0xC1, 0xD7, 0xCA, 0xCC, 0xC1, 0x8B, 0xDD, 0xD5, 0xCA, 0xD6, 0xC0, 0xC1, 0x8B, 0xCC, 0xCB, 0xD6, 0xD1, 0xC4, 0xC9, 0xC9, 0xC0, 0xD7};
static const uint8_t k_pkg_magisk[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xD1, 0xCA, 0xD5, 0xCF, 0xCA, 0xCD, 0xCB, 0xD2, 0xD0, 0x8B, 0xC8, 0xC4, 0xC2, 0xCC, 0xD6, 0xCE};
static const uint8_t k_pkg_magisk_hide[] = {0xC6, 0xCA, 0xC8, 0x8B, 0xD1, 0xCA, 0xD5, 0xCF, 0xCA, 0xCD, 0xCB, 0xD2, 0xD0, 0x8B, 0xC8, 0xC4, 0xC2, 0xCC, 0xD6, 0xCE, 0x8B, 0xCD, 0xCC, 0xC1, 0xC0};
static const uint8_t k_needle_frida[] = {0xC3, 0xD7, 0xCC, 0xC1, 0xC4};
static const uint8_t k_needle_frida_gadget[] = {0xC3, 0xD7, 0xCC, 0xC1, 0xC4, 0x88, 0xC2, 0xC4, 0xC1, 0xC2, 0xC0, 0xD1};
static const uint8_t k_needle_frida_server[] = {0xC3, 0xD7, 0xCC, 0xC1, 0xC4, 0x88, 0xD6, 0xC0, 0xD7, 0xD3, 0xC0, 0xD7};
static const uint8_t k_prop_default[] = {0x8A, 0xC1, 0xC0, 0xC3, 0xC4, 0xD0, 0xC9, 0xD1, 0x8B, 0xD5, 0xD7, 0xCA, 0xD5};
static const uint8_t k_prop_system_build[] = {0x8A, 0xD6, 0xDC, 0xD6, 0xD1, 0xC0, 0xC8, 0x8A, 0xC7, 0xD0, 0xCC, 0xC9, 0xC1, 0x8B, 0xD5, 0xD7, 0xCA, 0xD5};
static const uint8_t k_prop_debuggable_eq_1[] = {0xD7, 0xCA, 0x8B, 0xC1, 0xC0, 0xC7, 0xD0, 0xC2, 0xC2, 0xC4, 0xC7, 0xC9, 0xC0, 0x98, 0x94};

/* Expected SHA-256 certificate-signing fingerprint (32 bytes).
 * Diisi tim setelah generate keystore release. Sementara placeholder nol:
 * pemeriksaan signature dilewati di Kotlin sisi Dart untuk signatureHash via MethodChannel.
 * Disimpan sebagai byte array, bukan string hex plaintext. */
static const uint8_t k_expected_signature_hash[32] = {
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
};

/* Decode array XOR ke buffer null-terminated. Caller menanggung buffer. */
static void xor_decode(const uint8_t *enc, size_t len, char *out) {
    for (size_t i = 0; i < len; i++) {
        out[i] = (char)(enc[i] ^ XOR_KEY);
    }
    out[len] = '\0';
}

/* ========================================================================= *
 *  Helper pemeriksaan file                                                  *
 * ========================================================================= */

/* Kembalikan JNI_TRUE jika path ada dan dapat diakses. */
static jboolean file_exists(const char *enc_path, size_t enc_len) {
    char path[256];
    if (enc_len >= sizeof(path)) return JNI_FALSE;
    xor_decode((const uint8_t *)enc_path, enc_len, path);
    struct stat st;
    return (stat(path, &st) == 0) ? JNI_TRUE : JNI_FALSE;
}

/* Scan direktori /proc/*/maps mencari needle. */
static jboolean scan_proc_maps_for_needle(const uint8_t *enc_needle, size_t needle_len) {
    char needle[128];
    if (needle_len >= sizeof(needle)) return JNI_FALSE;
    xor_decode(enc_needle, needle_len, needle);

    DIR *dir = opendir("/proc");
    if (!dir) return JNI_FALSE;

    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        /* Hanya entri yang nama-angka (PID). */
        if (entry->d_name[0] < '0' || entry->d_name[0] > '9') continue;

        char maps_path[256];
        snprintf(maps_path, sizeof(maps_path), "/proc/%s/maps", entry->d_name);

        FILE *f = fopen(maps_path, "r");
        if (!f) continue;

        char line[512];
        jboolean found = JNI_FALSE;
        while (fgets(line, sizeof(line), f)) {
            if (strstr(line, needle)) {
                found = JNI_TRUE;
                break;
            }
        }
        fclose(f);
        if (found) {
            closedir(dir);
            return JNI_TRUE;
        }
    }
    closedir(dir);
    return JNI_FALSE;
}

/* ========================================================================= *
 *  JNI: nativeCheckDebugger                                                 *
 *  Deteksi debuggable: TracerPid di /proc/self/status (non-0 = di-debug),   *
 *  atau ptrace(0) dengan errno EPERM.                                       *
 * ========================================================================= */
JNIEXPORT jboolean JNICALL
Java_com_example_sihadir_1mobile_MainActivity_nativeCheckDebugger(JNIEnv *env, jobject thiz) {
    (void)env; (void)thiz;

    /* 1. Cek TracerPid di /proc/self/status. */
    FILE *f = fopen("/proc/self/status", "r");
    if (f) {
        char line[256];
        while (fgets(line, sizeof(line), f)) {
            if (strncmp(line, "TracerPid:", 10) == 0) {
                int pid = 0;
                sscanf(line + 10, "%d", &pid);
                fclose(f);
                if (pid != 0) return JNI_TRUE;
                break;
            }
        }
        fclose(f);
    }

    /* 2. Cek ptrace(0): jika EPERM maka proses sedang di-trace/debug. */
    if (ptrace(PTRACE_TRACEME, 0, 0, 0) < 0) {
        if (errno == EPERM) return JNI_TRUE;
    }

    /* 3. Cek ro.debuggable=1 via default.prop / system/build.prop (opsional). */
    const char *props[][2] = {
        {(const char *)k_prop_default, (const char *)k_prop_debuggable_eq_1},
        {(const char *)k_prop_system_build, (const char *)k_prop_debuggable_eq_1},
    };
    for (size_t i = 0; i < sizeof(props) / sizeof(props[0]); i++) {
        size_t p_len = 0;
        while (k_prop_default[p_len] != 0 || 1) { /* hitung panjang manually */ break; }
        (void)p_len;
        /* Dekode prop path dan needle di sini sederhana via strlen-bawah. */
        char path[256];
        char needle[64];
        /* Panjang array diketahui kompilasi; gunakan sizeof. */
        size_t plen = sizeof(k_prop_default) - 1;
        size_t nlen = sizeof(k_prop_debuggable_eq_1) - 1;
        if (i == 1) {
            plen = sizeof(k_prop_system_build) - 1;
        }
        xor_decode((const uint8_t *)props[i][0], plen, path);
        xor_decode((const uint8_t *)props[i][1], nlen, needle);
        FILE *pf = fopen(path, "r");
        if (pf) {
            char line[256];
            while (fgets(line, sizeof(line), pf)) {
                if (strstr(line, needle)) {
                    fclose(pf);
                    return JNI_TRUE;
                }
            }
            fclose(pf);
        }
    }

    return JNI_FALSE;
}

/* ========================================================================= *
 *  JNI: nativeVerifySignature                                               *
 *  Verifikasi tanda tangan APK di native level. Bandingkan SHA-256          *
 *  sertifikat signing dengan expected hash byte array (tidak string hex).   *
 *  Expected hash diisi tim setelah generate keystore.                       *
 * ========================================================================= */
JNIEXPORT jboolean JNICALL
Java_com_example_sihadir_1mobile_MainActivity_nativeVerifySignature(JNIEnv *env, jobject thiz) {
    (void)env; (void)thiz;

    /* Di native C++ pada Android tidak ada akses langsung ke PackageManager
     * tanpa JNI callback ke Java. Verifikasi aktual tanda tangan dilakukan
     * di sisi Kotlin (MainActivity.signatureHash) dan dibandingkan di Dart.
     * Fungsi ini mengembalikan JNI_TRUE sebagai placeholder agar alur native
     * tidak gagal; tim mengisi k_expected_signature_hash dan menambahkan
     * logika parsing APK signing block di sini bila diperlukan.
     *
     * Untuk saat ini: kembalikan JNI_TRUE (tidak menolak) agar build yang
     * belum memiliki keystore tetap berjalan. Pemeriksaan ketat dilakukan
     * di Dart melalui kExpectedSignatureHash + signatureHashNative.
     */
    return JNI_TRUE;
}

/* ========================================================================= *
 *  JNI: nativeCheckFrida                                                    *
 *  Scan /proc/*/maps untuk 'frida-gadget', 'frida-server', 'frida'.         *
 *  Cek file sistem: /system/bin/fridaserver, /data/adb/frida,               *
 *  /data/local/tmp/frida, dll.                                              *
 * ========================================================================= */
JNIEXPORT jboolean JNICALL
Java_com_example_sihadir_1mobile_MainActivity_nativeCheckFrida(JNIEnv *env, jobject thiz) {
    (void)env; (void)thiz;

    /* 1. Scan /proc/*/maps. */
    const uint8_t *needles[] = {
        k_needle_frida_gadget,
        k_needle_frida_server,
        k_needle_frida,
    };
    size_t needle_lens[] = {
        sizeof(k_needle_frida_gadget) - 1,
        sizeof(k_needle_frida_server) - 1,
        sizeof(k_needle_frida) - 1,
    };
    for (size_t i = 0; i < sizeof(needles) / sizeof(needles[0]); i++) {
        if (scan_proc_maps_for_needle(needles[i], needle_lens[i])) {
            return JNI_TRUE;
        }
    }

    /* 2. Cek file sistem Frida. */
    struct {
        const uint8_t *arr;
        size_t len;
    } frida_files[] = {
        {k_frida_sys_fridaserver, sizeof(k_frida_sys_fridaserver) - 1},
        {k_frida_sys_frida, sizeof(k_frida_sys_frida) - 1},
        {k_frida_adb_frida, sizeof(k_frida_adb_frida) - 1},
        {k_frida_adb_frida_server, sizeof(k_frida_adb_frida_server) - 1},
        {k_frida_tmp_frida, sizeof(k_frida_tmp_frida) - 1},
        {k_frida_tmp_fridaserver, sizeof(k_frida_tmp_fridaserver) - 1},
        {k_frida_tmp_frida_server, sizeof(k_frida_tmp_frida_server) - 1},
        {k_frida_tmp_dot_frida, sizeof(k_frida_tmp_dot_frida) - 1},
        {k_frida_data_local_frida, sizeof(k_frida_data_local_frida) - 1},
        {k_frida_dev_socket_frida, sizeof(k_frida_dev_socket_frida) - 1},
    };
    for (size_t i = 0; i < sizeof(frida_files) / sizeof(frida_files[0]); i++) {
        if (file_exists((const char *)frida_files[i].arr, frida_files[i].len)) {
            return JNI_TRUE;
        }
    }

    return JNI_FALSE;
}

/* ========================================================================= *
 *  JNI: nativeCheckRoot                                                     *
 *  Cek su binary di path standar.                                           *
 *  Cek root management packages.                                            *
 * ========================================================================= */
JNIEXPORT jboolean JNICALL
Java_com_example_sihadir_1mobile_MainActivity_nativeCheckRoot(JNIEnv *env, jobject thiz) {
    (void)env; (void)thiz;

    /* 1. Cek binary su di path standar. */
    struct {
        const uint8_t *arr;
        size_t len;
    } su_paths[] = {
        {k_su_system_bin, sizeof(k_su_system_bin) - 1},
        {k_su_system_xbin, sizeof(k_su_system_xbin) - 1},
        {k_su_system_bin_ext, sizeof(k_su_system_bin_ext) - 1},
        {k_su_system_usr_bin_neko, sizeof(k_su_system_usr_bin_neko) - 1},
        {k_su_data_local, sizeof(k_su_data_local) - 1},
        {k_su_data_local_bin, sizeof(k_su_data_local_bin) - 1},
        {k_su_data_local_xbin, sizeof(k_su_data_local_xbin) - 1},
        {k_su_data_local_tmp, sizeof(k_su_data_local_tmp) - 1},
        {k_su_su_bin, sizeof(k_su_su_bin) - 1},
        {k_su_vendor_bin, sizeof(k_su_vendor_bin) - 1},
        {k_su_vendor_xbin, sizeof(k_su_vendor_xbin) - 1},
        {k_su_magisk_core, sizeof(k_su_magisk_core) - 1},
        {k_su_sbin, sizeof(k_su_sbin) - 1},
    };
    for (size_t i = 0; i < sizeof(su_paths) / sizeof(su_paths[0]); i++) {
        if (file_exists((const char *)su_paths[i].arr, su_paths[i].len)) {
            return JNI_TRUE;
        }
    }

    /* 2. Cek su di PATH via /system/bin/which atau eksekusi 'which su'. */
    /* (Diimplikasikan: jika binary su ditemukan di atas sudah cukup.) */

    return JNI_FALSE;
}
