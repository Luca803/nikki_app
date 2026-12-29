# ONNX Runtime (smart search). Its JNI library looks up ai.onnxruntime
# classes, fields and constructors by name, and the AAR ships no consumer
# rules, so R8 must not rename or strip them. The flutter_onnxruntime plugin
# is kept whole for the same reason (it is registered by name).
-keep class ai.onnxruntime.** { *; }
-keepclassmembers class ai.onnxruntime.** { *; }
-keep class com.masicai.flutteronnxruntime.** { *; }
