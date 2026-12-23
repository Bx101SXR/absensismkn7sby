package com.example.sihadir_mobile

import android.os.Bundle
import android.view.WindowManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Process
import androidx.annotation.NonNull
import io.flutter.app.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {

    private const val CHANNEL = "sihadir/security"
    private const val METHOD_IS_DEBUGGABLE = "isDebuggable"
    private const val METHOD_SIGNATURE_HASH = "signatureHash"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // FLAG_SECURE mencegah tangkapan layar / perekaman layar aplikasi ini
        // (tidak tersedia sebagai atribut manifest, harus diatur di kode).
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)

        // Penegakan native: bila build dapat di-debug dan anti-tamper native
        // diaktifkan (BuildConfig.ENABLE_NATIVE_ANTITAMPER, true pada rilis),
        // hentikan proses agar build debug/tampered tidak dapat berjalan.
        if (BuildConfig.ENABLE_NATIVE_ANTITAMPER && isDebuggable()) {
            finishAndRemoveTask()
            Process.killProcess(Process.myPid())
        }
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                METHOD_IS_DEBUGGABLE -> result.success(isDebuggable())
                METHOD_SIGNATURE_HASH -> result.success(signatureHash())
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Returns true when the app is debuggable (android:debuggable="true" or a debug build).
     */
    private fun isDebuggable(): Boolean {
        return (applicationContext.applicationInfo.flags and PackageManager.FLAG_DEBUGGABLE) != 0
    }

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
