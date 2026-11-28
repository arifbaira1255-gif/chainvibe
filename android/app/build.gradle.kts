import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ---------------------------------------------------------------------------
// Release signing
// ---------------------------------------------------------------------------
// A release APK must be signed with a key that stays the same across builds.
// Android refuses to install an update whose certificate differs from the
// installed app, so a per-machine debug key means every build has to be
// uninstalled before it can be installed — which is exactly the "app not
// installed" failure.
//
// The keystore is supplied by CI (see .github/workflows/build.yml) as
// android-keystore/release.jks plus android-keystore/keystore.properties.
// When it is absent — a local `flutter build apk` on a fresh clone — we fall
// back to the debug key so the build still succeeds, and say so loudly.
val keystorePropertiesFile = rootProject.file("../android-keystore/keystore.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()

// `java` alone resolves to Gradle's `java` extension inside a .kts script, so
// java.util.Properties is imported explicitly at the top of this file.
val keystoreProperties = Properties().apply {
    if (hasReleaseKeystore) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}

android {
    namespace = "com.chainvibe.chainvibe"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.chainvibe.chainvibe"
        // 24 covers ~98% of active Android devices and is the floor for the
        // WebView features the app relies on.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                // PKCS12 is what OpenSSL produces and what modern Android
                // tooling expects; JKS is the legacy default.
                storeType = keystoreProperties.getProperty("storeType") ?: "PKCS12"
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "WARNING: no release keystore found at $keystorePropertiesFile — " +
                        "signing the release build with the debug key. This APK will NOT " +
                        "install over a build signed with a different key."
                )
                signingConfigs.getByName("debug")
            }

            // Shrinking is off: the app is small, and R8 stripping Flutter's
            // reflection-based plugin registration is a class of bug that only
            // shows up on a real device.
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    // One universal APK. ABI splits would cut the download size, but they also
    // mean the user has to know their phone's architecture to pick a file —
    // and a wrong pick is another "app not installed".
    packaging {
        jniLibs {
            useLegacyPackaging = false
        }
    }

    // Release lint is off. `lintVitalAnalyzeRelease` crashes inside AGP's own
    // CommentDetector while parsing a third-party plugin's JavaDoc
    // (NoSuchMethodError: List.removeLast in JavaDocParser) — a known lint bug,
    // not a problem in this app. It aborts the release build before the APK is
    // produced. `flutter analyze` and `flutter test` already gate code quality
    // in CI, so nothing is lost by skipping this step.
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
