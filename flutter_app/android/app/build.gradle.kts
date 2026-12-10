import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "org.meshchat.meshchat"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "org.meshchat.meshchat"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    testImplementation("junit:junit:4.13.2")
}

// Flutter writes valid Java property values with an unescaped drive colon on
// Windows. Android lint requires that separator escaped as well. Normalize the
// ignored machine-local file after Flutter tasks; keep PropertyEscape enabled.
val escapeLocalPropertiesForLint = tasks.register("escapeLocalPropertiesForLint") {
    mustRunAfter(tasks.matching { it.name.startsWith("compileFlutterBuild") })
    doLast {
        val propertiesFile = rootProject.file("local.properties")
        if (propertiesFile.isFile) {
            val original = propertiesFile.readText()
            val escaped = original.lineSequence().joinToString("\n") { line ->
                if (line.startsWith("sdk.dir=") || line.startsWith("flutter.sdk=")) {
                    Regex("(?<!\\\\):").replace(line) { "\\:" }
                } else line
            }
            if (escaped != original) propertiesFile.writeText(escaped)
        }
    }
}
tasks.matching { it.name.startsWith("lint") }.configureEach {
    dependsOn(escapeLocalPropertiesForLint)
}

// Opt-in offline packaging of the exact installed Flutter engine. This uses only
// native libraries from the SDK cache, retaining the normal Maven embedding.
// Default builds continue to resolve official engine artifacts normally.
if (providers.gradleProperty("meshchatOfflineEngine").orNull == "true") {
    val localSettings = Properties().apply {
        rootProject.file("local.properties").inputStream().use { load(it) }
    }
    val sdkRoot = file(localSettings.getProperty("flutter.sdk"))
    val expectedEngine = "42d3d75a56efe1a2e9902f52dc8006099c45d937"
    check(sdkRoot.resolve("bin/cache/engine.stamp").readText().trim() == expectedEngine) {
        "Offline engine cache must match the pinned Flutter 3.41.9 engine. Use a normal build or the pinned SDK."
    }
    val architectures = mapOf("android-arm" to "armeabi-v7a", "android-arm64" to "arm64-v8a", "android-x64" to "x86_64")
    val nativeOutput = layout.buildDirectory.dir("offline-engine/release")
    val prepareEngine = tasks.register<Sync>("prepareOfflineReleaseEngine") {
        into(nativeOutput)
        architectures.forEach { (platform, abi) ->
            val archive = sdkRoot.resolve("bin/cache/artifacts/engine/$platform-release/flutter.jar")
            check(archive.isFile) { "Missing cached engine: run flutter precache --android with the pinned SDK first." }
            from(zipTree(archive)) {
                include("lib/$abi/libflutter.so")
                eachFile { relativePath = RelativePath(true, abi, "libflutter.so") }
                includeEmptyDirs = false
            }
        }
    }
    android.sourceSets.getByName("release").jniLibs.srcDir(nativeOutput)
    tasks.matching { it.name == "preReleaseBuild" }.configureEach { dependsOn(prepareEngine) }
    configurations.configureEach {
        if (name.contains("release", ignoreCase = true)) {
            architectures.values.forEach { abi ->
                exclude(group = "io.flutter", module = "${abi.replace('-', '_')}_release")
            }
        }
    }
}
