# قواعد أساسية لـ Flutter و R8
-keepattributes SourceFile,LineNumberTable
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# الحفاظ على فئة التشغيل الرئيسية ومسجل الإضافات المولد
-keep class com.rifkoora.app.** { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }

# الحفاظ على فئات واجهة Flutter المضمّنة
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.embedding.**

# الحفاظ على فئات خدمات Google ومكتبة إعلانات Google (AdMob)
-keep class com.google.android.gms.ads.** { *; }
-dontwarn com.google.android.gms.ads.**
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**

# الحفاظ على نماذج البيانات عند تحويل JSON أو استخدام Reflection
-keep class **.models.** { *; }
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}
