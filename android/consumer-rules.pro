# libxray.aar (gomobile) is reached by reflection and calls back through JNI.
-keep class libXray.** { *; }
-keep class go.** { *; }
-dontwarn libXray.**
-dontwarn go.**
