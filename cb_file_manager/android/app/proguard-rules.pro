# Picked up automatically by Flutter's Gradle plugin, which turns on R8 for
# release builds.

# slf4j-api arrives transitively and looks up its logging binder reflectively.
# No binding ships with the app and nothing here logs through slf4j, so R8 only
# needs to stop treating the absent class as an error. This is the rule AGP
# itself emits in build/app/outputs/mapping/release/missing_rules.txt.
-dontwarn org.slf4j.impl.StaticLoggerBinder

# Meta Quest VR player (CB_QUEST builds only; absent otherwise). vr_player.cpp
# calls the onXr* callbacks by name through JNI GetMethodID, which R8 cannot
# see, and binds the native methods by their JNI symbol names.
-keepclassmembers class com.cbv.filehub.vr.VrVideoActivity {
    private void onXr*(...);
    native <methods>;
}
