# ProGuard/R8 rules for the SIHADIR Flutter mobile app.
# The default proguard-android.txt is referenced in android/app/build.gradle
# (release buildType: proguardFiles getDefaultProguardFile('proguard-android.txt'), 'proguard-rules.pro').

# Keep all Flutter classes so R8 does not break the Flutter engine / plugins.
-keep class io.flutter.** { *; }
-dontwarn io.flutter.**

# Keep AndroidX libraries.
-keep class androidx.** { *; }

# Keep MainActivity (entry point & native anti-tamper helpers).
-keep class com.example.sihadir_mobile.MainActivity { *; }

# Jangan simpan nama file sumber dan nomor baris: membantunya reverse engineering
# melalui stack trace. Hanya simpan anotasi yang diperlukan runtime.
-keepattributes RuntimeVisibleAnnotations,AnnotationDefault

# JNI / native library (libsihadir-security.so): export simbol metode native
# jangan di-obfuscasi agar pemanggilan JNI dari MainActivity tetap aktif dan
# simbol native tidak hilang saat R8 menyusutkan APK rilis.
-keepclasseswithmembers class com.example.sihadir_mobile.MainActivity {
    native <methods>;
}
