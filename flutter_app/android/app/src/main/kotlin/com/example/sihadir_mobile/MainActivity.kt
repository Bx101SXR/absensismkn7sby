package com.example.sihadir_mobile

import android.os.Bundle
import android.view.WindowManager
import android.content.pm.PackageManager
import android.os.Build
import android.os.Process
import android.provider.Settings
import androidx.annotation.NonNull
import io.flutter.app.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.lang.reflect.Method
import java.security.MessageDigest

class MainActivity : FlutterActivity() {

    private const val CHANNEL = "sihadir/security"
    private const val METHOD_IS_DEBUGGABLE = "isDebuggable"
    private const val METHOD_SIGNATURE_HASH = "signatureHash"
    private const val METHOD_ANTI_ANALYSIS_RESULT = "antiAnalysisResult"

    // Properti build yang nilainya mencurigakan (emulator / perangkat umum untuk analisis).
    private val EMULATOR_KEYWORDS = listOf(
        "generic", "google_sdk", "sdk_gphone", "vbox", "emulator",
        "ranchu", "goldfish", "vmware", "qemu"
    )

    // Paket analisis/reverse engineering/toolkit: Frida, Xposed, Magisk,
    // dekompilator (Jadx/APKTool/dex2jar) dan paket analisis AI/toolkit terkait.
    private val ANALYSIS_PACKAGE_NAMES = listOf(
        "frida.server", "frida.gadget", "com.android.frida.server",   // Frida
        "de.robv.android.xposed.installer",                             // Xposed
        "com.topjohnwu.magisk", "com.topjohnwu.magiskmanager",          // Magisk
        "com.jadx.jadx", "org.jadx",                                    // Jadx
        "com.apktool", "org.apktool",                                   // APKTool
        "com.dex2jar", "org.dex2jar",                                   // dex2jar
        "com.recaf", "com.ghidra", "com.burpsuite", "com.charles",      // AI/toolkit analisis
        "com.saurik.cydia", "com.saurik.substrate"                      // Substrate/Cydia
    )

    // Paket manajemen root.
    private val ROOT_PACKAGE_NAMES = listOf(
        "com.topjohnwu.magisk", "com.topjohnwu.magiskmanager",
        "eu.chainfire.supersu", "eu.chainfire.supersu.pro",
        "com.kingroot.kingroot", "com.kingroot.rootmaster",
        "com.rootclaw.rootclaw",
        "com.saurik.cydia", "com.saurik.substrate"
    )

    private val ANALYSIS_KEYWORDS = listOf("frida", "xposed", "magisk", "jadx", "apktool",
        "dex2jar", "recaf", "ghidra", "burp", "charles", "cydia", "substrat")

    // Native library anti-tamper (anti-debug, Frida, root, verifikasi signature).
    // Dimuat saat kelas pertama kali diakses (blok static setara di Kotlin). Jika .so
    // tidak tersedia tangkap error dan biarkan app tetap berjalan; pemeriksaan Kotlin
    // tetap dijalankan.
    companion object {
        var nativeLibLoaded: Boolean = false

        init {
            try {
                System.loadLibrary("sihadir-security")
                nativeLibLoaded = true
            } catch (e: UnsatisfiedLinkError) {
                nativeLibLoaded = false
            } catch (e: Exception) {
                nativeLibLoaded = false
            }
        }
    }

    // Deklarasi native method (diimplementasikan oleh libsihadir-security.so via JNI).
    private external fun nativeCheckDebugger(): Boolean
    private external fun nativeCheckFrida(): Boolean
    private external fun nativeCheckRoot(): Boolean
    private external fun nativeVerifySignature(): Boolean

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // FLAG_SECURE mencegah tangkapan layar / perekaman layar aplikasi ini.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)

        // Penegakan native: bila build dapat di-debug dan anti-tamper native diaktifkan
        // (BuildConfig.ENABLE_NATIVE_ANTITAMPER, true pada rilis), hentikan proses agar
        // build debug/tampered tidak dapat berjalan.
        if (BuildConfig.ENABLE_NATIVE_ANTITAMPER && isDebuggable()) {
            finishAndRemoveTask()
            Process.killProcess(Process.myPid())
        }

        // Deteksi ancaman native via JNI (anti-debug, Frida, root, verifikasi signature).
        // Ancaman terdeteksi -> finishAndRemoveTask() + kill proses. Gagal memanggil native
        // (mis. .so tidak tersedia atau simbol hilang) tidak boleh membuat app crash.
        try {
            if (Companion.nativeLibLoaded &&
                (nativeCheckDebugger() || isDebuggerConnectedViaReflection() ||
                    nativeCheckFrida() || nativeCheckRoot() || !nativeVerifySignature())) {
                finishAndRemoveTask()
                Process.killProcess(Process.myPid())
            }
        } catch (e: Exception) {
            // Native tidak tersedia: abaikan, biarkan pemeriksaan Kotlin-only tetap berjalan.
        }
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                METHOD_IS_DEBUGGABLE -> result.success(isDebuggable())
                METHOD_SIGNATURE_HASH -> result.success(signatureHash())
                METHOD_ANTI_ANALYSIS_RESULT -> result.success(antiAnalysisResultJson())
                else -> result.notImplemented()
            }
        }
    }

    /* ------------------------------------------------------------------ *
     * Pemeriksaan anti-analisis (Kotlin-only, semua dibungkus try/catch) *
     * ------------------------------------------------------------------ */

    /**
     * Returns true when the app is debuggable (android:debuggable="true" or a debug build).
     */
    private fun isDebuggable(): Boolean {
        return (applicationContext.applicationInfo.flags and PackageManager.FLAG_DEBUGGABLE) != 0
    }

    /**
     * Deteksi emulator berdasarkan properti Build (FINGERPRINT, BRAND, MODEL, HARDWARE,
     * PRODUCT, DEVICE, BOARD) dengan kata kunci mencurigakan. Satu saja yang cocok
     * sudah tandai sebagai emulator.
     */
    private fun isEmulator(): Boolean {
        return try {
            val props = mapOf(
                "FINGERPRINT" to Build.FINGERPRINT,
                "BRAND" to Build.BRAND,
                "MODEL" to Build.MODEL,
                "HARDWARE" to Build.HARDWARE,
                "PRODUCT" to Build.PRODUCT,
                "DEVICE" to Build.DEVICE,
                "BOARD" to Build.BOARD
            )
            props.values.any { value ->
                value.isNotBlank() && EMULATOR_KEYWORDS.any { kw -> value.lowercase().contains(kw) }
            }
        } catch (e: Exception) {
            false
        }
    }

    /**
     * Developer options aktif (Settings.Global.DEVELOPMENT_SETTINGS_ENABLED != 0).
     */
    private fun isDeveloperOptionsEnabled(): Boolean {
        return try {
            Settings.Global.getInt(contentResolver, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0) != 0
        } catch (e: Exception) {
            false
        }
    }

    /**
     * Terdapat layanan aksesibilitas yang aktif (berisiko untuk analisis AI/RE).
     */
    private fun isAccessibilityServiceEnabled(): Boolean {
        return try {
            val services = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
            services.isNotBlank()
        } catch (e: Exception) {
            false
        }
    }

    /**
     * Deteksi debugger tambahan via refleti (android.os.Debug.isDebuggerConnected),
     * sebagai pelengkap nativeCheckDebugger().
     */
    private fun isDebuggerConnectedViaReflection(): Boolean {
        return try {
            val clazz = Class.forName("android.os.Debug")
            val method: Method = clazz.getMethod("isDebuggerConnected")
            method.invoke(null) as Boolean
        } catch (e: Exception) {
            false
        }
    }

    private fun getInstalledPackageNames(): List<String> {
        return try {
            packageManager.getInstalledPackages(PackageManager.GET_META_DATA)
                .mapNotNull { it.packageName }
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun findAnalysisPackages(installed: List<String>): List<String> {
        return installed.filter { pkg ->
            val lower = pkg.lowercase()
            ANALYSIS_PACKAGE_NAMES.any { name -> lower.contains(name.lowercase()) } ||
            ANALYSIS_KEYWORDS.any { kw -> lower.contains(kw) }
        }
    }

    private fun findRootPackages(installed: List<String>): List<String> {
        return installed.filter { pkg ->
            val lower = pkg.lowercase()
            ROOT_PACKAGE_NAMES.any { name -> lower.contains(name.lowercase()) }
        }
    }

    /**
     * Hasil deteksi anti-analisis sebagai JSON string untuk MethodChannel
     * `antiAnalysisResult`:
     * {
     *   "emulator": boolean,
     *   "developerOptions": boolean,
     *   "accessibilityService": boolean,
     *   "analysisPackages": [daftar paket],
     *   "rootPackages": [daftar paket root],
     *   "fridaDetected": boolean
     * }
     */
    private fun antiAnalysisResultJson(): String {
        return try {
            val installed = getInstalledPackageNames()
            val analysisPackages = findAnalysisPackages(installed)
            val rootPackages = findRootPackages(installed)
            val fridaNative = if (Companion.nativeLibLoaded) nativeCheckFrida() else false
            val fridaDetected = analysisPackages.any { it.lowercase().contains("frida") } || fridaNative
            buildString {
                append("{\"emulator\":${isEmulator()},")
                append("\"developerOptions\":${isDeveloperOptionsEnabled()},")
                append("\"accessibilityService\":${isAccessibilityServiceEnabled()},")
                append("\"analysisPackages\":[")
                append(analysisPackages.joinToString { "\"${escapeJson(it)}\"" })
                append("],")
                append("\"rootPackages\":[")
                append(rootPackages.joinToString { "\"${escapeJson(it)}\"" })
                append("],")
                append("\"fridaDetected\":$fridaDetected}")
            }
        } catch (e: Exception) {
            "{\"emulator\":false,\"developerOptions\":false,\"accessibilityService\":false," +
                "\"analysisPackages\":[],\"rootPackages\":[],\"fridaDetected\":false}"
        }
    }

    private fun escapeJson(s: String): String = s.replace("\\", "\\\\").replace("\"", "\\\"")

    /* ------------------------------------------------------------------ *
     * Native enforcement (JNI)                                           *
     * ------------------------------------------------------------------ */

    /**
     * Returns the SHA-256 hex digest of the first signing-certificate signature, or null on error.
     * API >= 28 uses PackageManager.SigningInfo.apkContentsSigners; older APIs use the deprecated
     * GET_SIGNATURES flag.
     */
    private fun signatureHash(): String? {
        return try {
            val packageManager: PackageManager = applicationContext.packageManager
            val packageName: String = applicationContext.packageName
            val signatureBytes: ByteArray? = when {
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.P -> {
                    @Suppress("DEPRECATION")
                    val signingInfo = packageManager.getPackageInfo(
                        packageName,
                        PackageManager.GET_SIGNING_CERTIFICATES
                    ).signingInfo
                    signingInfo?.apkContentsSigners?.firstOrNull()?.toByteArray()
                }
                else -> {
                    @Suppress("DEPRECATION")
                    packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                        .signatures?.firstOrNull()?.toByteArray()
                }
            }
            val bytes = signatureBytes ?: return null
            // Setiap byte diformats sebagai dua huruf heksadesimal (0..255), sehingga
            // byte bernilai negatif tetap menghasilkan dua digit (contoh 0x9c -> "9c",
            // bukan "ffffff9c").
            MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it.toInt() and 0xFF) }
        } catch (e: Exception) {
            null
        }
    }
}
