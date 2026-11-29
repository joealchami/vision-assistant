# Step 6.20b: live video (flutter_webrtc). Its Java classes are called from native code,
# so the release build must not remove or rename them.
-keep class org.webrtc.** { *; }
-keep class com.cloudwebrtc.webrtc.** { *; }
-dontwarn org.webrtc.**
