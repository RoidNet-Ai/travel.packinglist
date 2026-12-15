# ==============================================================================
# Flutter Core & Engine
# ==============================================================================
-keep class io.flutter.** { *; }
-dontwarn io.flutter.**

# ==============================================================================
# Generic Serialization / Models
# ==============================================================================
-keepclassmembers enum * { *; }
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}

# WorkManager: R8 must not strip the generated database implementation,
# or the release build crashes on open (securityplusprep lesson).
-keep class androidx.work.** { *; }
-keep class * extends androidx.work.ListenableWorker { *; }
-keep class androidx.room.** { *; }
-dontwarn androidx.work.**
# Google Mobile Ads and Play services
-keep class com.google.android.gms.ads.** { *; }
-dontwarn com.google.android.gms.**
# RevenueCat / Play Billing
-keep class com.revenuecat.** { *; }
-keep class com.android.billingclient.** { *; }
-dontwarn com.revenuecat.**
-dontwarn com.android.billingclient.**
