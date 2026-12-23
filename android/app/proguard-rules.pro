# Dogewallet release shrinking rules.

-keepattributes Signature, InnerClasses, EnclosingMethod, *Annotation*, SourceFile, LineNumberTable

-keep class app.dogewallet.** { *; }
-keep class app.dogewallet.core.** { *; }

-keep class org.bouncycastle.** { *; }
-dontwarn org.bouncycastle.**
-dontwarn javax.naming.**

-keep class com.google.gson.** { *; }
-dontwarn com.google.gson.**

-keep class com.google.zxing.** { *; }
-dontwarn com.google.zxing.**

-keep class androidx.biometric.** { *; }
-keep class androidx.camera.** { *; }
-dontwarn androidx.camera.**
