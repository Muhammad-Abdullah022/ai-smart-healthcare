# Release (APK) build: keep classes that plugins create by reflection, so they work after code shrinking.
# flutter_local_notifications (medicine alarms) stores scheduled alarms with Gson.
-keep class com.dexterous.** { *; }
-keep class com.google.gson.reflect.TypeToken
-keep class * extends com.google.gson.reflect.TypeToken
-keep public class * implements java.lang.reflect.Type
-keepattributes Signature
-keepattributes *Annotation*
# Bluetooth smartwatch plugin
-keep class com.lib.flutter_blue_plus.** { *; }
-dontwarn com.google.android.play.core.**
