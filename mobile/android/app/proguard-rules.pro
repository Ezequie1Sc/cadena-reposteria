# Reglas ProGuard / R8 para DulceGestión Mobile
-keepattributes *Annotation*
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}
