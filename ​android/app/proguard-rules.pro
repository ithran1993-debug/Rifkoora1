# الاحتفاظ بمعلومات الأخطاء
-keepattributes SourceFile,LineNumberTable
-keepattributes *Annotation*
-keepattributes Signature

# حماية MainActivity
-keep class com.rifkoora.app.MainActivity { *; }

# حماية Flutter Plugin Registrant
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }

# حماية واجهات JavaScript
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# حماية نماذج JSON
-keepclassmembers class * {
    @com.google.gson.annotations.SerializedName <fields>;
}

# حماية نماذج البيانات
-keep class **.models.** { *; }

# حماية إضافات Google Ads
-keep class com.google.android.gms.ads.** { *; }
-dontwarn com.google.android.gms.ads.**
