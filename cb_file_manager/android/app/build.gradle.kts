import java.io.FileInputStream
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

fun signingValue(propertyName: String, environmentName: String): String? =
    keystoreProperties.getProperty(propertyName)?.takeIf { it.isNotBlank() }
        ?: System.getenv(environmentName)?.takeIf { it.isNotBlank() }

val releaseStoreFile = signingValue("storeFile", "ANDROID_KEYSTORE_PATH")
val releaseStorePassword = signingValue("storePassword", "ANDROID_KEYSTORE_PASSWORD")
val releaseKeyAlias = signingValue("keyAlias", "ANDROID_KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "ANDROID_KEY_PASSWORD")
val hasReleaseSigningConfig = listOf(
    releaseStoreFile,
    releaseStorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
).all { !it.isNullOrBlank() }

// Meta Quest (Horizon OS) build: `--dart-define=CB_QUEST=true` switches both
// Dart and Gradle. Flutter forwards dart-defines as one comma-separated,
// base64-per-entry project property. A product flavor would rename the
// app-release.apk/.aab outputs the Play pipeline consumes, so the Quest build
// is a switch instead. See docs/features/13-meta-quest.md.
val cbDartDefines: Map<String, String> = (findProperty("dart-defines") as? String)
    ?.split(',')
    ?.mapNotNull { encoded ->
        runCatching {
            String(Base64.getDecoder().decode(encoded.trim()), Charsets.UTF_8)
        }.getOrNull()
    }
    ?.mapNotNull { entry ->
        val parts = entry.split('=', limit = 2)
        if (parts.size == 2) parts[0] to parts[1] else null
    }
    ?.toMap()
    ?: emptyMap()
val isQuestBuild = cbDartDefines["CB_QUEST"].equals("true", ignoreCase = true)

// Flutter's target-platform chooses Dart/engine artifacts, but plugin JARs and
// generated JNI executables can otherwise still package other architectures.
// Filter packaging too, without NDK abiFilters (which conflict with ABI splits).
val requestedNativeAbis = (findProperty("target-platform") as? String
    ?: "android-arm64,android-x64").split(',').mapNotNull {
    when (it.trim()) {
        "android-arm64" -> "arm64-v8a"
        "android-x64" -> "x86_64"
        else -> null
    }
}.distinct()
check(requestedNativeAbis.isNotEmpty()) {
    "CB File Hub requires android-arm64 or android-x64 native runtimes."
}

android {
    namespace = "com.cbv.filehub"
    // flutter.compileSdkVersion is still 36; flutter_secure_storage 11 and
    // permission_handler_android 14 both compile against 37.
    compileSdk = 37
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    defaultConfig {
        applicationId = System.getenv("ANDROID_APPLICATION_ID")?.takeIf { it.isNotBlank() }
            ?: "com.cbv.filehub"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Horizon Store: min 29-34 (32 recommended); apps that are not 2D-only,
        // like this hybrid app with an immersive player, must target 34.
        minSdk = if (isQuestBuild) maxOf(32, flutter.minSdkVersion) else flutter.minSdkVersion
        targetSdk = if (isQuestBuild) 34 else flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        externalNativeBuild {
            cmake {
                // Match the existing packaging exclusion without setting NDK
                // filters, which conflict with Flutter's split-per-ABI builds.
                abiFilters += requestedNativeAbis
                arguments += listOf(
                    "-DANDROID_STL=c++_static",
                    "-DCB_LLAMA_PACKAGE_ROOT=${layout.buildDirectory.dir("generated/llamaJniLibs").get().asFile.invariantSeparatorsPath}",
                )
                targets += "llama-server"
                if (!isQuestBuild) targets += "cb_subtitles"
                // Only the Quest build changes the CMake configuration, so the
                // standard build keeps its existing .cxx cache.
                if (isQuestBuild) {
                    arguments += "-DCB_QUEST=ON"
                    targets += "cb_vr_player"
                }
            }
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }
    if (isQuestBuild) {
        // The OpenXR loader AAR ships its headers and library as a prefab package.
        buildFeatures { prefab = true }
    }

    sourceSets {
        if (isQuestBuild) getByName("main").java.srcDir("src/quest/kotlin")
        getByName("debug").jniLibs.srcDir(layout.buildDirectory.dir("generated/llamaJniLibs/debug").get().asFile)
        getByName("profile").jniLibs.srcDir(layout.buildDirectory.dir("generated/llamaJniLibs/profile").get().asFile)
        getByName("release").jniLibs.srcDir(layout.buildDirectory.dir("generated/llamaJniLibs/release").get().asFile)
    }

    packaging {
        jniLibs {
            for (abi in listOf("armeabi-v7a", "arm64-v8a", "x86", "x86_64")) {
                if (abi !in requestedNativeAbis) excludes += "**/$abi/**"
            }
            // Process.start needs the executable in nativeLibraryDir. Executing
            // a binary copied into writable app storage is blocked on Android 10+.
            useLegacyPackaging = true
        }
    }

    signingConfigs {
        if (hasReleaseSigningConfig) {
            create("release") {
                storeFile = file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigningConfig) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// Executables are not collected as shared libraries by AGP. Build them before
// AGP reads the generated jniLibs source directories for APK/AAB packaging.
tasks.configureEach {
    if (name.startsWith("merge") && name.endsWith("JniLibFolders")) {
        val variant = name.removePrefix("merge").removeSuffix("JniLibFolders")
        dependsOn("externalNativeBuild$variant")
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.mlkit:translate:17.0.3")
    // Native player for PiP (Media3 ExoPlayer); the Quest VR player reuses it.
    implementation("androidx.media3:media3-exoplayer:1.3.1")
    implementation("androidx.media3:media3-ui:1.3.1")
    if (isQuestBuild) {
        implementation("org.khronos.openxr:openxr_loader_for_android:1.1.65")
    }
}

// Store-specific manifest entries (prohibited permissions removed, Horizon OS
// metadata, the immersive VR activity) overlay the main manifest only in the
// Quest build, the way a flavor manifest would.
if (isQuestBuild) {
    androidComponents {
        onVariants { variant ->
            variant.sources.manifests.addStaticManifestFile("src/quest/AndroidManifest.xml")
        }
    }
}
