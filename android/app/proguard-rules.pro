# Add project-specific ProGuard/R8 keep rules here.
# Applied on top of the bundled defaults (proguard-android-optimize.txt) when minifyEnabled = true.
#
# Keep a class referenced only by reflection / from XML, e.g.:
# -keep class com.example.SomeClass { *; }
#
# Preserve line numbers for readable crash stack traces, then hide the original file name:
# -keepattributes SourceFile,LineNumberTable
# -renamesourcefileattribute SourceFile

-keepattributes SourceFile,LineNumberTable,Signature,*Annotation*
-renamesourcefileattribute SourceFile

# Flutter engine and plugins (reached from native code / generated registrant)
-keep class io.flutter.** { *; }
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-keep class dev.fluttercommunity.plus.** { *; }
-keep class eu.simonbinder.** { *; }

-dontwarn io.flutter.embedding.**
-dontwarn com.google.android.play.core.**
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
